-- /scripts/oXsConfig/main.lua
-- Universal oXs-Konfigurator fuer FrSky Ethos (S.Port mit Keep-Alive + 0x0F Gap-Fill & ELRS/CRSF)

local OXS_ADDR   = 0xC8
local RADIO_ADDR = 0xEA
local APP_ID     = 0x4F

local SUB = {
  PING       = 0x00,
  PONG       = 0x01,
  GET_VAL    = 0x05,
  VAL_REPLY  = 0x06,
  SET_VAL    = 0x07,
  EXEC_CMD   = 0x08,
  STATUS_MSG = 0x09,
  GET_PINS   = 0x0A,
  PINS_REPLY = 0x0B,
  GAP_REQ    = 0x0F
}

local langData   = {}
local L          = {}
local paramsDef  = {}
local screensMod = nil

local function loadModule(file)
  local fn = loadfile(file) or loadfile("/scripts/oXsConfig/" .. file)
  if fn then return fn() end
  return nil
end

local function invalidateScreen()
  if lcd and type(lcd.invalidate) == "function" then
    lcd.invalidate()
  end
end

local ctx = {
  lang          = {},
  params        = {},
  categories    = {},
  logs          = { "oXsConfig bereit." },
  dirtyList     = {},
  currentTab    = 1,
  showHelp      = false,
  rebuild       = nil,
  sendSubCmd    = nil,
  addLog        = nil,
  setStatusText = nil,
  feedback      = nil,
  invalidate    = invalidateScreen
}

local crsfSensor     = nil
local sportSensor    = nil
local activeBus      = "sport"
local statusField    = nil
local spTxQueue      = {}
local lastSpTx       = 0
local spRetryCmd     = nil
local spRetryTime    = 0
local spRetryLeft    = 0
local spExpectedLen  = 0
local spNeededSlots  = 0
local spRxSlots      = {}
local spRxDeadline   = 0
local spReqParamId   = 0
local nextGapCheckAt = 0
local nextKeepAlive  = 0
local uiDirty        = false
local lastFbTime     = 0
local bootStage      = 0
local bootTime       = 0

function ctx.feedback(kind)
  local now = os.clock()
  if (now - lastFbTime) < 0.3 then return end
  lastFbTime = now
  if kind == "send" then
    if system and system.playTone then system.playTone(1200, 20) end
  elseif kind == "ok" then
    if system and system.playTone then system.playTone(1600, 30) end
  elseif kind == "err" then
    if system and system.playTone then system.playTone(400, 90) end
  end
end

function ctx.addLog(msg)
  msg = tostring(msg)
  table.insert(ctx.logs, 1, msg)
  if #ctx.logs > 5 then table.remove(ctx.logs) end
  if statusField and statusField.value then
    pcall(function() statusField:value(ctx.logs[1]) end)
  end
end

function ctx.setStatusText(txt)
  if statusField and statusField.value then
    pcall(function() statusField:value(tostring(txt)) end)
  end
end

local function toSigned32(u)
  if u >= 2147483648 then return u - 4294967296 end
  return u
end

local function recordDirtyChange(subCmd, extraBytes)
  if not extraBytes or #extraBytes == 0 then return end
  if subCmd == SUB.SET_VAL and #extraBytes >= 5 then
    local pId = extraBytes[1]
    local val = ((extraBytes[2] * 256 + extraBytes[3]) * 256 + extraBytes[4]) * 256 + extraBytes[5]
    if val >= 2147483648 then val = val - 4294967296 end
    local key = "P" .. tostring(pId)
    for i = 1, #ctx.dirtyList do
      if ctx.dirtyList[i].key == key then
        ctx.dirtyList[i].text = string.format("#%d = %d", pId, val)
        return
      end
    end
    ctx.dirtyList[#ctx.dirtyList + 1] = { key = key, text = string.format("#%d = %d", pId, val) }
  elseif subCmd == SUB.EXEC_CMD then
    local cmd = extraBytes[1]
    if cmd == 0x01 then return
    elseif cmd >= 0x02 and cmd <= 0x0F then
      ctx.dirtyList = {}
      return
    end
    local key = "C" .. tostring(cmd)
    for i = 1, #ctx.dirtyList do
      if ctx.dirtyList[i].key == key then return end
    end
    ctx.dirtyList[#ctx.dirtyList + 1] = { key = key, text = string.format("Cmd 0x%02X", cmd) }
  end
end

local function rawPushSport(subCmd, extraBytes)
  local body = { subCmd }
  if extraBytes then
    for i = 1, #extraBytes do body[#body + 1] = extraBytes[i] end
  end
  local len = #body
  local w0 = toSigned32((len * 256) + ((body[1] or 0) * 65536) + ((body[2] or 0) * 16777216))
  spTxQueue[#spTxQueue + 1] = { 0x1B, 0x31, 0x52F0, w0, os.clock() }

  local pos, idx = 3, 1
  while pos <= len do
    local c1, c2, c3 = body[pos] or 0, body[pos + 1] or 0, body[pos + 2] or 0
    pos = pos + 3
    spTxQueue[#spTxQueue + 1] = { 0x1B, 0x31, 0x52F0, toSigned32(idx + c1 * 256 + c2 * 65536 + c3 * 16777216), os.clock() }
    idx = idx + 1
  end
  lastSpTx = 0
end

local function sendCommandInternal(subCmd, extraBytes, keepRxState)
  if not keepRxState then
    spExpectedLen  = 0
    spNeededSlots  = 0
    spRxSlots      = {}
    spRxDeadline   = 0
    nextGapCheckAt = 0
    spReqParamId   = (subCmd == SUB.GET_VAL and extraBytes and extraBytes[1]) or 0
  end
  spRetryLeft = 0
  spRetryCmd  = nil

  local payload = { OXS_ADDR, RADIO_ADDR, APP_ID, subCmd }
  if extraBytes then
    for i = 1, #extraBytes do payload[#payload + 1] = extraBytes[i] end
  end

  if subCmd == SUB.SET_VAL or subCmd == SUB.EXEC_CMD then
    recordDirtyChange(subCmd, extraBytes)
    ctx.feedback("send")
  end

  if activeBus == "crsf" and crsfSensor and crsfSensor.pushFrame then
    local ok, res = pcall(function() return crsfSensor:pushFrame(0x32, payload) end)
    if ok and res then return true end
  end

  if activeBus == "sport" and sportSensor and sportSensor.pushFrame then
    if subCmd == SUB.GET_PINS or subCmd == SUB.GET_VAL or subCmd == SUB.EXEC_CMD or #spTxQueue > 5 then
      spTxQueue = {}
    end
    rawPushSport(subCmd, extraBytes)

    if subCmd == SUB.GET_VAL or subCmd == SUB.GET_PINS then
      spRetryCmd  = { subCmd = subCmd, extra = extraBytes }
      spRetryLeft = 2
      spRetryTime = os.clock() + 1.5
    end
    return true
  end

  ctx.addLog(string.format("ERR TX 0x%02X: Kein Link!", subCmd))
  return false
end

function ctx.sendSubCmd(subCmd, extraBytes)
  return sendCommandInternal(subCmd, extraBytes, false)
end

--------------------------------------------------------------------------------
-- TAB 2: PARAMETER-EDITOR (1:1 Auswahllisten wie Original scr_params.lua)
--------------------------------------------------------------------------------
local paramState = {
  catIdx   = 1,
  filtered = {},
  selIdx   = 1,
  loaded   = false,
  id       = 1,
  pType    = 0,
  val      = 0,
  minVal   = -2147483648,
  maxVal   = 2147483647,
  scale    = 1,
  unit     = ""
}

local enumOptions = {
  ["28"] = {
    { v = 255, t = "255 = Pin deaktiviert" },
    { v = 2,   t = "RP2040 GPIO 2 (SDA)" },
    { v = 6,   t = "RP2040 GPIO 6 (SDA)" },
    { v = 10,  t = "RP2040 GPIO 10 (SDA)" },
    { v = 14,  t = "RP2040 GPIO 14 (SDA)" },
    { v = 18,  t = "RP2040 GPIO 18 (SDA)" },
    { v = 22,  t = "RP2040 GPIO 22 (SDA)" },
    { v = 26,  t = "RP2040 GPIO 26 (SDA)" }
  },
  ["29"] = {
    { v = 255, t = "255 = Pin deaktiviert" },
    { v = 3,   t = "RP2040 GPIO 3 (SCL)" },
    { v = 7,   t = "RP2040 GPIO 7 (SCL)" },
    { v = 11,  t = "RP2040 GPIO 11 (SCL)" },
    { v = 15,  t = "RP2040 GPIO 15 (SCL)" },
    { v = 19,  t = "RP2040 GPIO 19 (SCL)" },
    { v = 23,  t = "RP2040 GPIO 23 (SCL)" },
    { v = 27,  t = "RP2040 GPIO 27 (SCL)" }
  },
  ["32"] = {
    { v = 67,  t = "'C' = CRSF / ELRS" },
    { v = 83,  t = "'S' = FrSky S.Port" },
    { v = 70,  t = "'F' = FrSky F.Port" },
    { v = 74,  t = "'J' = Jeti ExBus" },
    { v = 72,  t = "'H' = Graupner HoTT" },
    { v = 77,  t = "'M' = Multiplex MSB" },
    { v = 73,  t = "'I' = FlySky IBus" },
    { v = 88,  t = "'X' = Spektrum SRXL2" }
  },
  ["42"] = {
    { v = 85, t = "'U' = UBLOX GPS" },
    { v = 78, t = "'N' = NMEA GPS" },
    { v = 67, t = "'C' = CADIS GPS" }
  },
  ["44"] = {
    { v = 72, t = "'H' = Hold (Halten)" },
    { v = 67, t = "'C' = Custom (Festwerte)" }
  },
  ["53"] = {
    { v = 0, t = "0 = Normal (AUS)" },
    { v = 1, t = "1 = Invertiert (EIN)" }
  },
  ["57"] = {
    { v = 255, t = "255 = Kein ESC" },
    { v = 72,  t = "'H' = Hobbywing" },
    { v = 75,  t = "'K' = Kontronik" },
    { v = 74,  t = "'J' = Jeti" },
    { v = 67,  t = "'C' = Castle" },
    { v = 66,  t = "'B' = BLHeli / KISS" }
  },
  ["93"] = {
    { v = 1, t = "1 = Normal" },
    { v = 2, t = "2 = Mittel" },
    { v = 3, t = "3 = Stark" }
  },
  ["94"] = {
    { v = 1, t = "1 = Faktor x2" },
    { v = 2, t = "2 = Faktor x4" },
    { v = 3, t = "3 = Faktor x8" },
    { v = 4, t = "4 = Faktor x16" }
  },
  ["96"] = {
    { v = 0,  t = "0 = AUS" },
    { v = 1,  t = "1 = EIN" },
    { v = 78, t = "'N' = NEIN (AUS)" },
    { v = 89, t = "'Y' = JA (EIN)" }
  },
  ["115"] = {
    { v = 0, t = "0 = Aus" },
    { v = 1, t = "1 = LTM" },
    { v = 2, t = "2 = LTM SIM" },
    { v = 3, t = "3 = FRSKY" },
    { v = 4, t = "4 = FRSKY SIM" }
  },
  ["120"] = {
    { v = 0, t = "0 = Aus" },
    { v = 1, t = "1 = Ein" }
  },
  ["148"] = {
    { v = 0, t = "0 = Standard RP2040" },
    { v = 1, t = "1 = Pimoroni Servo 2040" }
  }
}

local voltExtPinOpts = {
  { v = 255, t = "255 = Pin deaktiviert" },
  { v = 200, t = "200 = Mux Sensor 1 (Ch0)" },
  { v = 201, t = "201 = Mux Sensor 2 (Ch1)" },
  { v = 202, t = "202 = Mux Sensor 3 (Ch2)" },
  { v = 203, t = "203 = Mux Sensor 4 (Ch3)" },
  { v = 204, t = "204 = Mux Sensor 5 (Ch4)" },
  { v = 205, t = "205 = Mux Sensor 6 (Ch5)" },
  { v = 206, t = "206 = Mux Board-Volt (Ch6)" },
  { v = 207, t = "207 = Mux Servo-Curr (Ch7)" },
  { v = 26,  t = "26 = Direkt ADC0 (A0)" },
  { v = 27,  t = "27 = Direkt ADC1 (A1)" },
  { v = 28,  t = "28 = Direkt ADC2 (A2)" },
  { v = 29,  t = "29 = Direkt ADC3 (GP29)" }
}
for id = 124, 131 do
  enumOptions[tostring(id)] = voltExtPinOpts
end

local function isPinParam(id)
  if (id >= 2 and id <= 31) or (id >= 99 and id <= 102) or (id >= 112 and id <= 114) or (id >= 124 and id <= 131) then
    return true
  end
  return (id == 54 or id == 56 or id == 116)
end

local function isChannelParam(id)
  return (id == 52 or (id >= 59 and id <= 62))
end

local function getEnumOptionsForParam(pId, pType)
  local LP = langData.params or {}
  local key = tostring(pId)
  local langEnum = LP["enum_" .. key]
  local raw = enumOptions[key]

  if raw then
    local choices = {}
    for i = 1, #raw do
      local v = raw[i].v
      local lbl = (langEnum and langEnum[tostring(v)]) or raw[i].t
      choices[#choices + 1] = { tostring(lbl), v }
    end
    return choices
  end

  if isPinParam(pId) then
    local opts = { { LP.hint_pin_off or "255 = Pin deaktiviert", 255 } }
    for g = 0, 29 do
      opts[#opts + 1] = { string.format(LP.hint_pin_fmt or "RP2040 GPIO %d", g), g }
    end
    return opts
  end

  if isChannelParam(pId) then
    local opts = { { LP.hint_ch_off or "255 = Kein Kanal", 255 } }
    for ch = 1, 16 do
      opts[#opts + 1] = { string.format(LP.hint_ch_fmt or "RC-Kanal %d", ch), ch }
    end
    return opts
  end

  if pType == 5 then
    return {
      { LP.hint_off or "0 = AUS", 0 },
      { LP.hint_on  or "1 = EIN", 1 }
    }
  end

  return nil
end

local function formatScaledVal(rawVal, scale, unit)
  local s = ""
  if scale and scale > 1 then
    local dec = 0
    local tmp = scale
    while tmp > 1 do dec = dec + 1; tmp = math.floor(tmp / 10) end
    s = string.format("%." .. dec .. "f", rawVal / scale)
  else
    s = tostring(rawVal)
  end
  if unit and unit ~= "" then s = s .. " " .. unit end
  return s
end

local function filterParams()
  paramState.filtered = {}
  local allName = (langData.params and langData.params.cat_all) or "Alle"
  local selCat = ctx.categories[paramState.catIdx]
  for i = 1, #ctx.params do
    local p = ctx.params[i]
    if selCat == allName or selCat == "Alle" or p.cat == selCat then
      paramState.filtered[#paramState.filtered + 1] = p
    end
  end
  if paramState.selIdx > #paramState.filtered then paramState.selIdx = 1 end
  local cur = paramState.filtered[paramState.selIdx]
  if cur then
    paramState.id = cur.id
    paramState.loaded = false
    ctx.sendSubCmd(SUB.GET_VAL, { cur.id })
  end
end

local function buildParamTab()
  if #paramState.filtered == 0 then filterParams() end

  local catChoices = {}
  for i = 1, #ctx.categories do catChoices[#catChoices + 1] = { ctx.categories[i], i } end

  local lineCat = form.addLine("Kategorie")
  form.addChoiceField(lineCat, nil, catChoices,
    function() return paramState.catIdx end,
    function(v)
      paramState.catIdx = v
      paramState.selIdx = 1
      filterParams()
      ctx.addLog(string.format("Frage #%d ab...", paramState.id))
      ctx.rebuild()
    end
  )

  local pChoices = {}
  for i = 1, #paramState.filtered do
    local p = paramState.filtered[i]
    pChoices[#pChoices + 1] = { string.format("#%d %s", p.id, p.name), i }
  end

  local lineP = form.addLine("Parameter")
  form.addChoiceField(lineP, nil, pChoices,
    function() return paramState.selIdx end,
    function(v)
      paramState.selIdx = v
      local item = paramState.filtered[v]
      if item then
        paramState.id = item.id
        paramState.loaded = false
        ctx.addLog(string.format("Frage #%d ab...", item.id))
        ctx.sendSubCmd(SUB.GET_VAL, { item.id })
      end
      ctx.rebuild()
    end
  )

  local lineInfo = form.addLine("Aktuell / Info")
  if paramState.loaded then
    local valTxt = formatScaledVal(paramState.val, paramState.scale, paramState.unit)
    local isDisc = (enumOptions[tostring(paramState.id)] ~= nil) or (paramState.pType == 5) or isPinParam(paramState.id) or isChannelParam(paramState.id)
    if isDisc then
      form.addStaticText(lineInfo, nil, string.format("#%d = %s (Auswahl-Liste)", paramState.id, valTxt))
    else
      local minTxt = formatScaledVal(paramState.minVal, paramState.scale, "")
      local maxTxt = formatScaledVal(paramState.maxVal, paramState.scale, "")
      form.addStaticText(lineInfo, nil, string.format("#%d = %s [%s .. %s]", paramState.id, valTxt, minTxt, maxTxt))
    end
  else
    form.addStaticText(lineInfo, nil, string.format("ID #%d (warte auf Antwort...)", paramState.id))
  end

  local enumOpts = getEnumOptionsForParam(paramState.id, paramState.pType)
  if enumOpts then
    local found = false
    for _, opt in ipairs(enumOpts) do
      if opt[2] == paramState.val then found = true; break end
    end
    if not found then
      table.insert(enumOpts, 1, { string.format("%d = Aktueller Wert", paramState.val), paramState.val })
    end

    local lineVal = form.addLine("Auswahl")
    form.addChoiceField(lineVal, nil, enumOpts,
      function() return paramState.val end,
      function(v) paramState.val = v end
    )
  else
    local minB = (paramState.loaded and paramState.minVal >= -1000000) and paramState.minVal or -1000000
    local maxB = (paramState.loaded and paramState.maxVal <= 1000000) and paramState.maxVal or 1000000
    local lineVal = form.addLine("Neuer Wert")
    form.addNumberField(lineVal, nil, minB, maxB,
      function() return paramState.val end,
      function(v) paramState.val = v end
    )
  end

  local lineAct = form.addLine("Aktion")
  local slots = form.getFieldSlots(lineAct, { 0, 0 })
  form.addTextButton(lineAct, slots[1], "Abrufen", function()
    local item = paramState.filtered[paramState.selIdx]
    if item then
      paramState.id = item.id
      paramState.loaded = false
      ctx.addLog(string.format("Frage #%d erneut ab...", item.id))
      ctx.sendSubCmd(SUB.GET_VAL, { item.id })
      ctx.rebuild()
    end
  end)
  form.addTextButton(lineAct, slots[2], "Senden", function()
    local item = paramState.filtered[paramState.selIdx]
    if item then
      local v = paramState.val
      if v < 0 then v = v + 4294967296 end
      local b4 = v % 256; v = math.floor(v / 256)
      local b3 = v % 256; v = math.floor(v / 256)
      local b2 = v % 256; v = math.floor(v / 256)
      local b1 = v % 256
      ctx.sendSubCmd(SUB.SET_VAL, { item.id, b1, b2, b3, b4 })
      ctx.addLog(string.format("#%d = %d gesendet", item.id, paramState.val))
    end
  end)
end

--------------------------------------------------------------------------------
-- TAB 7: BEFEHLE & SPEICHERN
--------------------------------------------------------------------------------
local confirmReset = false

local function buildCommandsTab()
  local line1 = form.addLine("Flash & Neustart")
  local s1 = form.getFieldSlots(line1, { 0, 0 })
  form.addTextButton(line1, s1[1], "Save Config (Flash)", function()
    confirmReset = false
    ctx.addLog("Sende: Save Config")
    ctx.sendSubCmd(SUB.EXEC_CMD, { 0x01 })
  end)
  form.addTextButton(line1, s1[2], "Save & Reboot", function()
    confirmReset = false
    ctx.addLog("Sende: Save & Reboot")
    ctx.sendSubCmd(SUB.EXEC_CMD, { 0x02 })
  end)

  local line2 = form.addLine("Verwerfen & Reset")
  local s2 = form.getFieldSlots(line2, { 0, 0 })
  form.addTextButton(line2, s2[1], "Drop & Reboot", function()
    confirmReset = false
    ctx.addLog("Sende: Drop & Reboot")
    ctx.sendSubCmd(SUB.EXEC_CMD, { 0x04 })
  end)
  form.addTextButton(line2, s2[2], confirmReset and "WIRKLICH LOESCHEN?" or "Flash loeschen", function()
    if not confirmReset then
      confirmReset = true
      ctx.addLog("WARNUNG: Nochmal druecken!")
      ctx.feedback("err")
      ctx.rebuild()
    else
      confirmReset = false
      ctx.addLog("Sende: Werkseinstellungen")
      ctx.sendSubCmd(SUB.EXEC_CMD, { 0x03 })
    end
  end)

  local lineDirty = form.addLine(string.format("Ungespeichert (%d)", #ctx.dirtyList))
  form.addStaticText(lineDirty, nil, #ctx.dirtyList == 0 and "Alles gespeichert." or ctx.dirtyList[1].text)
end

--------------------------------------------------------------------------------
-- NAVIGATION & HILFE [?]
--------------------------------------------------------------------------------
local function buildHelpView()
  local helpMap = {
    [1] = { "Pin-Manager:", "1. GPIO 0..29 im Raster waehlen (Touch/Drehrad).", "2. Funktion waehlen & 'Senden' druecken." },
    [2] = { "Parameter-Editor:", "1. Kategorie & Parameter waehlen.", "2. Wert anpassen & 'Senden' druecken." },
    [3] = { "Volt & Strom:", "1-Punkt: Soll setzen -> 'P2 -> Abgleich'.", "2-Punkt: Erst 'P1: Tief/Null', dann Last -> 'P2'." },
    [4] = { "Gyro-Kalibrierung:", "1. Horiz, Vert & Gyro0 druecken.", "2. 6 Lagen messen -> 'Abschliessen'." },
    [5] = { "Stabi-Setup:", "Kanaele Q/H/S & Gains (0..127) setzen & senden.", "Wirkrichtung am Boden pruefen!" },
    [6] = { "Mix Auto-Learn:", "1. '1. Mitte & Start' -> 6 Richtungen einzeln.", "2. Danach '2. Senden & Save' druecken." },
    [7] = { "Befehle:", "Save Config = dauerhaft im RP2040 Flash speichern." }
  }
  local lines = helpMap[ctx.currentTab] or { "Keine Hilfe verfuegbar." }
  for i = 1, #lines do
    local l = form.addLine(i == 1 and "Hilfe" or "")
    form.addStaticText(l, nil, lines[i])
  end
end

function ctx.rebuild()
  form.clear()

  local tabTitles = { "Pins", "Param", "Volt", "Gyro", "Stabi", "Mix", "Befehle" }
  local tabChoices = {}
  for i = 1, #tabTitles do
    local label = tabTitles[i]
    if i == 7 and #ctx.dirtyList > 0 then label = label .. " (!)" end
    tabChoices[#tabChoices + 1] = { label, i }
  end

  local navLine = form.addLine("Bereich")
  local navSlots = form.getFieldSlots(navLine, { 0, 56 })
  form.addChoiceField(navLine, navSlots[1], tabChoices,
    function() return ctx.currentTab end,
    function(v)
      ctx.currentTab = v
      ctx.showHelp = false
      confirmReset = false
      if v == 1 then
        ctx.addLog("Lese Pin-Belegung...")
        if screensMod and screensMod.onTabEnter then screensMod.onTabEnter(ctx, 1) end
      elseif v == 2 then
        paramState.loaded = false
        filterParams()
        ctx.addLog(string.format("Frage #%d ab...", paramState.id))
      elseif v == 3 or v == 5 then
        ctx.addLog("Lese Werte vom RP2040...")
        if screensMod and screensMod.onTabEnter then screensMod.onTabEnter(ctx, v) end
      elseif v == 7 then
        ctx.addLog("Befehle & Flash bereit.")
      end
      ctx.rebuild()
      invalidateScreen()
    end
  )
  form.addTextButton(navLine, navSlots[2], ctx.showHelp and "X" or "?", function()
    ctx.showHelp = not ctx.showHelp
    ctx.rebuild()
    invalidateScreen()
  end)

  local leftLabel = "RP2040"
  if ctx.currentTab == 1 and not ctx.showHelp and screensMod and screensMod.getPinLeftLabel then
    leftLabel = screensMod.getPinLeftLabel()
  end
  local logLine = form.addLine(leftLabel)
  statusField = form.addStaticText(logLine, nil, ctx.logs[1] or "")

  if ctx.showHelp then
    buildHelpView()
    return
  end

  if ctx.currentTab == 2 then
    buildParamTab()
  elseif ctx.currentTab == 7 then
    buildCommandsTab()
  elseif screensMod and screensMod.buildTab then
    screensMod.buildTab(ctx, ctx.currentTab)
  end
end

--------------------------------------------------------------------------------
-- TELEMETRIE EMPFANG (CRSF / ELRS & FRSKY S.PORT MIT 0x0F GAP-FILL)
--------------------------------------------------------------------------------
local function readZString(buf, startIdx)
  local chars = {}
  local i = startIdx
  while i <= #buf and buf[i] ~= 0 do
    chars[#chars + 1] = string.char(buf[i])
    i = i + 1
  end
  return table.concat(chars)
end

local function readInt32(buf, pos)
  local val = ((buf[pos] * 256 + buf[pos + 1]) * 256 + buf[pos + 2]) * 256 + buf[pos + 3]
  if val >= 2147483648 then val = val - 4294967296 end
  return val
end

local function onIncomingMessage(subCmd, data)
  if subCmd == SUB.VAL_REPLY or subCmd == SUB.PINS_REPLY or subCmd == SUB.STATUS_MSG then
    spRetryLeft = 0
  end

  if subCmd == SUB.STATUS_MSG and #data >= 6 then
    local statusCode = data[5]
    local msgText = readZString(data, 6)
    ctx.addLog(((statusCode == 0) and "OK: " or "ERR: ") .. msgText)
    ctx.feedback((statusCode == 0) and "ok" or "err")
    if statusCode == 0 then
      local low = string.lower(msgText)
      if string.find(low, "save") or string.find(low, "drop") or string.find(low, "reboot") or string.find(low, "reset") then
        ctx.dirtyList = {}
      end
    end
    uiDirty = true
  elseif subCmd == SUB.VAL_REPLY and #data >= 10 then
    local pId = data[5]
    local pType = data[6] or 0
    local val = readInt32(data, 7)
    ctx.addLog(string.format("RP2040: #%d = %d", pId, val))
    if pId == paramState.id then
      paramState.pType = pType
      paramState.val   = val
      if #data >= 20 then
        paramState.minVal = readInt32(data, 11)
        paramState.maxVal = readInt32(data, 15)
        paramState.scale  = (data[19] * 256) + data[20]
        if paramState.scale == 0 then paramState.scale = 1 end
      end
      if #data >= 21 then
        paramState.unit = readZString(data, 21)
      else
        paramState.unit = ""
      end
      paramState.loaded = true
      uiDirty = true
    end
  end

  if screensMod and screensMod.onMessage then
    screensMod.onMessage(ctx, subCmd, data)
    uiDirty = true
  end
end

local function pollCrsf()
  if not crsfSensor then return end
  for _ = 1, 8 do
    local cmd, data = crsfSensor:popFrame()
    if not cmd then break end
    if cmd == 0x32 and type(data) == "table" and #data >= 5 then
      if data[1] == RADIO_ADDR and data[2] == OXS_ADDR and data[3] == APP_ID then
        onIncomingMessage(data[4], data)
      elseif data[1] == OXS_ADDR and data[2] == APP_ID then
        local norm = { RADIO_ADDR }
        for i = 1, #data do norm[i + 1] = data[i] end
        onIncomingMessage(norm[4], norm)
      end
    end
  end
end

local function pollSport()
  if not sportSensor then return end
  for _ = 1, 32 do
    local frame = sportSensor:popFrame()
    if not frame then break end

    local dId, val = frame:appId(), frame:value()
    if dId < 0 then dId = dId + 65536 end
    if val < 0 then val = val + 4294967296 end

    if dId == 0x52F0 then
      local rawB0 = val % 256
      local b0    = rawB0 % 128
      local b1    = math.floor(val / 256) % 256
      local b2    = math.floor(val / 65536) % 256
      local b3    = math.floor(val / 16777216) % 256

      if b0 == 0x00 and b2 == SUB.PONG and b3 == 0xAA then
        -- Keep-Alive PONG still ignorieren
      elseif b0 == 0x00 then
        if b2 == SUB.VAL_REPLY and spReqParamId > 0 and b3 ~= spReqParamId then
          spExpectedLen  = 0
          spNeededSlots  = 0
          spRxSlots      = {}
          nextGapCheckAt = 0
        else
          spRetryLeft = 0
          if spExpectedLen > 0 and spExpectedLen ~= b1 then
            spRxSlots = {}
          end
          spExpectedLen  = b1
          spNeededSlots  = (spExpectedLen <= 2) and 1 or (1 + math.ceil((spExpectedLen - 2) / 3))
          spRxDeadline   = os.clock() + 4.5
          nextGapCheckAt = os.clock() + 0.90
          spRxSlots[0]   = { b2, b3 }
        end
      elseif spExpectedLen > 0 and b0 >= 1 and b0 < spNeededSlots then
        spRxSlots[b0] = { b1, b2, b3 }
        if b0 == (spNeededSlots - 1) then
          nextGapCheckAt = os.clock() + 0.12
        end
      end

      if spExpectedLen > 0 and spNeededSlots > 0 then
        local mask = ""
        local complete = true
        for s = 0, spNeededSlots - 1 do
          if spRxSlots[s] then
            mask = mask .. tostring(s)
          else
            mask = mask .. "."
            complete = false
          end
        end

        ctx.addLog(string.format("RX [0x%02X]: %s", b2, mask))

        if complete then
          spRetryLeft    = 0
          spRxDeadline   = 0
          nextGapCheckAt = 0
          local body = {}
          for s = 0, spNeededSlots - 1 do
            local chunk = spRxSlots[s] or {}
            for j = 1, #chunk do
              if #body < spExpectedLen then body[#body + 1] = chunk[j] end
            end
          end
          spExpectedLen = 0
          spNeededSlots = 0
          spRxSlots     = {}

          if body[1] == SUB.PINS_REPLY then bootStage = 2 end
          local fakeData = { RADIO_ADDR, OXS_ADDR, APP_ID }
          for i = 1, #body do fakeData[3 + i] = body[i] end
          onIncomingMessage(body[1] or 0, fakeData)
        end
      end
    end
  end
end

--------------------------------------------------------------------------------
-- LIFECYCLE
--------------------------------------------------------------------------------
local function detectActiveLink()
  if model and model.getModule then
    local mod1 = model.getModule(1)
    if mod1 and mod1.enable and mod1:enable() then return "crsf" end
    local mod0 = model.getModule(0)
    if mod0 and mod0.enable and mod0:enable() then return "sport" end
  end
  if system and system.getSource and (system.getSource("1RSS") or system.getSource("RQly")) then
    return "crsf"
  end
  return "sport"
end

local function create()
  bootStage      = 0
  bootTime       = os.clock() + 0.9
  statusField    = nil
  spTxQueue      = {}
  spExpectedLen  = 0
  spNeededSlots  = 0
  spRxSlots      = {}
  spRxDeadline   = 0
  spReqParamId   = 0
  nextGapCheckAt = 0
  nextKeepAlive  = os.clock() + 0.1
  uiDirty        = false
  ctx.currentTab = 1
  ctx.showHelp   = false
  confirmReset   = false

  langData   = loadModule("lang_de.lua") or {}
  L          = langData.main or {}
  paramsDef  = loadModule("params_def.lua") or {}
  screensMod = loadModule("screens_ethos.lua")

  ctx.lang       = langData
  ctx.params     = paramsDef
  ctx.categories = {}

  local seen = {}
  for i = 1, #ctx.params do
    local c = ctx.params[i].cat
    if c and not seen[c] then
      seen[c] = true
      ctx.categories[#ctx.categories + 1] = c
    end
  end
  if #ctx.categories == 0 then ctx.categories = { "System" } end

  activeBus = detectActiveLink()
  if activeBus == "crsf" then
    crsfSensor  = (crsf and crsf.getSensor) and crsf.getSensor() or nil
    sportSensor = nil
    ctx.logs    = { "ELRS/CRSF aktiv: Lade Pins..." }
  else
    sportSensor = (sport and sport.getSensor) and sport.getSensor() or nil
    crsfSensor  = nil
    ctx.logs    = { "S.Port aktiv: Oeffne Kanal..." }
  end

  ctx.rebuild()
  return {}
end

local function close(widget)
  statusField = nil
  spTxQueue   = {}
  collectgarbage("collect")
end

local lastParamAutoReq = 0

local function wakeup(widget)
  if sportSensor then pollSport() end
  if crsfSensor then pollCrsf() end

  if bootStage == 0 and os.clock() >= bootTime then
    bootStage = 1
    if screensMod and screensMod.onTabEnter then
      screensMod.onTabEnter(ctx, 1)
    end
  end

  -- Automatische Nachfrage im Param-Tab (wie im Original), falls ein Wechsel-Klick verschluckt wurde
  if ctx.currentTab == 2 and not ctx.showHelp and not paramState.loaded and paramState.id > 0 then
    if spExpectedLen == 0 and #spTxQueue == 0 and (os.clock() - lastParamAutoReq) > 1.3 then
      lastParamAutoReq = os.clock()
      ctx.sendSubCmd(SUB.GET_VAL, { paramState.id })
    end
  else
    lastParamAutoReq = os.clock()
  end

  if activeBus == "sport" and sportSensor then
    if spExpectedLen == 0 and #spTxQueue == 0 and os.clock() >= nextKeepAlive then
      nextKeepAlive = os.clock() + 0.80
      rawPushSport(SUB.PING, { 0x55 })
    end
  end

  if spExpectedLen > 0 and spNeededSlots > 0 and nextGapCheckAt > 0 and os.clock() >= nextGapCheckAt then
    for s = 0, spNeededSlots - 1 do
      if not spRxSlots[s] then
        nextGapCheckAt = os.clock() + 0.90
        spRxDeadline   = os.clock() + 3.5
        sendCommandInternal(SUB.GAP_REQ, { s }, true)
        break
      end
    end
  end

  if spExpectedLen > 0 and spRxDeadline > 0 and os.clock() > spRxDeadline then
    spExpectedLen  = 0
    spNeededSlots  = 0
    spRxSlots      = {}
    spRxDeadline   = 0
    nextGapCheckAt = 0
  end

  if uiDirty and spExpectedLen == 0 then
    uiDirty = false
    ctx.rebuild()
    invalidateScreen()
  end

  if #spTxQueue > 0 and sportSensor then
    local item = spTxQueue[1]
    if item[5] and (os.clock() - item[5]) > 3.0 then
      table.remove(spTxQueue, 1)
    elseif (os.clock() - lastSpTx) >= 0.05 then
      local ok, res = pcall(function()
        return sportSensor:pushFrame({
          physId = item[1],
          primId = item[2],
          appId  = item[3],
          value  = item[4]
        })
      end)
      if ok and res then
        table.remove(spTxQueue, 1)
        lastSpTx = os.clock()
      end
    end
  elseif #spTxQueue == 0 and spRetryLeft > 0 and spRetryCmd and os.clock() >= spRetryTime then
    spRetryLeft = spRetryLeft - 1
    spRetryTime = os.clock() + 1.4
    local body = { spRetryCmd.subCmd }
    if spRetryCmd.extra then
      for i = 1, #spRetryCmd.extra do body[#body + 1] = spRetryCmd.extra[i] end
    end
    local w0 = toSigned32((#body * 256) + ((body[1] or 0) * 65536) + ((body[2] or 0) * 16777216))
    spTxQueue[#spTxQueue + 1] = { 0x1B, 0x31, 0x52F0, w0, os.clock() }
  end

  if ctx.currentTab == 6 and not ctx.showHelp and screensMod and screensMod.wakeupMix then
    screensMod.wakeupMix(ctx)
  end
end


local function paint(widget)
  if screensMod and screensMod.paint then
    screensMod.paint(ctx)
  end
end

local function event(widget, category, value, x, y)
  if screensMod and screensMod.event then
    return screensMod.event(ctx, category, value, x, y)
  end
  return false
end

local function init()
  local icon = lcd.loadMask("/bitmaps/system/mask_lua.png")
  system.registerSystemTool({
    name   = "oXsConfig",
    icon   = icon,
    create = create,
    wakeup = wakeup,
    paint  = paint,
    event  = event,
    close  = close
  })
end

return { init = init }

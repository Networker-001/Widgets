-- /scripts/oXsConfig/main.lua
-- Saubere, absturzsichere Basis fuer FrSky Ethos (X20S)

local OXS_ADDR   = 0xC8
local RADIO_ADDR = 0xEA
local APP_ID     = 0x4F

local SUB = {
  GET_VAL    = 0x05,
  VAL_REPLY  = 0x06,
  SET_VAL    = 0x07,
  EXEC_CMD   = 0x08,
  STATUS_MSG = 0x09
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

local crsfSensor  = nil
local sportSensor = nil
local statusField = nil
local spTxQueue   = {}
local lastSpTx    = 0
local lastFbTime  = 0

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

function ctx.sendSubCmd(subCmd, extraBytes)
  local payload = { OXS_ADDR, RADIO_ADDR, APP_ID, subCmd }
  if extraBytes then
    for i = 1, #extraBytes do payload[#payload + 1] = extraBytes[i] end
  end

  if subCmd == SUB.SET_VAL or subCmd == SUB.EXEC_CMD then
    recordDirtyChange(subCmd, extraBytes)
    ctx.feedback("send")
  end

  -- 1. CRSF / ELRS (bewiesene Test-2-Methode)
  if crsfSensor and crsfSensor.pushFrame then
    local ok, res = pcall(function() return crsfSensor:pushFrame(0x32, payload) end)
    if ok and res then
      return true
    end
  end

  -- 2. Fallback S.Port
  if sportSensor and sportSensor.pushFrame then
    local body = { subCmd }
    if extraBytes then
      for i = 1, #extraBytes do body[#body + 1] = extraBytes[i] end
    end
    local len = #body
    local w0 = toSigned32((len * 256) + ((body[1] or 0) * 65536) + ((body[2] or 0) * 16777216))
    spTxQueue[#spTxQueue + 1] = { 0x0D, 0x31, 0x52F0, w0 }

    local pos, idx = 3, 1
    while pos <= len do
      local c1, c2, c3 = body[pos] or 0, body[pos + 1] or 0, body[pos + 2] or 0
      pos = pos + 3
      spTxQueue[#spTxQueue + 1] = { 0x0D, 0x31, 0x52F0, toSigned32(idx + c1 * 256 + c2 * 65536 + c3 * 16777216) }
      idx = idx + 1
    end
    return true
  end

  ctx.addLog(string.format("ERR TX 0x%02X: Kein Link!", subCmd))
  return false
end

--------------------------------------------------------------------------------
-- TAB 2: PARAMETER-EDITOR (Mit Klartext-Auswahllisten statt Rohzahlen!)
--------------------------------------------------------------------------------
local paramState = {
  catIdx   = 1,
  filtered = {},
  selIdx   = 1,
  loaded   = false,
  id       = 1,
  val      = 0,
  minVal   = -2147483648,
  maxVal   = 2147483647,
  scale    = 1
}

-- Baut die Klartext-Optionen fuer diskrete Parameter (aus lang_de.lua + Standard-Pins/Mux)
local function getEnumOptionsForParam(pId)
  local LP = langData.params or {}
  local raw = nil

  -- 1. Pin-Belegungen (Standard GPIO 0..29 + 255 Deaktiviert)
  if (pId >= 2 and pId <= 31) or (pId >= 99 and pId <= 102) or (pId >= 112 and pId <= 114)
     or pId == 54 or pId == 56 or pId == 116 then
    local opts = { { "255 = Pin deaktiviert", 255 } }
    for g = 0, 29 do
      opts[#opts + 1] = { string.format("%d = GPIO %d", g, g), g }
    end
    return opts
  end

  -- 2. Erweiterte Volt 5..12 Pins (inkl. Mux 200..207 + ADC 26..29 + 255)
  if pId >= 124 and pId <= 131 then
    return {
      { "255 = Pin deaktiviert", 255 },
      { "200 = Mux Ch0 (Zelle 1)", 200 },
      { "201 = Mux Ch1 (Zelle 2)", 201 },
      { "202 = Mux Ch2 (Zelle 3)", 202 },
      { "203 = Mux Ch3 (Zelle 4)", 203 },
      { "204 = Mux Ch4 (Zelle 5)", 204 },
      { "205 = Mux Ch5 (Zelle 6)", 205 },
      { "206 = Mux Ch6 (Board-V)", 206 },
      { "207 = Mux Ch7 (Servo-Curr)", 207 },
      { "26 = Direkt ADC0 (GPIO 26)", 26 },
      { "27 = Direkt ADC1 (GPIO 27)", 27 },
      { "28 = Direkt ADC2 (GPIO 28)", 28 },
      { "29 = Direkt ADC3 (GPIO 29)", 29 }
    }
  end

  -- 3. Klartext-Listen aus lang_de.lua (falls vorhanden) oder direkte Definitionen
  if pId == 32 then
    raw = LP.opt_proto or {
      { 83, "'S' = FrSky S.Port" },
      { 67, "'C' = CRSF / ELRS" },
      { 74, "'J' = Jeti ExBus" },
      { 72, "'H' = Graupner HoTT" },
      { 77, "'M' = Multiplex MSB" },
      { 73, "'I' = FlySky iBus" },
      { 70, "'F' = Futaba S.Bus2" },
      { 76, "'L' = Spektrum SRXL2" },
      { 69, "'E' = ExpressLRS" }
    }
  elseif pId == 148 then
    raw = LP.opt_board or {
      { 0, "0 = Standard RP2040 / Pico" },
      { 1, "1 = Pimoroni Servo 2040" },
      { 2, "2 = Waveshare RP2040-Zero" }
    }
  elseif pId == 33 then
    raw = LP.opt_gps or {
      { 85, "'U' = Ublox GPS" },
      { 67, "'C' = CADIS GPS" },
      { 69, "'E' = EBYTE GPS" }
    }
  elseif pId == 47 then
    raw = LP.opt_failsafe or {
      { 72, "'H' = Hold (Halten)" },
      { 67, "'C' = Custom (Feste Werte)" }
    }
  elseif pId == 52 then
    raw = LP.opt_pwm_hz or {
      { 50,  "50 Hz (Analog-Servos)" },
      { 100, "100 Hz (Digital-Servos)" },
      { 200, "200 Hz (Schnelle Digital)" },
      { 333, "333 Hz (High-Speed)" }
    }
  elseif pId == 96 then
    raw = LP.opt_autolevel or {
      { 0,  "0 = Aus (Rate / Daempfung)" },
      { 1,  "1 = Ein (Horizont / Autolevel)" },
      { 78, "'N' = Aus (Normal)" },
      { 89, "'Y' = Ein (Yes)" }
    }
  elseif pId == 97 or pId == 98 then
    raw = (pId == 97) and LP.opt_orient_h or LP.opt_orient_v
    if not raw then
      raw = {
        { 0, "0 = Standard (0 Grad)" },
        { 1, "1 = +90 Grad" },
        { 2, "2 = 180 Grad (Kopf)" },
        { 3, "3 = -90 Grad / 270 Grad" },
        { 4, "4 = Rechts gekippt" },
        { 5, "5 = Links gekippt" }
      }
    end
  end

  if raw then
    -- Umwandeln in Ethos ChoiceField-Format: { { "Text", wert }, ... }
    local choices = {}
    for _, item in ipairs(raw) do
      choices[#choices + 1] = { tostring(item[2]), item[1] }
    end
    return choices
  end

  return nil
end

local function filterParams()
  paramState.filtered = {}
  local selCat = ctx.categories[paramState.catIdx]
  for i = 1, #ctx.params do
    local p = ctx.params[i]
    if p.cat == selCat then
      paramState.filtered[#paramState.filtered + 1] = p
    end
  end
  if paramState.selIdx > #paramState.filtered then paramState.selIdx = 1 end
  local cur = paramState.filtered[paramState.selIdx]
  if cur then
    paramState.id = cur.id
    paramState.loaded = false
    ctx.sendSubCmd(0x05, { cur.id })
  end
end

local function buildParamTab()
  if #paramState.filtered == 0 then filterParams() end

  local catChoices = {}
  for i = 1, #ctx.categories do catChoices[#catChoices + 1] = { ctx.categories[i], i } end

  local lineCat = form.addLine("Kategorie")
  form.addChoiceField(lineCat, nil, catChoices,
    function() return paramState.catIdx end,
    function(v) paramState.catIdx = v; paramState.selIdx = 1; filterParams(); ctx.rebuild() end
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
        ctx.sendSubCmd(0x05, { item.id })
      end
      ctx.rebuild()
    end
  )

  local lineInfo = form.addLine("Bereich / Ist")
  if paramState.loaded then
    form.addStaticText(lineInfo, nil, string.format("#%d = %d (Min:%d Max:%d Sc:%d)",
      paramState.id, paramState.val, paramState.minVal, paramState.maxVal, paramState.scale))
  else
    form.addStaticText(lineInfo, nil, string.format("ID #%d (warte auf Antwort...)", paramState.id))
  end

  -- Pruefen, ob fuer diesen Parameter eine Klartext-Auswahlliste existiert!
  local enumOpts = getEnumOptionsForParam(paramState.id)
  if enumOpts then
    -- Falls der aktuelle Wert vom RP2040 noch nicht in der Liste steht, dynamisch ergaenzen
    local found = false
    for _, opt in ipairs(enumOpts) do
      if opt[2] == paramState.val then found = true; break end
    end
    if not found then
      table.insert(enumOpts, 1, { string.format("%d = Aktueller Wert", paramState.val), paramState.val })
    end

    local lineVal = form.addLine("Auswahl (Klartext)")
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
      ctx.addLog(string.format("Frage #%d ab...", item.id))
      ctx.sendSubCmd(0x05, { item.id })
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
      ctx.sendSubCmd(0x07, { item.id, b1, b2, b3, b4 })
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
    ctx.sendSubCmd(0x08, { 0x01 })
  end)
  form.addTextButton(line1, s1[2], "Save & Reboot", function()
    confirmReset = false
    ctx.addLog("Sende: Save & Reboot")
    ctx.sendSubCmd(0x08, { 0x02 })
  end)

  local line2 = form.addLine("Verwerfen & Reset")
  local s2 = form.getFieldSlots(line2, { 0, 0 })
  form.addTextButton(line2, s2[1], "Drop & Reboot", function()
    confirmReset = false
    ctx.addLog("Sende: Drop & Reboot")
    ctx.sendSubCmd(0x08, { 0x04 })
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
      ctx.sendSubCmd(0x08, { 0x03 })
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
    [1] = { "Pin-Manager:", "1. GPIO 0..29 im Raster waehlen (Touch/Drehrad).", "2. Oben Funktion waehlen & 'Senden' druecken." },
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
      if screensMod and screensMod.onTabEnter then screensMod.onTabEnter(ctx, v) end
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
-- TELEMETRIE EMPFANG (CRSF / ELRS)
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
  elseif subCmd == SUB.VAL_REPLY and #data >= 10 then
    local pId = data[5]
    local val = readInt32(data, 7)
    ctx.addLog(string.format("RP2040: #%d = %d", pId, val))
    if pId == paramState.id then
      paramState.val = val
      if #data >= 20 then
        paramState.minVal = readInt32(data, 11)
        paramState.maxVal = readInt32(data, 15)
        paramState.scale  = (data[19] * 256) + data[20]
        if paramState.scale == 0 then paramState.scale = 1 end
      end
      paramState.loaded = true
      if ctx.currentTab == 2 then ctx.rebuild() end
    end
  end

  if screensMod and screensMod.onMessage then
    screensMod.onMessage(ctx, subCmd, data)
  end
end

local function pollCrsf()
  if not crsfSensor then return end
  for _ = 1, 4 do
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

--------------------------------------------------------------------------------
-- LIFECYCLE
--------------------------------------------------------------------------------
local bootStage = 0

local function create()
  bootStage      = 0
  statusField    = nil
  spTxQueue      = {}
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
  ctx.logs       = { "oXsConfig bereit." }

  local seen = {}
  for i = 1, #ctx.params do
    local c = ctx.params[i].cat
    if c and not seen[c] then
      seen[c] = true
      ctx.categories[#ctx.categories + 1] = c
    end
  end
  if #ctx.categories == 0 then ctx.categories = { "System" } end

  crsfSensor  = (crsf and crsf.getSensor) and crsf.getSensor() or nil
  sportSensor = (not crsfSensor and sport and sport.getSensor) and (sport.getSensor({ appId = 0x52F0 }) or sport.getSensor()) or nil

  ctx.rebuild()
  return {}
end

local function close(widget)
  statusField = nil
  spTxQueue   = {}
  collectgarbage("collect")
end

local function wakeup(widget)
  if bootStage == 0 then
    bootStage = 1
    ctx.rebuild()
    if screensMod and screensMod.onTabEnter then screensMod.onTabEnter(ctx, 1) end
  end

  if crsfSensor then
    pollCrsf()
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

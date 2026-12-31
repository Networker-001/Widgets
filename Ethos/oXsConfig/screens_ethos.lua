-- /scripts/oXsConfig/screens_ethos.lua
-- Saubere Spezial-Tabs (Pins, Volt, Gyro, Stabi, Mix) passend zur neuen main.lua

local M = {}

local function readInt32(buf, pos)
  local val = ((buf[pos] * 256 + buf[pos + 1]) * 256 + buf[pos + 2]) * 256 + buf[pos + 3]
  if val >= 2147483648 then val = val - 4294967296 end
  return val
end

local function writeInt32(val)
  if val < 0 then val = val + 4294967296 end
  local b4 = val % 256; val = math.floor(val / 256)
  local b3 = val % 256; val = math.floor(val / 256)
  local b2 = val % 256; val = math.floor(val / 256)
  local b1 = val % 256
  return b1, b2, b3, b4
end

local function writeInt16BE(tbl, val)
  if val < 0 then val = val + 65536 end
  tbl[#tbl + 1] = math.floor(val / 256) % 256
  tbl[#tbl + 1] = val % 256
end

local function getTelemetryVal(name)
  if not name or name == "---" then return 0 end
  local src = system.getSource(name)
  if src then
    local v = src:value()
    if type(v) == "number" then return v end
  end
  return 0
end

--------------------------------------------------------------------------------
-- 1. PINS-MANAGER (Tab 1)
--------------------------------------------------------------------------------
local pinState = {
  selGpio   = 0,
  selFuncId = 0,
  gpioMap   = {},
  pinParams = nil
}

local function isPinParamId(id)
  return (id >= 2 and id <= 31) or (id >= 99 and id <= 102) or (id >= 112 and id <= 114)
      or id == 54 or id == 56 or id == 116
end

local function isFuncAllowedOnGpio(paramId, gpio)
  -- 1. ADC / Spannung (#24..27 = Volt 1..4): nur GPIO 26..29
  if (paramId >= 24 and paramId <= 27) then
    return (gpio >= 26 and gpio <= 29)
  end
  -- 2. I2C SDA (#28): nur Hardware-I2C-SDA (0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 26)
  if paramId == 28 then
    return (gpio % 4 == 0 or gpio % 4 == 2) and (gpio <= 20 or gpio == 26)
  end
  -- 3. I2C SCL (#29): nur Hardware-I2C-SCL (1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 27)
  if paramId == 29 then
    return (gpio % 4 == 1 or gpio % 4 == 3) and (gpio <= 21 or gpio == 27)
  end
  -- 4. Hardware-UART GPS RX/TX (#20 = GPS TX, #21 = GPS RX): nur Hardware-UART Pins
  if paramId == 20 then
    return (gpio == 0 or gpio == 4 or gpio == 8 or gpio == 12 or gpio == 16 or gpio == 20)
  end
  if paramId == 21 then
    return (gpio == 1 or gpio == 5 or gpio == 9 or gpio == 13 or gpio == 17 or gpio == 21)
  end
  -- 5. Alle anderen digitalen Funktionen (PWM, PIO-TLM, CRSF, RGB, SPI, LoRa, RPM): GPIO 0..29
  return (gpio >= 0 and gpio <= 29)
end


local function getGpioHwHint(g)
  if g == 0 or g == 4 or g == 8 or g == 12 or g == 16 or g == 20 then
    return "UART TX / I2C SDA / PWM"
  elseif g == 1 or g == 5 or g == 9 or g == 13 or g == 17 or g == 21 then
    return "UART RX / I2C SCL / PWM"
  elseif g == 2 or g == 6 or g == 10 or g == 14 or g == 18 then
    return "I2C SDA / PWM / PIO"
  elseif g == 3 or g == 7 or g == 11 or g == 15 or g == 19 then
    return "I2C SCL / PWM / PIO"
  elseif g == 26 then
    return "ADC0 (Volt) / I2C SDA"
  elseif g == 27 then
    return "ADC1 (Volt) / I2C SCL"
  elseif g == 28 or g == 29 then
    return "ADC2..3 (Volt) / Digital"
  end
  return "Digital I/O / PWM / PIO"
end

local function initPinParams(ctx)
  if pinState.pinParams then return end
  pinState.pinParams = {}
  for i = 1, #ctx.params do
    local p = ctx.params[i]
    if isPinParamId(p.id) then
      pinState.pinParams[#pinState.pinParams + 1] = { id = p.id, name = p.name, gpio = 255 }
    end
  end
  for g = 0, 29 do pinState.gpioMap[g] = {} end
end

local pinCache = {
  ready  = false,
  bg     = {},
  txt    = {},
  infoBg = nil,
  infoL1 = "",
  infoL2 = "",
  colors = nil
}

local function refreshPinDrawCache()
  if not pinCache.colors then
    pinCache.colors = {
      green  = lcd.RGB(0, 125, 50),
      blue   = lcd.RGB(0, 95, 175),
      red    = lcd.RGB(210, 40, 40),
      yellow = lcd.RGB(250, 210, 20),
      white  = lcd.RGB(255, 255, 255),
      dark   = lcd.RGB(42, 46, 55)
    }
  end
  local C = pinCache.colors

  for g = 0, 29 do
    local assigned = pinState.gpioMap[g] or {}
    if #assigned > 1 then
      local sName = string.gsub(assigned[1].name, "^Pin ", "")
      pinCache.bg[g]  = C.red
      pinCache.txt[g] = string.format("%02d:!%dx %s", g, #assigned, sName)
    elseif #assigned == 1 then
      local sName = string.gsub(assigned[1].name, "^Pin ", "")
      pinCache.bg[g]  = C.blue
      pinCache.txt[g] = string.format("%02d: %s", g, sName)
    else
      pinCache.bg[g]  = C.green
      pinCache.txt[g] = string.format("%02d: frei", g)
    end
  end

  local g = pinState.selGpio
  local assigned = pinState.gpioMap[g] or {}
  pinCache.infoBg = C.dark
  pinCache.infoL1 = string.format("Auswahl: GPIO %02d", g)
  pinCache.infoL2 = "Status: FREI"

  if #assigned > 1 then
    pinCache.infoBg = C.red
    pinCache.infoL2 = string.format("KONFLIKT (%dx)", #assigned)
  elseif #assigned == 1 then
    pinCache.infoBg = C.blue
    pinCache.infoL2 = string.gsub(assigned[1].name, "^Pin ", "")
  elseif pinState.selFuncId > 0 and pinState.pinParams then
    for i = 1, #pinState.pinParams do
      if pinState.pinParams[i].id == pinState.selFuncId then
        pinCache.infoL2 = "Neu: " .. string.gsub(pinState.pinParams[i].name, "^Pin ", "")
        break
      end
    end
  end

  pinCache.ready = true
end

local function rebuildGpioMap()
  for g = 0, 29 do pinState.gpioMap[g] = {} end
  for i = 1, #pinState.pinParams do
    local p = pinState.pinParams[i]
    if p.gpio >= 0 and p.gpio <= 29 then
      local list = pinState.gpioMap[p.gpio]
      list[#list + 1] = p
    end
  end
  refreshPinDrawCache()
end

local function syncFuncToGpio()
  local assigned = pinState.gpioMap[pinState.selGpio] or {}
  if #assigned > 0 and isFuncAllowedOnGpio(assigned[1].id, pinState.selGpio) then
    pinState.selFuncId = assigned[1].id
  else
    pinState.selFuncId = 0
  end
end

local function updatePinSelectionOnly(ctx, g)
  pinState.selGpio = g
  syncFuncToGpio()
  refreshPinDrawCache()
  ctx.rebuild()
  ctx.invalidate()
end

function M.getPinLeftLabel()
  return string.format("GPIO %02d", pinState.selGpio)
end

local function buildPinsTab(ctx)
  initPinParams(ctx)
  local g = pinState.selGpio

  -- Statuszeile nur ueberschreiben, wenn gerade kein Sendevorgang / keine OK-Meldung angezeigt wird!
  if not pinState.keepStatusUntil or os.clock() > pinState.keepStatusUntil then
    local assigned = pinState.gpioMap[g] or {}
    if #assigned > 1 then
      ctx.setStatusText(string.format("KONFLIKT! (#%d & #%d)", assigned[1].id, assigned[2].id))
    elseif #assigned == 1 then
      local sName = string.gsub(assigned[1].name, "^Pin ", "")
      ctx.setStatusText(string.format("#%d %s (%s)", assigned[1].id, sName, getGpioHwHint(g)))
    else
      ctx.setStatusText(string.format("FREI (%s)", getGpioHwHint(g)))
    end
  end

  local funcChoices = { { "Frei (deaktivieren)", 0 } }
  for i = 1, #pinState.pinParams do
    local p = pinState.pinParams[i]
    if isFuncAllowedOnGpio(p.id, g) then
      local shortName = string.gsub(p.name, "^Pin ", "")
      funcChoices[#funcChoices + 1] = { string.format("#%d %s", p.id, shortName), p.id }
    end
  end

  local lPin = form.addLine("Wahl")
  local slots = form.getFieldSlots(lPin, { 0, 125, 95 })

  form.addChoiceField(lPin, slots[1], funcChoices,
    function() return pinState.selFuncId end,
    function(v)
      pinState.selFuncId = v
      refreshPinDrawCache()
      ctx.invalidate()
    end
  )

  form.addTextButton(lPin, slots[2], "Senden", function()
    local b1, b2, b3, b4 = writeInt32(255)
    local didSend = false
    if pinState.selFuncId == 0 then
      local curAssigned = pinState.gpioMap[pinState.selGpio] or {}
      for i = 1, #curAssigned do
        curAssigned[i].gpio = 255
        ctx.sendSubCmd(0x07, { curAssigned[i].id, b1, b2, b3, b4 })
        didSend = true
      end
      if didSend then
        pinState.keepStatusUntil = os.clock() + 3.0
        ctx.addLog(string.format("GPIO %d freigegeben", pinState.selGpio))
      else
        ctx.addLog(string.format("GPIO %d ist bereits frei.", pinState.selGpio))
      end
    else
      if not isFuncAllowedOnGpio(pinState.selFuncId, pinState.selGpio) then
        ctx.addLog(string.format("ERR: #%d nicht auf GPIO %d erlaubt!", pinState.selFuncId, pinState.selGpio))
        ctx.feedback("err")
        return
      end
      local g1, g2, g3, g4 = writeInt32(pinState.selGpio)
      ctx.sendSubCmd(0x07, { pinState.selFuncId, g1, g2, g3, g4 })
      for i = 1, #pinState.pinParams do
        if pinState.pinParams[i].id == pinState.selFuncId then
          pinState.pinParams[i].gpio = pinState.selGpio
        end
      end
      pinState.keepStatusUntil = os.clock() + 3.0
      ctx.addLog(string.format("#%d -> GPIO %d gesendet", pinState.selFuncId, pinState.selGpio))
      didSend = true
    end
    rebuildGpioMap()
    refreshPinDrawCache()
    ctx.invalidate()
  end)

  form.addTextButton(lPin, slots[3], "Lesen", function()
    pinState.keepStatusUntil = os.clock() + 3.0
    ctx.rxHistory     = {}
    ctx.readStartTime = os.clock()
    ctx.readNextSec   = 1
    ctx.addLog("Lese alle 30 GPIOs...")
    ctx.rebuild()
    ctx.invalidate()
    ctx.sendSubCmd(0x0A, { 0 })
  end)
end


local function getGridGeometry()
  local w, h = lcd.getWindowSize()
  local topY = 185
  local availH = h - topY - 4
  local rowH = math.max(24, math.floor(availH / 8))
  local colW = math.floor((w - 40) / 4)
  return 8, topY, colW, rowH
end

local function paintPinsGrid(ctx)
  initPinParams(ctx)
  local startX, startY, colW, rowH = getGridGeometry()
  local colGreen  = lcd.RGB(0, 125, 50)
  local colBlue   = lcd.RGB(0, 95, 175)
  local colRed    = lcd.RGB(210, 40, 40)
  local colYellow = lcd.RGB(250, 210, 20)
  local colWhite  = lcd.RGB(255, 255, 255)
  local colDark   = lcd.RGB(42, 46, 55)
  local yOff      = math.floor((rowH - 22) / 2)

  lcd.font(FONT_STD)

  for g = 0, 29 do
    local colIdx = math.floor(g / 8)
    local rowIdx = g % 8
    local bx = startX + colIdx * (colW + 8)
    local by = startY + rowIdx * rowH

    local assigned = pinState.gpioMap[g] or {}
    local bg = colGreen
    local txt = string.format("%02d: frei", g)

    if #assigned > 1 then
      local sName = string.gsub(assigned[1].name, "^Pin ", "")
      bg = colRed
      txt = string.format("%02d:!%dx %s", g, #assigned, sName)
    elseif #assigned == 1 then
      local sName = string.gsub(assigned[1].name, "^Pin ", "")
      bg = colBlue
      txt = string.format("%02d: %s", g, sName)
    end

    lcd.color(bg)
    lcd.drawFilledRectangle(bx, by, colW, rowH - 3)

    if g == pinState.selGpio then
      lcd.color(colYellow)
      lcd.drawRectangle(bx, by, colW, rowH - 3)
      lcd.drawRectangle(bx + 1, by + 1, colW - 2, rowH - 5)
    end

    lcd.color(colWhite)
    lcd.drawText(bx + 6, by + yOff, txt, LEFT)
  end

  local infoX = startX + 3 * (colW + 8)
  local infoY = startY + 6 * rowH
  local infoH = (rowH * 2) - 3

  local g = pinState.selGpio
  local assigned = pinState.gpioMap[g] or {}
  local boxBg = colDark
  local line1 = string.format("Auswahl: GPIO %02d", g)
  local line2 = "Status: FREI"

  if #assigned > 1 then
    boxBg = colRed
    line2 = string.format("KONFLIKT (%dx)", #assigned)
  elseif #assigned == 1 then
    boxBg = colBlue
    line2 = string.gsub(assigned[1].name, "^Pin ", "")
  elseif pinState.selFuncId > 0 then
    for i = 1, #pinState.pinParams do
      if pinState.pinParams[i].id == pinState.selFuncId then
        line2 = "Neu: " .. string.gsub(pinState.pinParams[i].name, "^Pin ", "")
        break
      end
    end
  end

  lcd.color(boxBg)
  lcd.drawFilledRectangle(infoX, infoY, colW, infoH)
  lcd.color(colYellow)
  lcd.drawRectangle(infoX, infoY, colW, infoH)

  lcd.font(FONT_S)
  lcd.color(colYellow)
  lcd.drawText(infoX + 6, infoY + 4, line1, LEFT)
  lcd.color(colWhite)
  lcd.drawText(infoX + 6, infoY + math.floor(infoH / 2) + 2, line2, LEFT)
end

local function handlePinsTouch(ctx, x, y)
  local startX, startY, colW, rowH = getGridGeometry()
  if y < startY then return false end

  for g = 0, 29 do
    local colIdx = math.floor(g / 8)
    local rowIdx = g % 8
    local bx = startX + colIdx * (colW + 8)
    local by = startY + rowIdx * rowH
    if x >= bx and x <= (bx + colW) and y >= by and y <= (by + rowH) then
      updatePinSelectionOnly(ctx, g)
      return true
    end
  end
  return false
end

--------------------------------------------------------------------------------
-- 2. VOLT / STROM KALIBRIERUNG (Tab 3)
--------------------------------------------------------------------------------
local voltState = {
  slotIdx = 1, sensorIdx = 2, targetCenti = 2220,
  scale = 1000, offset = 0, p1Set = false, p1RawMv = 0, p1Soll = 0
}
local voltScaleIds  = { 34, 35, 36, 37, 132, 133, 134, 135, 136, 137, 138, 139 }
local voltOffsetIds = { 38, 39, 40, 41, 140, 141, 142, 143, 144, 145, 146, 147 }
local slotHints     = {
  "Volt 1 (ADC0)", "Volt 2 (ADC1/Curr)", "Volt 3 (ADC2)", "Volt 4 (ADC3)",
  "Volt 5 (Zelle 1)", "Volt 6 (Zelle 2)", "Volt 7 (Zelle 3)", "Volt 8 (Zelle 4)",
  "Volt 9 (Zelle 5)", "Volt 10 (Zelle 6)", "Volt 11 (Board-V)", "Volt 12 (Servo-Curr)"
}
local sensorNames   = {
  "---", "RxBt", "VFAS", "A3", "A4", "Current",
  "LiPo", "Cells", "Cell 1", "Cell 2", "Cell 3", "Cell 4", "Cell 5", "Cell 6"
}

local function reqVoltSlot(ctx)
  ctx.sendSubCmd(0x05, { voltScaleIds[voltState.slotIdx] })
  ctx.sendSubCmd(0x05, { voltOffsetIds[voltState.slotIdx] })
end

local function buildVoltTab(ctx)
  local slotChoices = {}
  for i = 1, 12 do slotChoices[#slotChoices + 1] = { slotHints[i], i } end
  local sChoices = {}
  for i = 1, #sensorNames do sChoices[#sChoices + 1] = { sensorNames[i], i } end

  local lIn = form.addLine("Eingang / Sensor")
  local inSlots = form.getFieldSlots(lIn, { 0, 0 })
  form.addChoiceField(lIn, inSlots[1], slotChoices,
    function() return voltState.slotIdx end,
    function(v)
      voltState.slotIdx = v
      voltState.p1Set = false
      if v == 2 or v == 12 then voltState.sensorIdx = 6; voltState.targetCenti = 0
      elseif v >= 5 and v <= 10 then voltState.sensorIdx = 8 + (v - 4); voltState.targetCenti = 380
      else voltState.sensorIdx = 2; voltState.targetCenti = 2220 end
      reqVoltSlot(ctx)
      ctx.rebuild()
    end
  )
  form.addChoiceField(lIn, inSlots[2], sChoices,
    function() return voltState.sensorIdx end,
    function(v)
      voltState.sensorIdx = v
      if sensorNames[v] == "Current" then voltState.targetCenti = 0 end
      ctx.rebuild()
    end
  )

  local curSName = sensorNames[voltState.sensorIdx] or "---"
  local isCurr   = (curSName == "Current")
  local unitTxt  = isCurr and "A" or "V"
  local liveVal  = getTelemetryVal(curSName)
  local p1Info   = voltState.p1Set and string.format(" | P1: %.2f%s", voltState.p1Soll, unitTxt) or ""

  local lLive = form.addLine("Istwert / Status")
  form.addStaticText(lLive, nil, string.format("Ist: %.2f %s%s (Sc: %.3f | Off: %dmV)", liveVal, unitTxt, p1Info, voltState.scale / 1000.0, voltState.offset))

  local lSoll = form.addLine(isCurr and "Messgeraet Soll (A)" or "Messgeraet Soll (V)")
  local nfSoll = form.addNumberField(lSoll, nil, 0, 10000,
    function() return voltState.targetCenti end,
    function(v) voltState.targetCenti = v end
  )
  if nfSoll.decimals then nfSoll:decimals(2) end

  local lBtn = form.addLine("Abgleich")
  local bSlots = form.getFieldSlots(lBtn, { 0, 0, 0 })
  form.addTextButton(lBtn, bSlots[1], voltState.p1Set and "P1: Neu" or "P1: Tief/Null", function()
    local ist = getTelemetryVal(curSName)
    local soll = voltState.targetCenti / 100.0
    local scF = (voltState.scale ~= 0) and (voltState.scale / 1000.0) or 1.0
    voltState.p1Set = true
    voltState.p1RawMv = ((ist * 1000.0) + voltState.offset) / scF
    voltState.p1Soll = soll
    if math.abs(soll) < 0.005 then
      voltState.offset = math.floor((voltState.p1RawMv * scF) + 0.5)
      local o1, o2, o3, o4 = writeInt32(voltState.offset)
      ctx.sendSubCmd(0x07, { voltOffsetIds[voltState.slotIdx], o1, o2, o3, o4 })
    end
    ctx.addLog(string.format("P1 gesetzt (Soll %.2f %s)", soll, unitTxt))
    ctx.rebuild()
  end)

  form.addTextButton(lBtn, bSlots[2], "P2 -> Abgleich", function()
    local ist = getTelemetryVal(curSName)
    local soll = voltState.targetCenti / 100.0
    local scF = (voltState.scale ~= 0) and (voltState.scale / 1000.0) or 1.0
    if voltState.p1Set then
      local p2Raw = ((ist * 1000.0) + voltState.offset) / scF
      local dAdc = p2Raw - voltState.p1RawMv
      if math.abs(dAdc) < 5.0 then ctx.addLog("ERR: P1/P2 zu nah!"); return end
      voltState.scale = math.max(1, math.floor(((soll - voltState.p1Soll) * 1000.0 / dAdc) + 0.5))
      voltState.offset = math.floor(((voltState.p1RawMv * (voltState.scale / 1000.0)) - (voltState.p1Soll * 1000.0)) + 0.5)
    else
      if ist <= 0.05 then ctx.addLog("ERR: Ist-Wert <= 0.05"); return end
      voltState.scale = math.max(1, math.floor((voltState.scale * (soll / ist)) + 0.5))
    end
    local s1, s2, s3, s4 = writeInt32(voltState.scale)
    local o1, o2, o3, o4 = writeInt32(voltState.offset)
    ctx.sendSubCmd(0x07, { voltScaleIds[voltState.slotIdx], s1, s2, s3, s4 })
    ctx.sendSubCmd(0x07, { voltOffsetIds[voltState.slotIdx], o1, o2, o3, o4 })
    ctx.addLog(string.format("Volt %d Abgleich OK", voltState.slotIdx))
    ctx.rebuild()
  end)

  form.addTextButton(lBtn, bSlots[3], "Manuell senden", function()
    local s1, s2, s3, s4 = writeInt32(voltState.scale)
    local o1, o2, o3, o4 = writeInt32(voltState.offset)
    ctx.sendSubCmd(0x07, { voltScaleIds[voltState.slotIdx], s1, s2, s3, s4 })
    ctx.sendSubCmd(0x07, { voltOffsetIds[voltState.slotIdx], o1, o2, o3, o4 })
  end)

  local lScale = form.addLine("Scale / Offset (mV)")
  local scSlots = form.getFieldSlots(lScale, { 0, 0 })
  local nfSc = form.addNumberField(lScale, scSlots[1], 1, 100000,
    function() return voltState.scale end,
    function(v) voltState.scale = v end
  )
  if nfSc.decimals then nfSc:decimals(3) end

  form.addNumberField(lScale, scSlots[2], -50000, 50000,
    function() return voltState.offset end,
    function(v) voltState.offset = v end
  )
end

--------------------------------------------------------------------------------
-- 3. GYRO 6-LAGEN KALIBRIERUNG (Tab 4)
--------------------------------------------------------------------------------
local gyroState = {
  poseIdx  = 1,
  measured = { false, false, false, false, false, false },
  pending  = 0,
  lastMode = 0
}

local poseNames = {
  "1: Normal (Waagerecht)", "2: Rueckenlage (Kopf)",
  "3: Linke Flaeche unten", "4: Rechte Flaeche unten",
  "5: Nase nach oben",      "6: Nase nach unten"
}

local poseHints = {
  "Modell normal waagerecht auf Tisch stellen.",
  "Modell 180 Grad gedreht auf den Ruecken legen.",
  "Linke Tragflaeche senkrecht nach unten halten.",
  "Rechte Tragflaeche senkrecht nach unten halten.",
  "Rumpf senkrecht halten, Nase zeigt nach OBEN.",
  "Rumpf senkrecht halten, Nase zeigt nach UNTEN."
}

local function getAttitudeDeg()
  local rSrc = system.getSource("Roll") or system.getSource("Rol")
  local pSrc = system.getSource("Pitch") or system.getSource("Ptch") or system.getSource("Nick")
  local r = (rSrc and rSrc:value()) or 0
  local p = (pSrc and pSrc:value()) or 0
  if math.abs(r) <= 3.2 and r ~= 0 then r = r * 57.2958 end
  if math.abs(p) <= 3.2 and p ~= 0 then p = p * 57.2958 end
  return r, p
end

local function buildGyroTab(ctx)
  local l1 = form.addLine("1. Einbaulage & Null")
  local s1 = form.getFieldSlots(l1, { 0, 0, 0, 0 })
  form.addTextButton(l1, s1[1], "Horiz", function() gyroState.lastMode = 1; ctx.sendSubCmd(0x08, { 0x10 }); ctx.invalidate() end)
  form.addTextButton(l1, s1[2], "Vert",  function() gyroState.lastMode = 2; ctx.sendSubCmd(0x08, { 0x13 }); ctx.invalidate() end)
  form.addTextButton(l1, s1[3], "Gyro0", function() gyroState.lastMode = 3; ctx.sendSubCmd(0x08, { 0x14 }); ctx.invalidate() end)
  form.addTextButton(l1, s1[4], "Reset", function()
    for i = 1, 6 do gyroState.measured[i] = false end
    gyroState.poseIdx = 1; gyroState.lastMode = 0
    ctx.sendSubCmd(0x08, { 0x15 }); ctx.rebuild(); ctx.invalidate()
  end)

  local pChoices = {}
  for i = 1, 6 do pChoices[#pChoices + 1] = { poseNames[i] .. (gyroState.measured[i] and " [OK]" or ""), i } end
  local lPose = form.addLine("2. 6-Lagen")
  local s2 = form.getFieldSlots(lPose, { 0, 125, 155 })
  form.addChoiceField(lPose, s2[1], pChoices,
    function() return gyroState.poseIdx end,
    function(v) gyroState.poseIdx = v; gyroState.lastMode = 0; ctx.invalidate() end
  )
  form.addTextButton(lPose, s2[2], "Messen", function()
    gyroState.lastMode = 0; gyroState.pending = gyroState.poseIdx
    ctx.sendSubCmd(0x08, { 0x11, gyroState.poseIdx }); ctx.invalidate()
  end)
  form.addTextButton(lPose, s2[3], "Abschliessen", function()
    gyroState.lastMode = 0; ctx.sendSubCmd(0x08, { 0x12 })
  end)
end

local function drawGyroPoseDiagram(cx, cy, idx)
  local colGreen, colOrange, colBlue, colRed, colYellow =
    lcd.RGB(0, 175, 70), lcd.RGB(240, 140, 20), lcd.RGB(50, 150, 255), lcd.RGB(230, 60, 60), lcd.RGB(250, 215, 25)
  if idx == 1 then
    lcd.color(colGreen); lcd.drawLine(cx - 55, cy, cx + 55, cy); lcd.drawLine(cx, cy, cx, cy - 26)
    lcd.color(colYellow); lcd.drawFilledCircle(cx, cy, 6)
  elseif idx == 2 then
    lcd.color(colOrange); lcd.drawLine(cx - 55, cy, cx + 55, cy); lcd.drawLine(cx, cy, cx, cy + 26)
    lcd.color(colYellow); lcd.drawFilledCircle(cx, cy, 6)
  elseif idx == 3 then
    lcd.color(colGreen); lcd.drawLine(cx, cy - 38, cx, cy + 38); lcd.drawLine(cx, cy, cx + 24, cy)
    lcd.color(colYellow); lcd.drawFilledCircle(cx, cy, 6)
  elseif idx == 4 then
    lcd.color(colGreen); lcd.drawLine(cx, cy - 38, cx, cy + 38); lcd.drawLine(cx, cy, cx - 24, cy)
    lcd.color(colYellow); lcd.drawFilledCircle(cx, cy, 6)
  elseif idx == 5 then
    lcd.color(colBlue); lcd.drawLine(cx, cy - 36, cx, cy + 36); lcd.drawLine(cx, cy - 36, cx - 14, cy - 16); lcd.drawLine(cx, cy - 36, cx + 14, cy - 16)
  elseif idx == 6 then
    lcd.color(colRed); lcd.drawLine(cx, cy - 36, cx, cy + 36); lcd.drawLine(cx, cy + 36, cx - 14, cy + 16); lcd.drawLine(cx, cy + 36, cx + 14, cy + 16)
  end
end

local function paintGyroGraphic()
  local w, h = lcd.getWindowSize()
  local topY = 235
  local boxH = h - topY - 8
  if boxH < 80 then return end

  local colBg, colBorder, colGreen, colBlue, colGrey, colYellow, colWhite =
    lcd.RGB(38, 42, 50), lcd.RGB(110, 115, 125), lcd.RGB(0, 130, 55), lcd.RGB(0, 95, 175), lcd.RGB(70, 75, 85), lcd.RGB(250, 210, 20), lcd.RGB(255, 255, 255)

  lcd.color(colBg); lcd.drawFilledRectangle(8, topY, w - 16, boxH)
  lcd.color(colBorder); lcd.drawRectangle(8, topY, w - 16, boxH)

  local diagIdx = (gyroState.lastMode == 1 and 1) or (gyroState.lastMode == 2 and 5) or gyroState.poseIdx
  drawGyroPoseDiagram(85, topY + math.floor(boxH / 2), diagIdx)

  local midX = 165
  lcd.font(FONT_STD); lcd.color(colYellow); lcd.drawText(midX, topY + 8, poseNames[gyroState.poseIdx], LEFT)
  lcd.font(FONT_S); lcd.color(colWhite); lcd.drawText(midX, topY + 34, poseHints[gyroState.poseIdx], LEFT)

  local boxW, boxY = 52, topY + boxH - 42
  for i = 1, 6 do
    local bx = midX + (i - 1) * (boxW + 8)
    lcd.color(gyroState.measured[i] and colGreen or ((i == gyroState.poseIdx) and colBlue or colGrey))
    lcd.drawFilledRectangle(bx, boxY, boxW, 32)
    if i == gyroState.poseIdx then lcd.color(colYellow); lcd.drawRectangle(bx, boxY, boxW, 32) end
    lcd.color(colWhite); lcd.drawText(bx + math.floor(boxW / 2), boxY + 5, tostring(i), CENTER)
  end

  local rightX = w - 210
  local rDeg, pDeg = getAttitudeDeg()
  lcd.font(FONT_STD); lcd.color(colWhite)
  lcd.drawText(rightX, topY + 30, string.format("Roll:  %+6.1f°", rDeg), LEFT)
  lcd.drawText(rightX, topY + 70, string.format("Pitch: %+6.1f°", pDeg), LEFT)
end

local function handleGyroTouch(ctx, x, y)
  local _, h = lcd.getWindowSize()
  local boxY = (h - 8) - 42
  if y >= boxY and y <= (boxY + 32) then
    for i = 1, 6 do
      local bx = 165 + (i - 1) * 60
      if x >= bx and x <= (bx + 52) then
        gyroState.poseIdx = i; gyroState.lastMode = 0; ctx.rebuild(); ctx.invalidate()
        return true
      end
    end
  end
  return false
end

--------------------------------------------------------------------------------
-- 4. STABI SETUP (Tab 5) & 5. MIX AUTO-LEARN (Tab 6)
--------------------------------------------------------------------------------
local stabiState = { chAil = 1, chEle = 2, chRud = 3, gainAil = 127, gainEle = 127, gainRud = 127, autolevel = false, ctrlCh = 5 }

local function buildStabiTab(ctx)
  local lCh = form.addLine("Ruder-Kanaele (Q / H / S)")
  local sCh = form.getFieldSlots(lCh, { 0, 0, 0, 0 })
  form.addNumberField(lCh, sCh[1], 1, 16, function() return stabiState.chAil end, function(v) stabiState.chAil = v end)
  form.addNumberField(lCh, sCh[2], 1, 16, function() return stabiState.chEle end, function(v) stabiState.chEle = v end)
  form.addNumberField(lCh, sCh[3], 1, 16, function() return stabiState.chRud end, function(v) stabiState.chRud = v end)
  form.addTextButton(lCh, sCh[4], "Senden", function()
    for _, pair in ipairs({ {60, stabiState.chAil}, {61, stabiState.chEle}, {62, stabiState.chRud} }) do
      local b1, b2, b3, b4 = writeInt32(pair[2]); ctx.sendSubCmd(0x07, { pair[1], b1, b2, b3, b4 })
    end
  end)

  local lGain = form.addLine("Gains Q/H/S (0..127)")
  local sG = form.getFieldSlots(lGain, { 0, 0, 0, 0 })
  form.addNumberField(lGain, sG[1], 0, 127, function() return stabiState.gainAil end, function(v) stabiState.gainAil = v end)
  form.addNumberField(lGain, sG[2], 0, 127, function() return stabiState.gainEle end, function(v) stabiState.gainEle = v end)
  form.addNumberField(lGain, sG[3], 0, 127, function() return stabiState.gainRud end, function(v) stabiState.gainRud = v end)
  form.addTextButton(lGain, sG[4], "Senden", function()
    for _, pair in ipairs({ {90, stabiState.gainAil}, {91, stabiState.gainEle}, {92, stabiState.gainRud} }) do
      local b1, b2, b3, b4 = writeInt32(pair[2]); ctx.sendSubCmd(0x07, { pair[1], b1, b2, b3, b4 })
    end
  end)

  local lMode = form.addLine("Autolevel / Steuer-CH")
  local sM = form.getFieldSlots(lMode, { 0, 0 })
  form.addBooleanField(lMode, sM[1], function() return stabiState.autolevel end, function(v)
    stabiState.autolevel = v; local b1, b2, b3, b4 = writeInt32(v and 1 or 0); ctx.sendSubCmd(0x07, { 96, b1, b2, b3, b4 })
  end)
  form.addNumberField(lMode, sM[2], 1, 16, function() return stabiState.ctrlCh end, function(v)
    stabiState.ctrlCh = v; local b1, b2, b3, b4 = writeInt32(v); ctx.sendSubCmd(0x07, { 59, b1, b2, b3, b4 })
  end)
end

local function paintStabiHints()
  local w, h = lcd.getWindowSize()
  local topY = 293
  local boxH = h - topY
  if boxH < 70 then return end
  lcd.color(lcd.RGB(38, 42, 50)); lcd.drawFilledRectangle(8, topY, w - 16, boxH)
  lcd.color(lcd.RGB(110, 115, 125)); lcd.drawRectangle(8, topY, w - 16, boxH)
  lcd.font(FONT_STD); lcd.color(lcd.RGB(250, 210, 20)); lcd.drawText(18, topY + 6, "Boden-Test Wirkrichtung (wenn Stabi EIN):", LEFT)
  lcd.font(FONT_S); lcd.color(lcd.RGB(255, 255, 255))
  lcd.drawText(18, topY + 34, "1. Modell nach RECHTS kippen   -> Rechtes Querruder muss nach UNTEN!", LEFT)
  lcd.drawText(18, topY + 58, "2. Modell-Nase nach UNTEN      -> Hoehenruder muss nach OBEN!", LEFT)
  lcd.drawText(18, topY + 82, "3. Modell-Nase nach RECHTS     -> Seitenruder muss nach LINKS!", LEFT)
end

local mixSteps = {
  { id = 1, axis = "ail", dir =  1, field = "rRight", short = "Q-Rechts", prompt = "Schritt 1/6: Querruder voll nach RECHTS druecken & loslassen!" },
  { id = 2, axis = "ail", dir = -1, field = "rLeft",  short = "Q-Links",  prompt = "Schritt 2/6: Querruder voll nach LINKS druecken & loslassen!" },
  { id = 3, axis = "ele", dir = -1, field = "pUp",    short = "H-Ziehen", prompt = "Schritt 3/6: Hoehenruder voll ZIEHEN (unten) & loslassen!" },
  { id = 4, axis = "ele", dir =  1, field = "pDown",  short = "H-Drueck", prompt = "Schritt 4/6: Hoehenruder voll DRUECKEN (oben) & loslassen!" },
  { id = 5, axis = "rud", dir =  1, field = "yRight", short = "S-Rechts", prompt = "Schritt 5/6: Seitenruder voll nach RECHTS druecken & loslassen!" },
  { id = 6, axis = "rud", dir = -1, field = "yLeft",  short = "S-Links",  prompt = "Schritt 6/6: Seitenruder voll nach LINKS druecken & loslassen!" }
}

local mixState = { step = 0, peakHit = false, done = { false, false, false, false, false, false }, chData = {}, lastUiDraw = 0 }

local function getChannelUs(chIdx1Based)
  local src = system.getSource({ category = CATEGORY_CHANNEL, member = chIdx1Based - 1 })
  return math.floor(1500 + (((src and src:value()) or 0) * 512.0 / 1024.0) + 0.5)
end

local function getStickPctByAxis(axis)
  local names = (axis == "ail") and { "Aileron", "Querruder", "Quer", "Ail" }
             or ((axis == "ele") and { "Elevator", "Höhenruder", "Hoehenruder", "Hoehe", "Ele" }
             or { "Rudder", "Seitenruder", "Seite", "Rud" })
  for _, n in ipairs(names) do
    local s = system.getSource(n)
    if s and type(s:value()) == "number" then return (s:value() * 100.0) / 1024.0 end
  end
  return 0
end

local function startMixLearn(ctx)
  mixState.chData = {}; mixState.done = { false, false, false, false, false, false }; mixState.peakHit = false
  for ch = 1, 16 do
    local nUs = getChannelUs(ch)
    mixState.chData[ch] = { ch = ch, active = false, neutral = nUs, minUs = nUs, maxUs = nUs, rRight = 0, rLeft = 0, pUp = 0, pDown = 0, yRight = 0, yLeft = 0 }
  end
  mixState.step = 1
  ctx.addLog("Mitte erfasst! Schritt 1/6: Quer Rechts.")
  ctx.invalidate()
end

function M.wakeupMix(ctx)
  if mixState.step < 1 or mixState.step > 6 then return end
  local curStep = mixSteps[mixState.step]
  local pct = getStickPctByAxis(curStep.axis)
  if (pct * curStep.dir) >= 80 then
    mixState.peakHit = true
    for ch = 1, 16 do
      local curUs = getChannelUs(ch)
      local d = mixState.chData[ch]
      local delta = curUs - d.neutral
      if math.abs(delta) >= 40 then
        d.active = true
        if curUs < d.minUs then d.minUs = curUs end
        if curUs > d.maxUs then d.maxUs = curUs end
        if math.abs(delta) > math.abs(d[curStep.field]) then d[curStep.field] = delta end
      end
    end
  elseif mixState.peakHit and math.abs(pct) <= 15 then
    mixState.done[mixState.step] = true
    mixState.peakHit = false
    mixState.step = mixState.step + 1
    ctx.feedback("ok")
    ctx.invalidate()
    return
  end
  if (os.clock() - mixState.lastUiDraw) >= 0.25 then
    mixState.lastUiDraw = os.clock()
    ctx.invalidate()
  end
end

local function buildMixTab(ctx)
  local lBtn = form.addLine("Auto-Learn")
  local s = form.getFieldSlots(lBtn, { 0, 145, 0 })
  form.addTextButton(lBtn, s[1], mixState.step > 0 and "Neu starten" or "1. Mitte & Start", function() startMixLearn(ctx); ctx.rebuild() end)
  form.addTextButton(lBtn, s[2], "Ueberspringen", function()
    if mixState.step >= 1 and mixState.step <= 6 then mixState.peakHit = false; mixState.step = mixState.step + 1; ctx.invalidate() end
  end)
  form.addTextButton(lBtn, s[3], "2. Senden & Save", function()
    local list = {}
    for ch = 1, 16 do if mixState.chData[ch] and mixState.chData[ch].active then list[#list + 1] = mixState.chData[ch] end end
    if #list == 0 then ctx.addLog("ERR: Keine Kanaele gemessen!"); return end
    mixState.step = 7
    ctx.sendSubCmd(0x08, { 0x20 })
    for _, c in ipairs(list) do
      local args = { 0x21, c.ch }
      writeInt16BE(args, c.neutral); writeInt16BE(args, c.minUs); writeInt16BE(args, c.maxUs)
      writeInt16BE(args, c.rRight);  writeInt16BE(args, c.rLeft)
      writeInt16BE(args, c.pUp);     writeInt16BE(args, c.pDown)
      writeInt16BE(args, c.yRight);  writeInt16BE(args, c.yLeft)
      ctx.sendSubCmd(0x08, args)
    end
    ctx.sendSubCmd(0x08, { 0x22 })
    ctx.addLog(string.format("Auto-Learn (%d Kanaele) gesendet!", #list))
  end)
end

local function paintMixLiveBox()
  local w, h = lcd.getWindowSize()
  local topY = 195
  local boxH = h - topY - 8
  if boxH < 80 then return end
  lcd.color(lcd.RGB(38, 42, 50)); lcd.drawFilledRectangle(8, topY, w - 16, boxH)
  lcd.color(lcd.RGB(110, 115, 125)); lcd.drawRectangle(8, topY, w - 16, boxH)
  lcd.font(FONT_STD)
  local txt = (mixState.step >= 1 and mixState.step <= 6) and mixSteps[mixState.step].prompt
           or (mixState.step == 7 and "FERTIG! Jetzt oben '2. Senden & Save' druecken." or "Bereit: '1. Mitte & Start' druecken.")
  lcd.color(lcd.RGB(250, 210, 20)); lcd.drawText(16, topY + 8, txt, LEFT)

  local stepW = math.floor((w - 72) / 6)
  lcd.font(FONT_XS or FONT_S)
  for i = 1, 6 do
    local bx = 16 + (i - 1) * (stepW + 8)
    lcd.color(mixState.done[i] and lcd.RGB(0, 175, 70) or ((i == mixState.step) and lcd.RGB(0, 95, 175) or lcd.RGB(70, 75, 85)))
    lcd.drawFilledRectangle(bx, topY + 38, stepW, 28)
    lcd.color(lcd.RGB(255, 255, 255)); lcd.drawText(bx + math.floor(stepW / 2), topY + 42, mixSteps[i].short, CENTER)
  end

  lcd.font(FONT_S)
  local row = 0
  for ch = 1, 16 do
    local d = mixState.chData[ch]
    if d and d.active then
      local y = topY + 76 + row * 22
      if y + 18 > topY + boxH then break end
      lcd.color(lcd.RGB(250, 210, 20)); lcd.drawText(16, y, string.format("CH%02d (%d us):", d.ch, d.neutral), LEFT)
      lcd.color(lcd.RGB(255, 255, 255)); lcd.drawText(175, y, string.format("Q:%+d/%+d  H:%+d/%+d  S:%+d/%+d", d.rRight, d.rLeft, d.pUp, d.pDown, d.yRight, d.yLeft), LEFT)
      row = row + 1
    end
  end
end

--------------------------------------------------------------------------------
-- DISPATCHER
--------------------------------------------------------------------------------
function M.onTabEnter(ctx, tabIdx)
  if tabIdx == 1 then initPinParams(ctx); ctx.sendSubCmd(0x0A, { 0 })
  elseif tabIdx == 3 then reqVoltSlot(ctx)
  elseif tabIdx == 5 then for _, id in ipairs({ 90, 91, 92, 96, 59 }) do ctx.sendSubCmd(0x05, { id }) end end
end

function M.buildTab(ctx, tabIdx)
  if tabIdx == 1 then buildPinsTab(ctx)
  elseif tabIdx == 3 then buildVoltTab(ctx)
  elseif tabIdx == 4 then buildGyroTab(ctx)
  elseif tabIdx == 5 then buildStabiTab(ctx)
  elseif tabIdx == 6 then buildMixTab(ctx) end
end

function M.paint(ctx)
  if ctx.showHelp then return end
  if ctx.currentTab == 1 then paintPinsGrid(ctx)
  elseif ctx.currentTab == 4 then paintGyroGraphic()
  elseif ctx.currentTab == 5 then paintStabiHints()
  elseif ctx.currentTab == 6 then paintMixLiveBox() end
end

function M.event(ctx, category, value, x, y)
  if ctx.showHelp then return false end
  if ctx.currentTab == 1 then
    if category == EVT_TOUCH and value == TOUCH_END then return handlePinsTouch(ctx, x, y)
    elseif category == EVT_KEY then
      if value == KEY_ROTARY_RIGHT then updatePinSelectionOnly(ctx, (pinState.selGpio + 1) % 30); return true
      elseif value == KEY_ROTARY_LEFT then updatePinSelectionOnly(ctx, (pinState.selGpio - 1) % 30); return true end
    end
  elseif ctx.currentTab == 4 and category == EVT_TOUCH and value == TOUCH_END then
    return handleGyroTouch(ctx, x, y)
  end
  return false
end

function M.onMessage(ctx, subCmd, data)
  if subCmd == 0x0B and #data >= 30 then
    initPinParams(ctx)
    for i = 1, #pinState.pinParams do pinState.pinParams[i].gpio = 255 end
    local bitBuf, bitCnt, inIdx = 0, 0, 5
    for g = 0, 29 do
      while bitCnt < 7 do
        bitBuf = bitBuf + ((data[inIdx] or 0) * (2 ^ bitCnt))
        bitCnt = bitCnt + 8
        inIdx  = inIdx + 1
      end
      local ownerId = bitBuf % 128
      bitBuf = math.floor(bitBuf / 128)
      bitCnt = bitCnt - 7
      if ownerId > 0 then
        local found = false
        for i = 1, #pinState.pinParams do
          if pinState.pinParams[i].id == ownerId then
            pinState.pinParams[i].gpio = g
            found = true
            break
          end
        end
        if not found then
          local pName = "Sys #" .. tostring(ownerId)
          for i = 1, #ctx.params do
            if ctx.params[i].id == ownerId then pName = ctx.params[i].name; break end
          end
          pinState.pinParams[#pinState.pinParams + 1] = { id = ownerId, name = pName, gpio = g }
        end
      end
    end
    rebuildGpioMap()
    syncFuncToGpio()
    ctx.addLog("Pin-Belegung geladen (30 GPIOs)")
  elseif subCmd == 0x06 and #data >= 10 then
    local pId, val = data[5], readInt32(data, 7)
    if pId == voltScaleIds[voltState.slotIdx] then voltState.scale = val
    elseif pId == voltOffsetIds[voltState.slotIdx] then voltState.offset = val
    elseif pId == 90 then stabiState.gainAil = val
    elseif pId == 91 then stabiState.gainEle = val
    elseif pId == 92 then stabiState.gainRud = val
    elseif pId == 96 then stabiState.autolevel = (val == 1 or val == 89)
    elseif pId == 59 then stabiState.ctrlCh = val end
  elseif subCmd == 0x09 and #data >= 5 and data[5] == 0 and gyroState.pending >= 1 and gyroState.pending <= 6 then
    gyroState.measured[gyroState.pending] = true
    if gyroState.pending < 6 then gyroState.poseIdx = gyroState.pending + 1 end
    gyroState.pending = 0
  end
end

return M

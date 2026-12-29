--[[
####################################################################################
#                                                                                  #
#   AllTelemetry - Universal Telemetry Widget fuer EdgeTX (z. B. TX16S)            #
#                                                                                  #
####################################################################################
#                                                                                  #
#   BESCHREIBUNG:                                                                  #
#   Ressourcenschonendes Telemetrie-Widget im Dark-Blue/Gold-Design fuer EdgeTX.   #
#   Unterstuetzt ELRS-, FrSky-, INAV- und Betaflight-Sensoren.                     #
#                                                                                  #
#   FEATURES:                                                                      #
#   - 0 Prozent CPU-Last auf anderen Screens (kein background-Polling)             #
#   - Auto-Scan beim Anwaehlen des Screens + manueller Rescan-Trigger              #
#   - 3 Sortiermodi (1 = Themen-Bloecke, 2 = Alphabetisch A-Z, 3 = Slot-Reihenf.)  #
#   - Einstellbare Abfragerate (1 = 0.25s, 2 = 0.50s, 3 = 1.00s, 4 = 2.00s)        #
#   - Automatisches Multi-Spalten-Layout & Auto-Paging                             #
#                                                                                  #
#   INSTALLATION (EdgeTX):                                                         #
#   Als /WIDGETS/AllTele/main.lua auf der SD-Karte ablegen.                        #
#                                                                                  #
####################################################################################
#                                                                                  #
#   LIZENZ (MIT License):                                                          #
#   Copyright (c) 2026 Networker_001                                               #
#                                                                                  #
#   Hiermit wird unentgeltlich jeder Person, die eine Kopie dieser Software und    #
#   der zugehoerigen Dokumentationen (die "Software") erhaelt, die Erlaubnis       #
#   erteilt, sie uneingeschraenkt zu nutzen, inklusive und ohne Ausnahme mit dem   #
#   Recht, sie zu verwenden, zu kopieren, zu veraendern, zusammenzufuehren, zu     #
#   veroeffentlichen, zu verbreiten, zu unterlizenzieren und/oder zu verkaufen,    #
#   und Personen, denen diese Software ueberlassen wird, diese Rechte zu           #
#   verschaffen, unter den folgenden Bedingungen:                                  #
#                                                                                  #
#   Der obige Urheberrechtsvermerk und dieser Genehmigungsvermerk sind in allen    #
#   Kopien oder Teilkopien der Software beizulegen.                                #
#                                                                                  #
#   DIE SOFTWARE WIRD OHNE JEDE AUSDRUECKLICHE ODER IMPLIZIERTE GARANTIE           #
#   BEREITGESTELLT. DIE NUTZUNG IM FLUGBETRIEB ERFOLGT AUF EIGENE GEFAHR.          #
#                                                                                  #
####################################################################################
]]

-- EdgeTX Einheiten-Tabelle (Index 1 bis 25)
local unit_map = {
    "V", "A", "mA", "kts", "m/s", "f/s",
    "km/h", "mph", "m", "ft", "C", "F",
    "%", "mAh", "W", "mW", "dB", "rpm",
    "g", "deg", "rad", "ml", "fOz", "ml/m", "Hz"
}

-- Blacklist fuer Empfaenger- und Verbindungsdaten
local ignore_sensors = {
    ["RSSI"] = true, ["Rssi"] = true, ["1RSS"] = true, ["2RSS"] = true,
    ["RQly"] = true, ["RQLY"] = true, ["TQly"] = true, ["TQLY"] = true,
    ["TRSS"] = true, ["RFMD"] = true, ["TPWR"] = true, ["Ant"] = true, ["Anta"] = true,
    ["RSNR"] = true, ["Rsnr"] = true, ["TSNR"] = true, ["Tsnr"] = true, ["ANT"] = true,
    ["VFR"]  = true
}

--[[
====================================================================================
  ANLEITUNG: SO FUNKTIONIERT DIE SORTIERUNG & SO FUEGST DU NEUE SENSOREN HINZU
====================================================================================
  - 100 bis 199 = Block 1: Akku & Antrieb (Spannung, Strom, mAh, Watt, Drehzahl)
  - 200 bis 299 = Block 2: GPS & Flugdaten (GPS, Speed, Hoehe, Vario, Dist, RTH, Kurs)
  - 300 bis 399 = Block 3: Lage, System & Temperatur (FM, Pitch/Roll/Yaw, Temp)
  - 400         = Block 4: Rest (alles, was nirgends zugeordnet werden konnte)

  Neuen Namen hinzufuegen: In "exact_rank" einfuegen nach dem Muster:
  ["SensorName"] = 255,
====================================================================================
]]

local exact_rank = {
    -- 1xx: Akku & Antrieb
    ["VFAS"] = 110, ["Vfas"] = 110, ["Voltage"] = 110, ["Spannung"] = 110, ["Bat"] = 112, ["Batt"] = 112, ["LiPo"] = 112,
    ["Cels"] = 115, ["Cells"] = 115, ["Zellen"] = 115, ["Cell"] = 115,
    ["RxBt"] = 120, ["Empf.Spg"] = 120, ["BEC"] = 122, ["A1"] = 125, ["A2"] = 126,
    ["Curr"] = 130, ["Current"] = 130, ["Strom"] = 130,
    ["Capa"] = 140, ["Consumption"] = 140, ["Verbrauch"] = 140, ["Kapazitaet"] = 140,
    ["Bat%"] = 150, ["Akku%"] = 150, ["Fuel"] = 150,
    ["Watt"] = 160, ["W"] = 160, ["Power"] = 160, ["Leistung"] = 160,
    ["RPM"]  = 170, ["Rpm"] = 170, ["Drehzahl"] = 170, ["Thr"] = 180, ["Gas"] = 180,

    -- 2xx: GPS & Flugdaten
    ["GPS"]     = 210,
    ["GSpd"]    = 220, ["Speed"] = 220, ["Spd"] = 220, ["Geschw."] = 220, ["ASpd"] = 222,
    ["Alt"]     = 230, ["Altitude"] = 230, ["Hoehe"] = 230, ["GAlt"] = 232, ["Baro"] = 235,
    ["VSpd"]    = 240, ["VSpeed"] = 240, ["Steigen"] = 240, ["Vario"] = 240,
    ["Dist"]    = 250, ["Distance"] = 250, ["Distanz"] = 250, ["Home"] = 252,
    ["RTH"]     = 255, ["Rth"] = 255,
    ["Hdg"]     = 260, ["Heading"] = 260, ["Course"] = 260, ["Kurs"] = 260,
    ["Bearing"] = 262, ["Brg"] = 262, ["Peilung"] = 262, ["HDir"] = 262, ["HomeDir"] = 262,
    ["Sats"]    = 270, ["Satelliten"] = 270, ["GPS Sats"] = 270,
    ["Date"]    = 280, ["Datum"] = 280, ["Time"] = 282, ["Zeit"] = 282,

    -- 3xx: Lage, System & Temperatur
    ["FM"]   = 310, ["FMode"] = 310, ["Flugmodus"] = 310,
    ["Ptch"] = 320, ["Pitch"] = 320, ["Nick"] = 320,
    ["Roll"] = 322,
    ["Yaw"]  = 324, ["Gier"] = 324,
    ["Tmp1"] = 330, ["Temp1"] = 330, ["T1"] = 330, ["Temp"] = 330, ["Temperatur"] = 330,
    ["Tmp2"] = 332, ["Temp2"] = 332, ["T2"] = 332, ["ESC Temp"] = 334, ["MCU Temp"] = 336,
    ["AccX"] = 340, ["AccY"] = 342, ["AccZ"] = 344
}

-- Fallback-Erkennung ueber EdgeTX Unit-ID (1 bis 25)
local unit_id_rank = {
    [1]  = 128, -- V
    [2]  = 135, -- A
    [3]  = 135, -- mA
    [4]  = 225, -- kts
    [5]  = 245, -- m/s
    [6]  = 245, -- f/s
    [7]  = 225, -- km/h
    [8]  = 225, -- mph
    [9]  = 238, -- m
    [10] = 238, -- ft
    [11] = 338, -- C
    [12] = 338, -- F
    [13] = 155, -- %
    [14] = 145, -- mAh
    [15] = 165, -- W
    [16] = 165, -- mW
    [18] = 175, -- rpm
    [19] = 345, -- g
    [20] = 265  -- deg
}

-- Farben einmalig vorberechnen (spart CPU in refresh)
local COL_BG      = lcd.RGB(10, 25, 49)
local COL_HEADER  = lcd.RGB(20, 46, 86)
local COL_ROW_ALT = lcd.RGB(15, 36, 68)
local COL_NAME    = lcd.RGB(210, 230, 255)
local COL_GOLD    = lcd.RGB(255, 195, 35)

-- EdgeTX Widget-Optionen (max. 5 Optionen in EdgeTX!)
local options = {
    { "Sort (1=Th 2=AZ 3=ID)", VALUE, 1, 1, 3 },
    { "Rate (1=0.25 2=0.5 3=1s)", VALUE, 2, 1, 4 },
    { "Spalten (0=Auto)", VALUE, 0, 0, 3 },
    { "Schrift (0=Auto)", VALUE, 0, 0, 3 },
    { "Wertfarbe", COLOR, YELLOW }
}

local rate_ticks = { 25, 50, 100, 200 } -- 10ms Ticks: 250ms, 500ms, 1000ms, 2000ms

local function getSensorRank(name, unitId)
    if exact_rank[name] then
        return exact_rank[name]
    end

    local lower = string.lower(name)
    if string.find(lower, "volt") or string.find(lower, "spg") or string.find(lower, "vfas") then return 118 end
    if string.find(lower, "cell") or string.find(lower, "zell") then return 119 end
    if string.find(lower, "curr") or string.find(lower, "strom") or string.find(lower, "amp") then return 134 end
    if string.find(lower, "capa") or string.find(lower, "verbr") or string.find(lower, "mah") then return 144 end
    if string.find(lower, "rpm") or string.find(lower, "dreh") then return 174 end

    if string.find(lower, "gps") then return 215 end
    if string.find(lower, "spd") or string.find(lower, "speed") or string.find(lower, "geschw") then return 224 end
    if string.find(lower, "alt") or string.find(lower, "hoehe") then return 234 end
    if string.find(lower, "vario") or string.find(lower, "steig") then return 244 end
    if string.find(lower, "dist") or string.find(lower, "entf") then return 254 end
    if string.find(lower, "rth") or string.find(lower, "home") then return 256 end
    if string.find(lower, "bear") or string.find(lower, "peil") or string.find(lower, "hdg") or string.find(lower, "kurs") then return 263 end
    if string.find(lower, "sat") then return 272 end

    if string.find(lower, "temp") or string.find(lower, "tmp") then return 335 end

    if unitId and unit_id_rank[unitId] then
        return unit_id_rank[unitId]
    end

    return 400
end

local function formatValue(name, val, unitId)
    if val == nil then
        return "---"
    end

    local uStr = ""
    if unitId and unit_map[unitId] then
        uStr = unit_map[unitId]
    end

    if type(val) == "table" then
        if name == "Cels" or name == "Cells" then
            local total = 0
            for _, cellVolt in ipairs(val) do
                total = total + cellVolt
            end
            return string.format("%.2fV (%dS)", total, #val)
        elseif val.lat ~= nil and val.lon ~= nil then
            return string.format("%.4f, %.4f", val.lat, val.lon)
        elseif val.year ~= nil and val.mon ~= nil and val.day ~= nil then
            if val.hour ~= nil and val.min ~= nil then
                return string.format("%02d.%02d.%02d %02d:%02d", val.day, val.mon, val.year % 100, val.hour, val.min)
            else
                return string.format("%02d.%02d.%04d", val.day, val.mon, val.year)
            end
        elseif val.hour ~= nil and val.min ~= nil then
            return string.format("%02d:%02d:%02d", val.hour, val.min, val.sec or 0)
        else
            return "{Tab.}"
        end
    elseif type(val) == "number" then
        if val % 1 ~= 0 then
            return string.format("%.2f%s", val, uStr)
        end
    end
    return tostring(val) .. uStr
end

-- Scannt die 64 Sensor-Slots einmalig und sortiert die Tabelle
local function scanSensors(widget)
    local found = {}
    local seen_names = {}

    for i = 0, 63 do
        local sensorData = model.getSensor(i)
        if sensorData and sensorData.name and sensorData.name ~= "" then
            local name = sensorData.name
            if not ignore_sensors[name] then
                local fieldInfo = getFieldInfo(name)
                if fieldInfo then
                    seen_names[name] = (seen_names[name] or 0) + 1
                    local occ = seen_names[name]
                    local exact_id = fieldInfo.id + (occ - 1)
                    found[#found + 1] = {
                        id = exact_id,
                        raw_name = name,
                        display_name = name,
                        occurence = occ,
                        slot = i,
                        unitId = sensorData.unit,
                        rank = getSensorRank(name, sensorData.unit),
                        val = "---"
                    }
                end
            end
        end
    end

    local sortMode = widget.options["Sort (1=Th 2=AZ 3=ID)"] or 1
    if sortMode == 2 then
        table.sort(found, function(a, b)
            local la, lb = string.lower(a.raw_name), string.lower(b.raw_name)
            if la ~= lb then return la < lb end
            return a.occurence < b.occurence
        end)
    elseif sortMode == 3 then
        table.sort(found, function(a, b)
            return a.slot < b.slot
        end)
    else
        table.sort(found, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            local la, lb = string.lower(a.raw_name), string.lower(b.raw_name)
            if la ~= lb then return la < lb end
            return a.occurence < b.occurence
        end)
    end

    for _, item in ipairs(found) do
        if seen_names[item.raw_name] > 1 then
            item.display_name = string.format("%s-%d", item.raw_name, item.occurence)
        end
    end

    widget.sensors = found
    widget.lastSortMode = sortMode
    widget.currentPage = 1
    widget.lastPageSwitch = getTime()
    widget.needScan = false
end

-- Aktualisiert nur die Messwerte der bereits bekannten Sensoren
local function refreshValues(widget)
    for _, item in ipairs(widget.sensors) do
        local liveValue = getValue(item.id)
        item.val = formatValue(item.raw_name, liveValue, item.unitId)
    end
end

local function create(zone, opts)
    return {
        zone = zone,
        options = opts,
        sensors = nil,
        needScan = true,
        lastSortMode = nil,
        lastSeenTick = 0,
        lastRefreshTick = 0,
        lastPageSwitch = getTime(),
        currentPage = 1
    }
end

local function update(widget, opts)
    widget.options = opts
    widget.needScan = true
end

-- Leer lassen! Verhindert jegliche CPU-Last, solange das Widget nicht sichtbar ist
local function background(widget)
end

local function refresh(widget)
    local now = getTime() -- 1 Tick = 10ms

    -- Erkennt Screen-Wechsel: Wenn refresh > 1.5s (150 Ticks) pausiert hat -> einmalig neu scannen
    if widget.lastSeenTick > 0 and (now - widget.lastSeenTick) > 150 then
        widget.needScan = true
    end
    widget.lastSeenTick = now

    local sortMode = widget.options["Sort (1=Th 2=AZ 3=ID)"] or 1
    if widget.needScan or not widget.sensors or widget.lastSortMode ~= sortMode then
        scanSensors(widget)
        refreshValues(widget)
        widget.lastRefreshTick = now
    end

    -- Werte nur im eingestellten Intervall abfragen
    local rateIdx = widget.options["Rate (1=0.25 2=0.5 3=1s)"] or 2
    local interval = rate_ticks[rateIdx] or 50
    if (now - widget.lastRefreshTick) >= interval then
        refreshValues(widget)
        widget.lastRefreshTick = now
    end

    local x = widget.zone.x
    local y = widget.zone.y
    local w = widget.zone.w
    local h = widget.zone.h

    local valColor = widget.options["Wertfarbe"]
    if not valColor or valColor == BLACK or valColor == 0 then
        valColor = COL_GOLD
    end

    -- 1. Hintergrund
    lcd.setColor(CUSTOM_COLOR, COL_BG)
    lcd.drawFilledRectangle(x, y, w, h, CUSTOM_COLOR)

    -- 2. Kopfzeile
    local header_h = 32
    lcd.setColor(CUSTOM_COLOR, COL_HEADER)
    lcd.drawFilledRectangle(x, y, w, header_h, CUSTOM_COLOR)

    lcd.setColor(CUSTOM_COLOR, COL_GOLD)
    lcd.drawFilledRectangle(x, y + header_h, w, 2, CUSTOM_COLOR)

    lcd.setColor(CUSTOM_COLOR, WHITE)
    lcd.drawText(x + 8, y + 7, "AllTelemetrie", SMLSIZE + BOLD + CUSTOM_COLOR)

    local dt = getDateTime()
    if dt then
        local dateStr = string.format("%02d.%02d.%04d | %02d:%02d", dt.day, dt.mon, dt.year, dt.hour, dt.min)
        lcd.setColor(CUSTOM_COLOR, COL_GOLD)
        lcd.drawText(x + w - 8, y + 8, dateStr, SMLSIZE + RIGHT + CUSTOM_COLOR)
    end

    local content_y = y + header_h + 6
    local pad_x = 8
    local pad_bottom = 5
    local usable_w = w - (pad_x * 2)
    local usable_h = h - header_h - 6 - pad_bottom
    local list = widget.sensors or {}
    local count = #list

    if count == 0 then
        lcd.setColor(CUSTOM_COLOR, COL_NAME)
        lcd.drawText(x + pad_x, content_y + 4, "Keine Sensoren gefunden...", SMLSIZE + CUSTOM_COLOR)
        return
    end

    -- 3. Spalten
    local manual_cols = widget.options["Spalten (0=Auto)"] or 0
    local cols = 1
    if manual_cols > 0 then
        cols = manual_cols
    else
        if usable_w >= 360 and count > 12 then
            cols = 3
        elseif usable_w >= 190 and count > 5 then
            cols = 2
        end
    end

    -- 4. Schriftgroesse & Zeilenhoehe
    local manual_font = widget.options["Schrift (0=Auto)"] or 0
    local row_h = 18
    local font_flag = SMLSIZE

    if manual_font == 1 then
        row_h = 16
        font_flag = SMLSIZE
    elseif manual_font == 2 then
        row_h = 22
        font_flag = 0
    elseif manual_font == 3 then
        row_h = 30
        font_flag = MIDSIZE
    else
        local rows_needed = math.ceil(count / cols)
        local ideal_row_h = math.floor(usable_h / rows_needed)
        row_h = math.max(16, math.min(ideal_row_h, 21))
        font_flag = SMLSIZE
    end

    local max_rows = math.max(1, math.floor(usable_h / row_h))
    local sensors_per_page = max_rows * cols

    -- 5. Auto-Page-Scrolling (alle 4 Sekunden = 400 Ticks)
    local total_pages = math.ceil(count / sensors_per_page)
    if total_pages > 1 then
        if (now - widget.lastPageSwitch) > 400 then
            widget.currentPage = widget.currentPage + 1
            if widget.currentPage > total_pages then
                widget.currentPage = 1
            end
            widget.lastPageSwitch = now
        end
    else
        widget.currentPage = 1
    end

    local start_index = ((widget.currentPage - 1) * sensors_per_page) + 1
    local end_index = math.min(start_index + sensors_per_page - 1, count)
    local col_w = math.floor(usable_w / cols)

    -- 6. Sensoren zeichnen
    local display_counter = 0
    for index = start_index, end_index do
        local sensor = list[index]

        local col_idx = math.floor(display_counter / max_rows)
        local row_idx = display_counter % max_rows

        local current_x = x + pad_x + (col_idx * col_w)
        local current_y = content_y + (row_idx * row_h)

        if row_idx % 2 == 0 then
            lcd.setColor(CUSTOM_COLOR, COL_ROW_ALT)
            lcd.drawFilledRectangle(current_x, current_y, col_w - 6, row_h - 2, CUSTOM_COLOR)
        end

        lcd.setColor(CUSTOM_COLOR, COL_NAME)
        lcd.drawText(current_x + 4, current_y + 1, sensor.display_name, font_flag + CUSTOM_COLOR)

        lcd.setColor(CUSTOM_COLOR, valColor)
        lcd.drawText(current_x + col_w - 10, current_y + 1, sensor.val, font_flag + RIGHT + CUSTOM_COLOR)

        display_counter = display_counter + 1
    end

    if total_pages > 1 then
        local page_str = string.format("Seite %d/%d", widget.currentPage, total_pages)
        lcd.setColor(CUSTOM_COLOR, COL_GOLD)
        lcd.drawText(x + w - 8, y + h - 13, page_str, SMLSIZE + RIGHT + CUSTOM_COLOR)
    end
end

local function destroy(widget)
    widget.sensors = nil
end

return {
    name = "AllTelemetry",
    options = options,
    create = create,
    update = update,
    background = background,
    refresh = refresh,
    destroy = destroy
}

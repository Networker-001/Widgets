-- TNS: AllTeleSys
--[[
####################################################################################
#                                                                                  #
#   AllTeleSys - Universal Telemetry System Tool fuer EdgeTX 2.11 / 2.12+          #
#                                                                                  #
####################################################################################
#                                                                                  #
#   BEDIENUNG IM TOOL:                                                             #
#   - Drehrad / Page-Tasten : Seite manuell blaettern                              #
#   - Enter (kurz) / Touch  : Sortiermodus wechseln (Themen -> A-Z -> Slot-ID)     #
#   - Enter (lang) / Header : Sensoren neu scannen (Rescan)                        #
#   - RTN / Exit            : Tool beenden                                         #
#                                                                                  #
#   INSTALLATION (EdgeTX):                                                         #
#   Datei als /SCRIPTS/TOOLS/AllTeleSys.lua auf der SD-Karte ablegen.              #
#                                                                                  #
####################################################################################
#                                                                                  #
#   LIZENZ (MIT License):                                                          #
#   Copyright (c) 2026 [Dein Name / Nickname]                                      #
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

local unit_map = {
    "V", "A", "mA", "kts", "m/s", "f/s",
    "km/h", "mph", "m", "ft", "C", "F",
    "%", "mAh", "W", "mW", "dB", "rpm",
    "g", "deg", "rad", "ml", "fOz", "ml/m", "Hz"
}

local ignore_sensors = {
    ["RSSI"] = true, ["Rssi"] = true, ["1RSS"] = true, ["2RSS"] = true,
    ["RQly"] = true, ["RQLY"] = true, ["TQly"] = true, ["TQLY"] = true,
    ["TRSS"] = true, ["RFMD"] = true, ["TPWR"] = true, ["Ant"] = true, ["Anta"] = true,
    ["RSNR"] = true, ["Rsnr"] = true, ["TSNR"] = true, ["Tsnr"] = true, ["ANT"] = true,
    ["VFR"]  = true
}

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

local SORT_LABELS = {
    [1] = "Sort: Themen",
    [2] = "Sort: A-Z",
    [3] = "Sort: Slot-ID"
}

-- Farben werden erst in init() initialisiert (wichtig fuer EdgeTX 2.12!)
local COL_BG
local COL_HEADER
local COL_FOOTER
local COL_ROW_ALT
local COL_NAME
local COL_GOLD
local COL_MUTED

local sensors = {}
local sortMode = 1
local currentPage = 1
local totalPages = 1
local lastRefreshTick = 0
local lastPageSwitch = 0
local needScan = true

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

local function scanSensors()
    local found = {}
    local seen_names = {}

    if model and model.getSensor then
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
    end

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

    sensors = found
    currentPage = 1
    lastPageSwitch = getTime()
    needScan = false
end

local function refreshValues()
    for _, item in ipairs(sensors) do
        local liveValue = getValue(item.id)
        item.val = formatValue(item.raw_name, liveValue, item.unitId)
    end
end

local function init()
    if lcd and lcd.RGB then
        COL_BG      = lcd.RGB(10, 25, 49)
        COL_HEADER  = lcd.RGB(20, 46, 86)
        COL_FOOTER  = lcd.RGB(14, 34, 66)
        COL_ROW_ALT = lcd.RGB(15, 36, 68)
        COL_NAME    = lcd.RGB(210, 230, 255)
        COL_GOLD    = lcd.RGB(255, 195, 35)
        COL_MUTED   = lcd.RGB(150, 175, 210)
    else
        COL_BG      = DARKBLUE
        COL_HEADER  = BLUE
        COL_FOOTER  = DARKBLUE
        COL_ROW_ALT = DARKGREY
        COL_NAME    = WHITE
        COL_GOLD    = YELLOW
        COL_MUTED   = LIGHTGREY
    end
    needScan = true
    lastPageSwitch = getTime()
end

local function run(event, touchState)
    local now = getTime()

    -- Beenden bei RTN / EXIT
    if event and event ~= 0 then
        if (EVT_VIRTUAL_EXIT and event == EVT_VIRTUAL_EXIT) or (EVT_EXIT_BREAK and event == EVT_EXIT_BREAK) then
            return 2
        elseif (EVT_VIRTUAL_NEXT and event == EVT_VIRTUAL_NEXT) or (EVT_VIRTUAL_NEXT_PAGE and event == EVT_VIRTUAL_NEXT_PAGE) then
            if totalPages > 1 then
                currentPage = currentPage + 1
                if currentPage > totalPages then currentPage = 1 end
                lastPageSwitch = now
            end
        elseif (EVT_VIRTUAL_PREV and event == EVT_VIRTUAL_PREV) or (EVT_VIRTUAL_PREV_PAGE and event == EVT_VIRTUAL_PREV_PAGE) then
            if totalPages > 1 then
                currentPage = currentPage - 1
                if currentPage < 1 then currentPage = totalPages end
                lastPageSwitch = now
            end
        elseif (EVT_VIRTUAL_ENTER and event == EVT_VIRTUAL_ENTER) or (EVT_ENTER_BREAK and event == EVT_ENTER_BREAK) then
            sortMode = (sortMode % 3) + 1
            needScan = true
        elseif (EVT_VIRTUAL_ENTER_LONG and event == EVT_VIRTUAL_ENTER_LONG) or (EVT_ENTER_LONG and event == EVT_ENTER_LONG) then
            needScan = true
        end
    end

    -- Touch-Steuerung
    if touchState and EVT_TOUCH_TAP and event == EVT_TOUCH_TAP then
        if touchState.y and touchState.y <= 34 then
            needScan = true
        else
            sortMode = (sortMode % 3) + 1
            needScan = true
        end
    end

    -- Scannen & Werte im 0.50s-Takt (50 Ticks) aktualisieren
    if needScan then
        scanSensors()
        refreshValues()
        lastRefreshTick = now
    elseif (now - lastRefreshTick) >= 50 then
        refreshValues()
        lastRefreshTick = now
    end

    if lcd.clear then
        lcd.clear()
    end

    local w = LCD_W or 480
    local h = LCD_H or 272

    -- Hintergrund
    lcd.setColor(CUSTOM_COLOR, COL_BG)
    lcd.drawFilledRectangle(0, 0, w, h, CUSTOM_COLOR)

    -- Kopfzeile
    local header_h = 30
    lcd.setColor(CUSTOM_COLOR, COL_HEADER)
    lcd.drawFilledRectangle(0, 0, w, header_h, CUSTOM_COLOR)

    lcd.setColor(CUSTOM_COLOR, COL_GOLD)
    lcd.drawFilledRectangle(0, header_h, w, 2, CUSTOM_COLOR)

    lcd.setColor(CUSTOM_COLOR, WHITE)
    lcd.drawText(8, 6, "AllTeleSys", SMLSIZE + BOLD + CUSTOM_COLOR)

    lcd.setColor(CUSTOM_COLOR, COL_MUTED)
    lcd.drawText(150, 7, SORT_LABELS[sortMode], SMLSIZE + CUSTOM_COLOR)

    local dt = getDateTime()
    if dt then
        local dateStr = string.format("%02d.%02d.%04d | %02d:%02d", dt.day, dt.mon, dt.year, dt.hour, dt.min)
        lcd.setColor(CUSTOM_COLOR, COL_GOLD)
        lcd.drawText(w - 8, 7, dateStr, SMLSIZE + RIGHT + CUSTOM_COLOR)
    end

    -- Footer-Leiste
    local footer_h = 20
    local footer_y = h - footer_h
    lcd.setColor(CUSTOM_COLOR, COL_FOOTER)
    lcd.drawFilledRectangle(0, footer_y, w, footer_h, CUSTOM_COLOR)

    lcd.setColor(CUSTOM_COLOR, COL_MUTED)
    lcd.drawText(8, footer_y + 3, "[Rad] Seite  [Enter/Touch] Sort  [Lang/Header] Rescan", SMLSIZE + CUSTOM_COLOR)

    -- Nutzflaeche
    local content_y = header_h + 6
    local pad_x = 8
    local usable_w = w - (pad_x * 2)
    local usable_h = footer_y - content_y - 4
    local count = #sensors

    if count == 0 then
        lcd.setColor(CUSTOM_COLOR, COL_NAME)
        lcd.drawText(pad_x, content_y + 8, "Keine Sensoren gefunden (Enter lang oder Header tippen)...", SMLSIZE + CUSTOM_COLOR)
        totalPages = 1
        return 0
    end

    -- Spalten
    local cols = 1
    if usable_w >= 420 and count > 16 then
        cols = 3
    elseif usable_w >= 220 and count > 6 then
        cols = 2
    end

    local row_h = 19
    local max_rows = math.max(1, math.floor(usable_h / row_h))
    local per_page = max_rows * cols

    totalPages = math.ceil(count / per_page)
    if totalPages > 1 then
        if (now - lastPageSwitch) > 600 then
            currentPage = currentPage + 1
            if currentPage > totalPages then
                currentPage = 1
            end
            lastPageSwitch = now
        end
    else
        currentPage = 1
    end

    local start_idx = ((currentPage - 1) * per_page) + 1
    local end_idx = math.min(start_idx + per_page - 1, count)
    local col_w = math.floor(usable_w / cols)

    local display_counter = 0
    for i = start_idx, end_idx do
        local s = sensors[i]
        local col_idx = math.floor(display_counter / max_rows)
        local row_idx = display_counter % max_rows

        local cx = pad_x + (col_idx * col_w)
        local cy = content_y + (row_idx * row_h)

        if row_idx % 2 == 0 then
            lcd.setColor(CUSTOM_COLOR, COL_ROW_ALT)
            lcd.drawFilledRectangle(cx, cy, col_w - 6, row_h - 2, CUSTOM_COLOR)
        end

        lcd.setColor(CUSTOM_COLOR, COL_NAME)
        lcd.drawText(cx + 4, cy + 1, s.display_name, SMLSIZE + CUSTOM_COLOR)

        lcd.setColor(CUSTOM_COLOR, COL_GOLD)
        lcd.drawText(cx + col_w - 10, cy + 1, s.val, SMLSIZE + RIGHT + CUSTOM_COLOR)

        display_counter = display_counter + 1
    end

    lcd.setColor(CUSTOM_COLOR, COL_GOLD)
    lcd.drawText(w - 8, footer_y + 3, string.format("%d Sens. | %d/%d", count, currentPage, totalPages), SMLSIZE + RIGHT + CUSTOM_COLOR)

    return 0
end

return { init = init, run = run }

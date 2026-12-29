--[[
####################################################################################
#                                                                                  #
#   AllTelemetry - Universal Telemetry System Tool fuer FrSky ETHOS                #
#                                                                                  #
####################################################################################
#                                                                                  #
#   BESCHREIBUNG:                                                                  #
#   Vollbild-Telemetrie-Monitor im System-Menue (Dark-Blue/Gold) fuer FrSky ETHOS  #
#   Sender (z. B. Tandem X20 / X20S / X18 / XE).                                   #
#   0 Prozent CPU-Last im Flug, da das Tool nur bei Bedarf geoeffnet wird.         #
#                                                                                  #
#   BEDIENUNG IM TOOL:                                                             #
#   - Drehrad / Page-Tasten : Seite manuell blaettern                              #
#   - Enter (kurz) / Touch  : Sortiermodus wechseln (Themen -> A-Z -> ETHOS)       #
#   - Enter (lang) / Header : Sensoren neu scannen (Rescan)                        #
#   - RTN / Exit            : Tool beenden                                         #
#                                                                                  #
#   INSTALLATION (ETHOS):                                                          #
#   Ordner "alltel" mit dieser "main.lua" auf der SD-Karte unter                   #
#   /scripts/alltel/main.lua ablegen. Danach erscheint "AllTelemetry" im           #
#   System-Menue der Fernsteuerung.                                                #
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

-- Sensoren, die komplett ausgeblendet werden (z. B. reine Funklink-Werte)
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

  1. WIE DIE SORTIERUNG FUNKTIONIERT (3-Stufen-System):
     Jeder gefundene Sensor bekommt eine Sortier-Zahl (Rang). Je kleiner die Zahl,
     desto weiter oben steht der Sensor:
       - 100 bis 199 = Block 1: Akku & Antrieb (Spannung, Strom, mAh, Watt, Drehzahl)
       - 200 bis 299 = Block 2: GPS & Flugdaten (GPS, Speed, Hoehe, Vario, Dist, RTH, Kurs, Sats)
       - 300 bis 399 = Block 3: Lage, System & Temperatur (Flugmodus, Pitch/Roll/Yaw, Temp)
       - 400         = Block 4: Rest (alles, was nirgends zugeordnet werden konnte)

     Innerhalb eines Blocks bestimmt die Zehner-/Einerstelle die genaue Reihenfolge
     (z. B. kommt 110 "VFAS" immer vor 130 "Curr" und 140 "Capa").
     Haben zwei Sensoren dieselbe Zahl, werden sie untereinander alphabetisch sortiert.

  2. SO FUEGST DU EINEN NEUEN SENSORNAMEN HINZU:
     Schritt 1: Suche dir in der Tabelle "exact_rank" unten den passenden Themenblock
                (1xx, 2xx oder 3xx) und die gewuenschte Position aus.
     Schritt 2: Fuege eine neue Zeile nach genau diesem Muster ein:
                ["ExakterSensorName"] = 255,
                WICHTIG:
                - Auf exakte Gross-/Kleinschreibung achten (wie in ETHOS angezeigt)!
                - Das Komma am Ende der Zeile nicht vergessen!
     Schritt 3: Falls du eine aeltere ETHOS-Version (< 26.1) nutzt, trage den Namen
                zusaetzlich auch weiter unten in die Liste "fallback_names" ein.
====================================================================================
]]

local exact_rank = {
    -- 1xx: Akku & Antrieb (ELRS + FrSky)
    ["VFAS"] = 110, ["Vfas"] = 110, ["Voltage"] = 110, ["Spannung"] = 110, ["Bat"] = 112, ["Batt"] = 112, ["LiPo"] = 112,
    ["Cels"] = 115, ["Cells"] = 115, ["Zellen"] = 115, ["Cell"] = 115,
    ["RxBt"] = 120, ["Empf.Spg"] = 120, ["BEC"] = 122, ["A1"] = 125, ["A2"] = 126,
    ["Curr"] = 130, ["Current"] = 130, ["Strom"] = 130,
    ["Capa"] = 140, ["Consumption"] = 140, ["Verbrauch"] = 140, ["Kapazitaet"] = 140,
    ["Bat%"] = 150, ["Akku%"] = 150, ["Fuel"] = 150,
    ["Watt"] = 160, ["W"] = 160, ["Power"] = 160, ["Leistung"] = 160,
    ["RPM"]  = 170, ["Rpm"] = 170, ["Drehzahl"] = 170, ["Thr"] = 180, ["Gas"] = 180,

    -- 2xx: GPS & Flugdaten (ELRS + FrSky + INAV/ArduPilot)
    ["GPS"]     = 210,
    ["GSpd"]    = 220, ["Speed"] = 220, ["Spd"] = 220, ["Geschw."] = 220, ["Geschwindigkeit"] = 220, ["ASpd"] = 222,
    ["Alt"]     = 230, ["Altitude"] = 230, ["Hoehe"] = 230, ["GAlt"] = 232, ["GPS Hoehe"] = 232, ["Baro"] = 235,
    ["VSpd"]    = 240, ["VSpeed"] = 240, ["Steigen"] = 240, ["Vario"] = 240,
    ["Dist"]    = 250, ["Distance"] = 250, ["Distanz"] = 250, ["Entfernung"] = 250, ["Home"] = 252,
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

-- Stufe C (Fallback): Sortier-Rang anhand der Sensor-Einheit, falls der Name unbekannt ist
local unit_rank = {
    ["V"] = 128, ["mV"] = 128,
    ["A"] = 135, ["mA"] = 135,
    ["mAh"] = 145, ["Ah"] = 145,
    ["W"] = 165, ["kW"] = 165,
    ["rpm"] = 175, ["RPM"] = 175,
    ["km/h"] = 225, ["kts"] = 225, ["mph"] = 225,
    ["m"] = 238, ["ft"] = 238,
    ["m/s"] = 245, ["ft/s"] = 245,
    ["deg"] = 265,
    ["C"] = 338, ["F"] = 338,
    ["g"] = 345
}

-- Nur noetig als Fallback fuer aeltere ETHOS-Versionen ohne system.getSources()
local fallback_names = {
    "VFAS", "Vfas", "Voltage", "Spannung", "RxBt", "Bat", "Batt", "LiPo",
    "Cels", "Cells", "Zellen", "Curr", "Current", "Strom", "Capa", "Consumption", "Verbrauch",
    "Bat%", "Watt", "Power", "RPM", "Rpm", "Drehzahl", "Thr", "A1", "A2",
    "GPS", "GSpd", "Speed", "Spd", "Geschw.", "Alt", "Altitude", "Hoehe", "GAlt",
    "VSpd", "VSpeed", "Steigen", "Hdg", "Heading", "Course", "Kurs",
    "Bearing", "Peilung", "RTH", "Sats", "Dist", "Distance", "Distanz", "Home", "Date", "Time",
    "Ptch", "Pitch", "Roll", "Yaw", "FM", "FMode",
    "Tmp1", "Tmp2", "Temp", "Temp1", "Temp2", "T1", "T2",
    "AccX", "AccY", "AccZ", "Baro"
}

local COL_BG      = lcd.RGB(10, 25, 49)
local COL_HEADER  = lcd.RGB(20, 46, 86)
local COL_FOOTER  = lcd.RGB(14, 34, 66)
local COL_ROW_ALT = lcd.RGB(15, 36, 68)
local COL_NAME    = lcd.RGB(210, 230, 255)
local COL_GOLD    = lcd.RGB(255, 195, 35)
local COL_LOST    = lcd.RGB(255, 65, 65)
local COL_WHITE   = lcd.RGB(255, 255, 255)
local COL_MUTED   = lcd.RGB(150, 175, 210)

local SORT_LABELS = {
    [0] = "Sort: Themen",
    [1] = "Sort: A-Z",
    [2] = "Sort: ETHOS"
}

-- Ermittelt den Sortier-Rang: Stufe A (exakter Name) -> Stufe B (Teilwort) -> Stufe C (Einheit)
local function getSensorRank(name, src)
    if exact_rank[name] then
        return exact_rank[name]
    end

    local lower = string.lower(name)
    -- 1xx: Akku & Antrieb
    if string.find(lower, "volt") or string.find(lower, "spg") or string.find(lower, "vfas") then return 118 end
    if string.find(lower, "cell") or string.find(lower, "zell") then return 119 end
    if string.find(lower, "curr") or string.find(lower, "strom") or string.find(lower, "amp") then return 134 end
    if string.find(lower, "capa") or string.find(lower, "verbr") or string.find(lower, "mah") then return 144 end
    if string.find(lower, "rpm") or string.find(lower, "dreh") then return 174 end

    -- 2xx: GPS & Flugdaten
    if string.find(lower, "gps") then return 215 end
    if string.find(lower, "spd") or string.find(lower, "speed") or string.find(lower, "geschw") then return 224 end
    if string.find(lower, "alt") or string.find(lower, "hoehe") then return 234 end
    if string.find(lower, "vario") or string.find(lower, "steig") then return 244 end
    if string.find(lower, "dist") or string.find(lower, "entf") then return 254 end
    if string.find(lower, "rth") or string.find(lower, "home") then return 256 end
    if string.find(lower, "bear") or string.find(lower, "peil") or string.find(lower, "hdg") or string.find(lower, "kurs") then return 263 end
    if string.find(lower, "sat") then return 272 end

    -- 3xx: Temperatur & System
    if string.find(lower, "temp") or string.find(lower, "tmp") then return 335 end

    -- Stufe C: Fallback ueber die Einheit des Sensors
    if src.unit then
        local u = src:unit()
        if type(u) == "string" then
            if unit_rank[u] then return unit_rank[u] end
            if string.find(u, "C") or string.find(u, "F") then return 338 end
        end
    end

    return 400
end

local function addSource(found, seen, src)
    if not src then return end
    local name = src:name()
    if not name or name == "" or ignore_sensors[name] then return end

    seen[name] = (seen[name] or 0) + 1
    found[#found + 1] = {
        src = src,
        raw_name = name,
        display_name = name,
        occurence = seen[name],
        orig_index = #found + 1,
        rank = getSensorRank(name, src),
        val = "---",
        lost = true
    }
end

local function scanSources(tool)
    local found = {}
    local seen = {}

    if system.getSources then
        local ok, sources = pcall(system.getSources, CATEGORY_TELEMETRY_SENSOR)
        if ok and type(sources) == "table" then
            for _, src in ipairs(sources) do
                addSource(found, seen, src)
            end
        end
    end

    if #found == 0 then
        local tried = {}
        for _, name in ipairs(fallback_names) do
            if not tried[name] then
                tried[name] = true
                local src = system.getSource({
                    category = CATEGORY_TELEMETRY_SENSOR,
                    name = name
                }) or system.getSource(name)
                addSource(found, seen, src)
            end
        end
    end

    local mode = tool.sortMode or 0
    if mode == 1 then
        table.sort(found, function(a, b)
            local la, lb = string.lower(a.raw_name), string.lower(b.raw_name)
            if la ~= lb then return la < lb end
            return a.occurence < b.occurence
        end)
    elseif mode == 2 then
        table.sort(found, function(a, b)
            return a.orig_index < b.orig_index
        end)
    else
        table.sort(found, function(a, b)
            if a.rank ~= b.rank then
                return a.rank < b.rank
            end
            local la, lb = string.lower(a.raw_name), string.lower(b.raw_name)
            if la ~= lb then
                return la < lb
            end
            return a.occurence < b.occurence
        end)
    end

    for _, item in ipairs(found) do
        if seen[item.raw_name] > 1 then
            item.display_name = string.format("%s-%d", item.raw_name, item.occurence)
        end
    end

    tool.sources = found
    tool.currentPage = 1
    tool.lastPageSwitch = os.clock()
    tool.needScan = false
    tool.needRedraw = true
end

local function formatSourceValue(src)
    if src.stringValue then
        local s = src:stringValue()
        if s ~= nil and s ~= "" then
            return s
        end
    end

    local val = src:value()
    if val == nil then
        return "---"
    end

    local unit = ""
    if src.unit then
        local u = src:unit()
        if type(u) == "string" then
            unit = u
        end
    end

    if type(val) == "number" then
        if val % 1 ~= 0 then
            return string.format("%.2f%s", val, unit)
        end
        return string.format("%d%s", val, unit)
    end

    return tostring(val) .. unit
end

local function refreshValues(tool)
    local changed = false

    for _, item in ipairs(tool.sources) do
        local src = item.src
        local lost = false

        if src.state and src:state() == false then
            lost = true
        end

        local val = src:value()
        if val == nil then
            lost = true
        end

        local newStr = lost and "---" or formatSourceValue(src)

        if item.val ~= newStr or item.lost ~= lost then
            item.val = newStr
            item.lost = lost
            changed = true
        end
    end

    return changed
end

local function create()
    return {
        sortMode = 0,           -- 0 = Themen, 1 = A-Z, 2 = ETHOS
        sources = nil,
        needScan = true,
        needRedraw = true,
        lastRefresh = 0,
        lastPageSwitch = os.clock(),
        currentPage = 1,
        totalPages = 1,
        dateStr = "",
        statusMsg = ""
    }
end

local function wakeup(tool)
    local now = os.clock()

    if tool.needScan or not tool.sources then
        scanSources(tool)
        refreshValues(tool)
        tool.lastRefresh = now
        tool.needRedraw = true
    end

    -- Alle 0.50 Sekunden Werte aktualisieren (am Boden ideal und sehr sparsam)
    if (now - tool.lastRefresh) >= 0.50 then
        tool.lastRefresh = now
        if refreshValues(tool) then
            tool.needRedraw = true
        end

        local dt = os.date("*t")
        if dt then
            local newDate = string.format("%02d.%02d.%04d | %02d:%02d", dt.day, dt.month, dt.year, dt.hour, dt.min)
            if newDate ~= tool.dateStr then
                tool.dateStr = newDate
                tool.needRedraw = true
            end
        end
    end

    -- Auto-Paging alle 6 Sekunden (wird bei manuellem Blaettern zurueckgesetzt)
    if tool.totalPages > 1 and (now - tool.lastPageSwitch) > 6.0 then
        tool.currentPage = tool.currentPage + 1
        if tool.currentPage > tool.totalPages then
            tool.currentPage = 1
        end
        tool.lastPageSwitch = now
        tool.needRedraw = true
    end

    if tool.needRedraw then
        tool.needRedraw = false
        lcd.invalidate()
    end
end

local function paint(tool)
    local w, h = lcd.getWindowSize()

    -- 1. Hintergrund
    lcd.color(COL_BG)
    lcd.drawFilledRectangle(0, 0, w, h)

    -- 2. Header + Gold-Linie
    local header_h = 36
    lcd.color(COL_HEADER)
    lcd.drawFilledRectangle(0, 0, w, header_h)

    lcd.color(COL_GOLD)
    lcd.drawFilledRectangle(0, header_h, w, 2)

    lcd.font(FONT_STD_BOLD or FONT_STD)
    lcd.color(COL_WHITE)
    lcd.drawText(10, 9, "AllTelemetrie")

    -- Aktiver Sortiermodus im Header
    lcd.font(FONT_S)
    lcd.color(COL_MUTED)
    lcd.drawText(200, 11, SORT_LABELS[tool.sortMode or 0])

    if tool.dateStr ~= "" then
        lcd.font(FONT_S)
        lcd.color(COL_GOLD)
        lcd.drawText(w - 10, 11, tool.dateStr, RIGHT)
    end

    -- 3. Footer-Leiste mit Bedienhinweisen & Seitenanzeige
    local footer_h = 24
    local footer_y = h - footer_h
    lcd.color(COL_FOOTER)
    lcd.drawFilledRectangle(0, footer_y, w, footer_h)

    lcd.font(FONT_S)
    lcd.color(COL_MUTED)
    lcd.drawText(10, footer_y + 4, "[Rad] Seite   [Enter/Touch] Sort   [Lang/Header] Rescan")

    -- 4. Nutzflaeche
    local content_y = header_h + 8
    local pad_x = 10
    local usable_w = w - (pad_x * 2)
    local usable_h = footer_y - content_y - 6
    local list = tool.sources or {}
    local count = #list

    if count == 0 then
        lcd.font(FONT_STD)
        lcd.color(COL_NAME)
        lcd.drawText(pad_x, content_y + 10, "Keine Sensoren gefunden (Enter lang oder Header tippen fuer Rescan)...")
        tool.totalPages = 1
        return
    end

    -- 5. Spalten im Vollbild (800x480 auf X20S -> automatisch 2 oder 3 Spalten)
    local cols = 1
    if usable_w >= 540 and count > 14 then
        cols = 3
    elseif usable_w >= 280 and count > 6 then
        cols = 2
    end

    local row_h = 24
    local font = FONT_STD
    if count > 36 then
        row_h = 20
        font = FONT_S
    end

    local max_rows = math.max(1, math.floor(usable_h / row_h))
    local per_page = max_rows * cols
    local total_pages = math.max(1, math.ceil(count / per_page))
    tool.totalPages = total_pages

    if tool.currentPage > total_pages then
        tool.currentPage = 1
    end

    local start_idx = ((tool.currentPage - 1) * per_page) + 1
    local end_idx = math.min(start_idx + per_page - 1, count)
    local col_w = math.floor(usable_w / cols)

    lcd.font(font)
    local display_counter = 0
    for i = start_idx, end_idx do
        local s = list[i]
        local col_idx = math.floor(display_counter / max_rows)
        local row_idx = display_counter % max_rows

        local cx = pad_x + (col_idx * col_w)
        local cy = content_y + (row_idx * row_h)

        if row_idx % 2 == 0 then
            lcd.color(COL_ROW_ALT)
            lcd.drawFilledRectangle(cx, cy, col_w - 8, row_h - 2)
        end

        lcd.color(COL_NAME)
        lcd.drawText(cx + 6, cy + 2, s.display_name)

        lcd.color(s.lost and COL_LOST or COL_GOLD)
        lcd.drawText(cx + col_w - 14, cy + 2, s.val, RIGHT)

        display_counter = display_counter + 1
    end

    -- Seitenanzeige unten rechts im Footer
    lcd.font(FONT_S)
    lcd.color(COL_GOLD)
    lcd.drawText(w - 10, footer_y + 4, string.format("Sensoren: %d | Seite %d/%d", count, tool.currentPage, total_pages), RIGHT)
end

-- Tasten- und Touch-Steuerung im System-Tool
local function event(tool, category, value, x, y)
    -- 1. Drehrad (Encoder) oder Page-Tasten -> Seite blaettern
    if category == EVT_KEY then
        if value == KEY_ROTARY_RIGHT or value == KEY_PAGE_NEXT or value == KEY_DOWN then
            if tool.totalPages > 1 then
                tool.currentPage = tool.currentPage + 1
                if tool.currentPage > tool.totalPages then tool.currentPage = 1 end
                tool.lastPageSwitch = os.clock()
                tool.needRedraw = true
            end
            return true
        elseif value == KEY_ROTARY_LEFT or value == KEY_PAGE_PREV or value == KEY_UP then
            if tool.totalPages > 1 then
                tool.currentPage = tool.currentPage - 1
                if tool.currentPage < 1 then tool.currentPage = tool.totalPages end
                tool.lastPageSwitch = os.clock()
                tool.needRedraw = true
            end
            return true
        elseif value == KEY_ENTER_BREAK then
            -- Kurzer Druck auf Enter -> Sortiermodus umschalten
            tool.sortMode = ((tool.sortMode or 0) + 1) % 3
            tool.needScan = true
            tool.needRedraw = true
            return true
        elseif value == KEY_ENTER_LONG then
            -- Langer Druck auf Enter -> Rescan
            tool.needScan = true
            tool.needRedraw = true
            return true
        elseif value == KEY_RTN_BREAK or value == KEY_EXIT_BREAK then
            -- Tool sauber schliessen
            system.exit()
            return true
        end
    end

    -- 2. Touch-Bedienung auf dem Display
    if category == EVT_TOUCH and value == TOUCH_END then
        if y and y <= 40 then
            -- Tippen auf oberen Header -> Rescan
            tool.needScan = true
            tool.needRedraw = true
        else
            -- Tippen auf Inhaltsbereich -> Sortiermodus wechseln
            tool.sortMode = ((tool.sortMode or 0) + 1) % 3
            tool.needScan = true
            tool.needRedraw = true
        end
        return true
    end

    return false
end

local function close(tool)
    tool.sources = nil
end

-- Laedt ein eingebautes ETHOS System-Icon (keine eigene PNG-Datei noetig)
local function loadToolIcon()
    local candidates = {
        "FLASH:/bitmaps/system/telemetry.png",
        "FLASH:/bitmaps/system/sensors.png",
        "FLASH:/bitmaps/system/monitor.png",
        "FLASH:/bitmaps/system/info.png"
    }
    for _, path in ipairs(candidates) do
        local bmp = lcd.loadBitmap(path)
        if bmp then
            return bmp
        end
    end
    return nil
end

local function init()
    system.registerSystemTool({
        name = "AllTelemetry",
        icon = loadToolIcon(),
        create = create,
        wakeup = wakeup,
        paint = paint,
        event = event,
        close = close
    })
end

return { init = init }

--[[
####################################################################################
#                                                                                  #
#   AllTelemetry - Universal Telemetry Dashboard fuer FrSky ETHOS                  #
#                                                                                  #
####################################################################################
#                                                                                  #
#   BESCHREIBUNG:                                                                  #
#   Uebersichtliches, ressourcenschonendes Telemetrie-Widget im Dark-Blue/Gold-    #
#   Design fuer FrSky ETHOS Sender (z. B. Tandem X20 / X20S / X18 / XE).           #
#   Unterstuetzt FrSky-, ELRS-, INAV- und Betaflight-Sensoren.                     #
#                                                                                  #
#   FEATURES:                                                                      #
#   - Intelligente Themen-Sortierung (1. Akku/Antrieb, 2. GPS/RTH, 3. Lage/Temp)   #
#   - Umschaltbare Sortiermodi (Themen, Alphabetisch A-Z, ETHOS-Original)          #
#   - Performance-optimiert (Smart-Redraw, Auto-Scan bei Screen-Wechsel)           #
#   - Einstellbare Abfragerate (0.25s bis 2.00s) & manueller Rescan-Button         #
#   - Automatisches Multi-Spalten-Layout & Auto-Paging bei vielen Sensoren         #
#                                                                                  #
#   INSTALLATION (ETHOS):                                                          #
#   Ordner "alltel" mit dieser "main.lua" auf der SD-Karte unter                   #
#   /scripts/alltel/main.lua ablegen und das Widget auf einem Screen hinzufuegen.  #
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

     Die Erkennung laeuft in 3 Stufen ab:
       Stufe A: Exakter Name in der Tabelle "exact_rank" unten (hoechste Prioritaet).
       Stufe B: Teilwort-Suche in "getSensorRank()" (z. B. "volt", "temp", "gps", "rth").
       Stufe C: Fallback ueber die Einheit in "unit_rank" (z. B. "V", "A", "km/h").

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
     Schritt 4: Datei speichern und im Widget-Menue auf "Jetzt neu scannen" tippen.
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
local COL_ROW_ALT = lcd.RGB(15, 36, 68)
local COL_NAME    = lcd.RGB(210, 230, 255)
local COL_GOLD    = lcd.RGB(255, 195, 35)
local COL_LOST    = lcd.RGB(255, 65, 65)
local COL_WHITE   = lcd.RGB(255, 255, 255)

local rate_choices = {
    { "0.25 s (4 Hz)", 250 },
    { "0.50 s (2 Hz)", 500 },
    { "1.00 s (1 Hz)", 1000 },
    { "2.00 s (0.5 Hz)", 2000 }
}

local sort_choices = {
    { "Themen (Logisch)", 0 },
    { "Alphabetisch (A-Z)", 1 },
    { "ETHOS (Original)", 2 }
}

local function create()
    return {
        cols = 0,               -- 0 = Auto, 1..3
        fontMode = 0,           -- 0 = Auto, 1 = Klein, 2 = Normal, 3 = Gross
        sortMode = 0,           -- 0 = Themen, 1 = A-Z, 2 = ETHOS-Reihenfolge
        showUnit = true,
        valColor = COL_GOLD,
        refreshMs = 500,        -- Standard: 0.50 Sekunden
        sources = nil,
        needScan = true,
        needRedraw = true,
        lastWakeup = 0,
        lastRefresh = 0,
        lastPageSwitch = os.clock(),
        currentPage = 1,
        totalPages = 1,
        dateStr = ""
    }
end

-- Ermittelt den Sortier-Rang: Stufe A (exakter Name) -> Stufe B (Teilwort) -> Stufe C (Einheit)
local function getSensorRank(name, src)
    -- Stufe A: Exakter Treffer in exact_rank
    if exact_rank[name] then
        return exact_rank[name]
    end

    -- Stufe B: Teilwort-Suche (alles in Kleinschreibung vergleichen)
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

    -- Nicht erkannt -> landet ganz unten in Block 4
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

local function scanSources(widget)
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

    local mode = widget.sortMode or 0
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

    widget.sources = found
    widget.currentPage = 1
    widget.lastPageSwitch = os.clock()
    widget.needScan = false
    widget.needRedraw = true
end

local function formatSourceValue(src, showUnit)
    if showUnit and src.stringValue then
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
    if showUnit and src.unit then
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

local function refreshValues(widget)
    local changed = false
    local showUnit = widget.showUnit

    for _, item in ipairs(widget.sources) do
        local src = item.src
        local lost = false

        if src.state and src:state() == false then
            lost = true
        end

        local val = src:value()
        if val == nil then
            lost = true
        end

        local newStr = lost and "---" or formatSourceValue(src, showUnit)

        if item.val ~= newStr or item.lost ~= lost then
            item.val = newStr
            item.lost = lost
            changed = true
        end
    end

    return changed
end

local function wakeup(widget)
    local now = os.clock()

    if widget.lastWakeup > 0 and (now - widget.lastWakeup) > 1.5 then
        widget.needScan = true
    end
    widget.lastWakeup = now

    if widget.needScan or not widget.sources then
        scanSources(widget)
        refreshValues(widget)
        widget.lastRefresh = now
        widget.needRedraw = true
    end

    local interval = (widget.refreshMs or 500) / 1000.0
    if (now - widget.lastRefresh) >= interval then
        widget.lastRefresh = now
        if refreshValues(widget) then
            widget.needRedraw = true
        end

        local dt = os.date("*t")
        if dt then
            local newDate = string.format("%02d.%02d.%04d | %02d:%02d", dt.day, dt.month, dt.year, dt.hour, dt.min)
            if newDate ~= widget.dateStr then
                widget.dateStr = newDate
                widget.needRedraw = true
            end
        end
    end

    if widget.totalPages > 1 and (now - widget.lastPageSwitch) > 4.0 then
        widget.currentPage = widget.currentPage + 1
        if widget.currentPage > widget.totalPages then
            widget.currentPage = 1
        end
        widget.lastPageSwitch = now
        widget.needRedraw = true
    end

    if widget.needRedraw then
        widget.needRedraw = false
        lcd.invalidate()
    end
end

local function paint(widget)
    local w, h = lcd.getWindowSize()

    lcd.color(COL_BG)
    lcd.drawFilledRectangle(0, 0, w, h)

    local header_h = 32
    lcd.color(COL_HEADER)
    lcd.drawFilledRectangle(0, 0, w, header_h)

    lcd.color(COL_GOLD)
    lcd.drawFilledRectangle(0, header_h, w, 2)

    lcd.font(FONT_STD_BOLD or FONT_STD)
    lcd.color(COL_WHITE)
    lcd.drawText(8, 7, "AllTelemetrie")

    if widget.dateStr ~= "" then
        lcd.font(FONT_S)
        lcd.color(COL_GOLD)
        lcd.drawText(w - 8, 8, widget.dateStr, RIGHT)
    end

    local content_y = header_h + 6
    local pad_x = 8
    local pad_bottom = 5
    local usable_w = w - (pad_x * 2)
    local usable_h = h - header_h - 6 - pad_bottom
    local list = widget.sources or {}
    local count = #list

    if count == 0 then
        lcd.font(FONT_S)
        lcd.color(COL_NAME)
        lcd.drawText(pad_x, content_y + 4, "Keine Sensoren gefunden (Rescan im Menue)...")
        widget.totalPages = 1
        return
    end

    local cols = 1
    if widget.cols > 0 then
        cols = widget.cols
    else
        if usable_w >= 360 and count > 12 then
            cols = 3
        elseif usable_w >= 190 and count > 5 then
            cols = 2
        end
    end

    local row_h = 18
    local font = FONT_S
    if widget.fontMode == 1 then
        row_h = 16
        font = FONT_S
    elseif widget.fontMode == 2 then
        row_h = 22
        font = FONT_STD
    elseif widget.fontMode == 3 then
        row_h = 30
        font = FONT_L
    else
        local rows_needed = math.ceil(count / cols)
        local ideal_row_h = math.floor(usable_h / rows_needed)
        row_h = math.max(16, math.min(ideal_row_h, 21))
        font = FONT_S
    end

    local max_rows = math.max(1, math.floor(usable_h / row_h))
    local per_page = max_rows * cols
    local total_pages = math.max(1, math.ceil(count / per_page))
    widget.totalPages = total_pages

    if widget.currentPage > total_pages then
        widget.currentPage = 1
    end

    local start_idx = ((widget.currentPage - 1) * per_page) + 1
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
            lcd.drawFilledRectangle(cx, cy, col_w - 6, row_h - 2)
        end

        lcd.color(COL_NAME)
        lcd.drawText(cx + 4, cy + 1, s.display_name)

        lcd.color(s.lost and COL_LOST or widget.valColor)
        lcd.drawText(cx + col_w - 10, cy + 1, s.val, RIGHT)

        display_counter = display_counter + 1
    end

    if total_pages > 1 then
        lcd.font(FONT_S)
        lcd.color(COL_GOLD)
        lcd.drawText(w - 8, h - 15, string.format("Seite %d/%d", widget.currentPage, total_pages), RIGHT)
    end
end

local function configure(widget)
    local line = form.addLine("Sensoren")
    form.addTextButton(line, nil, "Jetzt neu scannen", function()
        widget.needScan = true
        widget.needRedraw = true
    end)

    line = form.addLine("Sortierung")
    form.addChoiceField(line, nil, sort_choices,
        function() return widget.sortMode end,
        function(v)
            widget.sortMode = v
            widget.needScan = true
            widget.needRedraw = true
        end
    )

    line = form.addLine("Abfragerate")
    form.addChoiceField(line, nil, rate_choices,
        function() return widget.refreshMs end,
        function(v)
            widget.refreshMs = v
            widget.needRedraw = true
        end
    )

    line = form.addLine("Spalten (0=Auto)")
    form.addNumberField(line, nil, 0, 3,
        function() return widget.cols end,
        function(v)
            widget.cols = v
            widget.needRedraw = true
        end
    )

    line = form.addLine("Schrift (0=Auto)")
    form.addChoiceField(line, nil,
        { {"Auto", 0}, {"Klein", 1}, {"Normal", 2}, {"Gross", 3} },
        function() return widget.fontMode end,
        function(v)
            widget.fontMode = v
            widget.needRedraw = true
        end
    )

    line = form.addLine("Einheiten")
    form.addBooleanField(line, nil,
        function() return widget.showUnit end,
        function(v)
            widget.showUnit = v
            widget.lastRefresh = 0
            widget.needRedraw = true
        end
    )

    line = form.addLine("Wertfarbe")
    form.addColorField(line, nil,
        function() return widget.valColor end,
        function(v)
            widget.valColor = v == 0 and COL_GOLD or v
            widget.needRedraw = true
        end
    )
end

local function read(widget)
    widget.cols = storage.read("cols") or 0
    widget.fontMode = storage.read("fontMode") or 0
    widget.sortMode = storage.read("sortMode") or 0
    widget.refreshMs = storage.read("refreshMs") or 500
    local u = storage.read("showUnit")
    if u ~= nil then widget.showUnit = u end
    local c = storage.read("valColor")
    if c and c ~= 0 then widget.valColor = c end
    widget.needScan = true
end

local function write(widget)
    storage.write("cols", widget.cols)
    storage.write("fontMode", widget.fontMode)
    storage.write("sortMode", widget.sortMode)
    storage.write("refreshMs", widget.refreshMs)
    storage.write("showUnit", widget.showUnit)
    storage.write("valColor", widget.valColor)
end

local function init()
    system.registerWidget({
        key = "alltel",
        name = "AllTelemetry",
        create = create,
        paint = paint,
        wakeup = wakeup,
        configure = configure,
        read = read,
        write = write,
        persistent = false
    })
end

return { init = init }
-- AllTelemetrie-Widget für FrSky ETHOS
-- Portiert vom EdgeTX-Widget (Dark-Blue/Gold, Themen-Sortierung, Auto-Paging)

local ignore_sensors = {
    ["RSSI"] = true, ["Rssi"] = true, ["1RSS"] = true, ["2RSS"] = true,
    ["RQly"] = true, ["RQLY"] = true, ["TQly"] = true, ["TQLY"] = true,
    ["TRSS"] = true, ["RFMD"] = true, ["TPWR"] = true, ["Ant"] = true, ["Anta"] = true,
    ["RSNR"] = true, ["Rsnr"] = true, ["TSNR"] = true, ["Tsnr"] = true, ["ANT"] = true
}

-- 1 = Akku/Antrieb, 2 = GPS/Flug, 3 = Lage/System/Temp, 4 = Rest
local sensor_category = {
    ["VFAS"] = 1, ["Vfas"] = 1, ["RxBt"] = 1, ["Bat"] = 1, ["Batt"] = 1,
    ["Cels"] = 1, ["Cells"] = 1, ["Curr"] = 1, ["Capa"] = 1, ["Bat%"] = 1,
    ["Watt"] = 1, ["W"] = 1, ["RPM"] = 1, ["Rpm"] = 1, ["Thr"] = 1, ["A1"] = 1, ["A2"] = 1,

    ["GPS"] = 2, ["GSpd"] = 2, ["Spd"] = 2, ["Alt"] = 2, ["GAlt"] = 2,
    ["VSpd"] = 2, ["Hdg"] = 2, ["Course"] = 2, ["Sats"] = 2, ["Dist"] = 2,
    ["Home"] = 2, ["Date"] = 2, ["Time"] = 2,

    ["Ptch"] = 3, ["Roll"] = 3, ["Yaw"] = 3, ["FM"] = 3, ["FMode"] = 3,
    ["Tmp1"] = 3, ["Tmp2"] = 3, ["Temp"] = 3, ["T1"] = 3, ["T2"] = 3,
    ["AccX"] = 3, ["AccY"] = 3, ["AccZ"] = 3, ["Baro"] = 3
}

local COL_BG      = lcd.RGB(10, 25, 49)
local COL_HEADER  = lcd.RGB(20, 46, 86)
local COL_ROW_ALT = lcd.RGB(15, 36, 68)
local COL_NAME    = lcd.RGB(210, 230, 255)
local COL_GOLD    = lcd.RGB(255, 195, 35)
local COL_LOST    = lcd.RGB(255, 65, 65)
local COL_WHITE   = lcd.RGB(255, 255, 255)

local function create()
    return {
        cols = 0,            -- 0 = Auto, 1..3
        fontMode = 0,        -- 0 = Auto, 1 = Klein, 2 = Normal, 3 = Groß
        showUnit = true,
        valColor = COL_GOLD,
        sensors = {},
        sources = nil,
        lastScan = 0,
        lastRefresh = 0,
        lastPageSwitch = os.clock(),
        currentPage = 1
    }
end
local fallback_names = {
    -- Akku & Antrieb
    "VFAS", "Vfas", "Voltage", "RxBt", "Bat", "Batt", "LiPo",
    "Cels", "Cells", "Curr", "Current", "Capa", "Consumption",
    "Bat%", "Watt", "Power", "RPM", "Rpm", "Thr", "A1", "A2",
    -- GPS & Flug
    "GPS", "GSpd", "Speed", "Spd", "Alt", "Altitude", "GAlt",
    "VSpd", "VSpeed", "Hdg", "Heading", "Course", "Sats", "Dist",
    "Distance", "Home", "Date", "Time",
    -- Lage, System & Temperatur
    "Ptch", "Pitch", "Roll", "Yaw", "FM", "FMode",
    "Tmp1", "Tmp2", "Temp", "Temp1", "Temp2", "T1", "T2",
    "AccX", "AccY", "AccZ", "Baro"
}

local function addSource(found, seen, src)
    if not src then return end
    local name = src:name()
    if not name or name == "" or ignore_sensors[name] then return end

    seen[name] = (seen[name] or 0) + 1
    found[#found + 1] = {
        src = src,
        raw_name = name,
        occurence = seen[name],
        category = sensor_category[name] or 4
    }
end

local function scanSources(widget)
    local found = {}
    local seen = {}

    -- 1. Ab ETHOS 26.1: alle Telemetrie-Sensoren direkt holen
    if system.getSources then
        local ok, sources = pcall(system.getSources, CATEGORY_TELEMETRY_SENSOR)
        if ok and type(sources) == "table" then
            for _, src in ipairs(sources) do
                addSource(found, seen, src)
            end
        end
    end

    -- 2. Fallback für ETHOS 1.5 / 1.6: bekannte Namen einzeln abfragen
    if #found == 0 then
        local tried = {}
        for _, name in ipairs(fallback_names) do
            if not tried[name] then
                tried[name] = true
                local src = system.getSource({
                    category = CATEGORY_TELEMETRY_SENSOR,
                    name = name
                })
                if not src then
                    src = system.getSource(name)
                end
                addSource(found, seen, src)
            end
        end
    end

    table.sort(found, function(a, b)
        if a.category ~= b.category then
            return a.category < b.category
        end
        if a.raw_name ~= b.raw_name then
            return a.raw_name < b.raw_name
        end
        return a.occurence < b.occurence
    end)

    local totals = {}
    for _, item in ipairs(found) do
        totals[item.raw_name] = (totals[item.raw_name] or 0) + 1
    end
    for _, item in ipairs(found) do
        if totals[item.raw_name] > 1 then
            item.display_name = string.format("%s-%d", item.raw_name, item.occurence)
        else
            item.display_name = item.raw_name
        end
    end

    widget.sources = found
end

local function formatSourceValue(src, showUnit)
    -- ETHOS liefert je nach Sensor stringValue() bereits formatiert (z. B. GPS, Zeit, Zellen)
    if src.stringValue then
        local ok, s = pcall(function()
            if showUnit then
                return src:stringValue()
            end
            local v = src:value()
            if type(v) == "number" then
                if v % 1 ~= 0 then
                    return string.format("%.2f", v)
                end
                return tostring(v)
            end
            return src:stringValue()
        end)
        if ok and s ~= nil and s ~= "" then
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
    if not widget.sources then
        scanSources(widget)
    end

    local list = {}
    for _, item in ipairs(widget.sources) do
        local src = item.src
        local lost = false

        if src.state then
            if src:state() == false then
                lost = true
            end
        end

        local val = src:value()
        if val == nil then
            lost = true
        end

        list[#list + 1] = {
            display_name = item.display_name,
            val = lost and "---" or formatSourceValue(src, widget.showUnit),
            lost = lost
        }
    end

    widget.sensors = list
end

local function wakeup(widget)
    local now = os.clock()

    -- Sensorliste nur alle 2 s neu scannen (schont CPU)
    if not widget.sources or (now - widget.lastScan) > 2.0 then
        scanSources(widget)
        widget.lastScan = now
    end

    -- Werte ca. 4x pro Sekunde aktualisieren
    if (now - widget.lastRefresh) >= 0.25 then
        refreshValues(widget)
        widget.lastRefresh = now
        lcd.invalidate()
    end
end

local function paint(widget)
    local w, h = lcd.getWindowSize()

    -- 1. Hintergrund
    lcd.color(COL_BG)
    lcd.drawFilledRectangle(0, 0, w, h)

    -- 2. Header + Gold-Linie
    local header_h = 32
    lcd.color(COL_HEADER)
    lcd.drawFilledRectangle(0, 0, w, header_h)

    lcd.color(COL_GOLD)
    lcd.drawFilledRectangle(0, header_h, w, 2)

    lcd.font(FONT_STD_BOLD or FONT_STD)
    lcd.color(COL_WHITE)
    lcd.drawText(8, 7, "AllTelemetrie")

    local dt = os.date("*t")
    if dt then
        local dateStr = string.format("%02d.%02d.%04d | %02d:%02d", dt.day, dt.month, dt.year, dt.hour, dt.min)
        lcd.font(FONT_S)
        lcd.color(COL_GOLD)
        lcd.drawText(w - 8, 8, dateStr, RIGHT)
    end

    -- 3. Nutzfläche
    local content_y = header_h + 6
    local pad_x = 8
    local pad_bottom = 5
    local usable_w = w - (pad_x * 2)
    local usable_h = h - header_h - 6 - pad_bottom
    local list = widget.sensors
    local count = #list

    if count == 0 then
        lcd.font(FONT_S)
        lcd.color(COL_NAME)
        lcd.drawText(pad_x, content_y + 4, "Keine Sensoren im Modell...")
        return
    end

    -- 4. Spalten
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

    -- 5. Schrift & Zeilenhöhe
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

    -- 6. Auto-Paging (alle 4 Sekunden, wie 400 Ticks in EdgeTX)
    local total_pages = math.ceil(count / per_page)
    local now = os.clock()
    if total_pages > 1 then
        if (now - widget.lastPageSwitch) > 4.0 then
            widget.currentPage = widget.currentPage + 1
            if widget.currentPage > total_pages then
                widget.currentPage = 1
            end
            widget.lastPageSwitch = now
        end
    else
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
    local line = form.addLine("Spalten (0=Auto)")
    form.addNumberField(line, nil, 0, 3,
        function() return widget.cols end,
        function(v) widget.cols = v end
    )

    line = form.addLine("Schrift (0=Auto)")
    form.addChoiceField(line, nil,
        { {"Auto", 0}, {"Klein", 1}, {"Normal", 2}, {"Groß", 3} },
        function() return widget.fontMode end,
        function(v) widget.fontMode = v end
    )

    line = form.addLine("Einheiten")
    form.addBooleanField(line, nil,
        function() return widget.showUnit end,
        function(v) widget.showUnit = v end
    )

    line = form.addLine("Wertfarbe")
    form.addColorField(line, nil,
        function() return widget.valColor end,
        function(v) widget.valColor = v == 0 and COL_GOLD or v end
    )
end

local function read(widget)
    widget.cols = storage.read("cols") or 0
    widget.fontMode = storage.read("fontMode") or 0
    local u = storage.read("showUnit")
    if u ~= nil then widget.showUnit = u end
    local c = storage.read("valColor")
    if c and c ~= 0 then widget.valColor = c end
end

local function write(widget)
    storage.write("cols", widget.cols)
    storage.write("fontMode", widget.fontMode)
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

-- Modernes Telemetrie-Widget für EdgeTX (TX16S) mit Dark-Blue & Gold-Orange Theme
local s_list = {}
local last_page_switch = 0
local current_page = 1

-- EdgeTX Einheiten-Tabelle (Lua nummeriert automatisch von 1 bis 25)
local unit_map = {
    "V", "A", "mA", "kts", "m/s", "f/s",
    "km/h", "mph", "m", "ft", "°C", "°F",
    "%", "mAh", "W", "mW", "dB", "rpm",
    "g", "°", "rad", "ml", "fOz", "ml/m", "Hz"
}

-- Blacklist für Empfänger- und Verbindungsdaten
local ignore_sensors = {
    ["RSSI"] = true, ["Rssi"] = true, ["1RSS"] = true, ["2RSS"] = true,
    ["RQly"] = true, ["RQLY"] = true, ["TQly"] = true, ["TQLY"] = true,
    ["TRSS"] = true, ["RFMD"] = true, ["TPWR"] = true, ["Ant"] = true, ["Anta"] = true,
    ["RSNR"] = true, ["Rsnr"] = true, ["TSNR"] = true, ["Tsnr"] = true, ["ANT"] = true
}

-- Widget-Optionen in EdgeTX (0 = Auto)
local options = {
    { "Spalten (0=Auto)", VALUE, 0, 0, 3 },
    { "Schrift (0=Auto)", VALUE, 0, 0, 3 }, -- 1=Klein, 2=Normal, 3=Groß
    { "Einheiten", BOOL, 1 },               -- 1=An, 0=Aus
    { "Wertfarbe", COLOR, YELLOW }          -- Standardmäßig Gelb/Gold
}

local function formatValue(name, val, unitId, showUnit)
    local uStr = ""
    if showUnit == 1 and unitId and unit_map[unitId] then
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
                -- Zeigt Datum UND Uhrzeit an (z. B. 27.11.26 18:34)
                return string.format("%02d.%02d.%02d %02d:%02d", val.day, val.mon, val.year % 100, val.hour, val.min)
            else
                return string.format("%02d.%02d.%04d", val.day, val.mon, val.year)
            end
        elseif val.hour ~= nil and val.min ~= nil then
            -- Falls es ein reiner Zeit-Sensor ist (z. B. 18:32:05)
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

local function create(zone, options)
    return { zone = zone, options = options }
end

local function update(widget, options)
    widget.options = options
    s_list = {}
    local seen_names = {}
    local showUnit = widget.options["Einheiten"] or 1
    
    for i = 0, 63 do
        local sensorData = model.getSensor(i)
        
        if sensorData and sensorData.name and sensorData.name ~= "" then
            if not ignore_sensors[sensorData.name] then
                local fieldInfo = getFieldInfo(sensorData.name)
                
                if fieldInfo then
                    seen_names[sensorData.name] = (seen_names[sensorData.name] or 0) + 1
                    local exact_id = fieldInfo.id + (seen_names[sensorData.name] - 1)
                    local liveValue = getValue(exact_id)
                    
                    if liveValue ~= nil then
                        table.insert(s_list, {
                            raw_name = sensorData.name,
                            occurence = seen_names[sensorData.name],
                            val = formatValue(sensorData.name, liveValue, sensorData.unit, showUnit)
                        })
                    end
                end
            end
        end
    end
end

local function background(widget)
    update(widget, widget.options)
end

local function refresh(widget)
    update(widget, widget.options)
    
    local x = widget.zone.x
    local y = widget.zone.y
    local w = widget.zone.w
    local h = widget.zone.h

    -- Farbpalette definieren (Dunkelblau & Gold-Orange)
    local col_bg      = lcd.RGB(10, 25, 49)     -- Tiefes Dunkelblau (Hintergrund)
    local col_header  = lcd.RGB(20, 46, 86)     -- Kopfzeilen-Blau
    local col_row_alt = lcd.RGB(15, 36, 68)     -- Dezente Zebra-Zeile
    local col_name    = lcd.RGB(210, 230, 255)  -- Helles Eisblau für Sensor-Namen
    local col_gold    = lcd.RGB(255, 195, 35)   -- Kräftiges Gold-Orange für Werte & Akzente

    -- Verhindert unsichtbare schwarze Schrift, falls EdgeTX Schwarz als Standard setzt
    local valColor = widget.options["Wertfarbe"]
    if not valColor or valColor == BLACK or valColor == 0 then
        valColor = col_gold
    end

    -- 1. Gesamten Widget-Hintergrund dunkelblau füllen
    lcd.setColor(CUSTOM_COLOR, col_bg)
    lcd.drawFilledRectangle(x, y, w, h, CUSTOM_COLOR)

    -- 2. Kopfzeile (Header) zeichnen - Linie sitzt jetzt deutlich tiefer bei y + 32
    local header_h = 32
    lcd.setColor(CUSTOM_COLOR, col_header)
    lcd.drawFilledRectangle(x, y, w, header_h, CUSTOM_COLOR)
    
    -- Gold-Orange Akzentlinie unter der Kopfzeile
    lcd.setColor(CUSTOM_COLOR, col_gold)
    lcd.drawFilledRectangle(x, y + header_h, w, 2, CUSTOM_COLOR)

    -- Überschrift links (mit sauberem Abstand nach oben und zur Linie)
    lcd.setColor(CUSTOM_COLOR, WHITE)
    lcd.drawText(x + 8, y + 7, "AllTelemetrie", SMLSIZE + BOLD + CUSTOM_COLOR)

    -- Datum & Uhrzeit rechts in kleiner gelber Schrift
    local dt = getDateTime()
    if dt then
        local dateStr = string.format("%02d.%02d.%04d | %02d:%02d", dt.day, dt.mon, dt.year, dt.hour, dt.min)
        lcd.setColor(CUSTOM_COLOR, col_gold)
        lcd.drawText(x + w - 8, y + 8, dateStr, SMLSIZE + RIGHT + CUSTOM_COLOR)
    end

    -- Nutzbare Fläche unterhalb des Headers berechnen
    local content_y = y + header_h + 6
    local pad_x = 8
    local pad_bottom = 5
    local usable_w = w - (pad_x * 2)
    local usable_h = h - header_h - 6 - pad_bottom
    local count = #s_list
    
    if count == 0 then
        lcd.setColor(CUSTOM_COLOR, col_name)
        lcd.drawText(x + pad_x, content_y + 4, "Keine aktiven Sensoren...", SMLSIZE + CUSTOM_COLOR)
        return
    end
    
    -- 3. Spalten bestimmen (Manuell oder Auto)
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
    
    -- 4. Schriftgröße & Zeilenhöhe bestimmen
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
    
    -- 5. Auto-Page-Scrolling
    local total_pages = math.ceil(count / sensors_per_page)
    local now = getTime()
    
    if total_pages > 1 then
        if now - last_page_switch > 400 then
            current_page = current_page + 1
            if current_page > total_pages then
                current_page = 1
            end
            last_page_switch = now
        end
    else
        current_page = 1
    end
    
    local total_counts = {}
    for _, s in ipairs(s_list) do
        total_counts[s.raw_name] = (total_counts[s.raw_name] or 0) + 1
    end
    
    local start_index = ((current_page - 1) * sensors_per_page) + 1
    local end_index = math.min(start_index + sensors_per_page - 1, count)
    local col_w = math.floor(usable_w / cols)
    
    -- 6. Sensoren zeichnen
    local display_counter = 0
    for index = start_index, end_index do
        local sensor = s_list[index]
        
        local col_idx = math.floor(display_counter / max_rows)
        local row_idx = display_counter % max_rows
        
        local current_x = x + pad_x + (col_idx * col_w)
        local current_y = content_y + (row_idx * row_h)
        
        if row_idx % 2 == 0 then
            lcd.setColor(CUSTOM_COLOR, col_row_alt)
            lcd.drawFilledRectangle(current_x, current_y, col_w - 6, row_h - 2, CUSTOM_COLOR)
        end
        
        local displayName = sensor.raw_name
        if total_counts[sensor.raw_name] > 1 then
            displayName = string.format("%s-%d", sensor.raw_name, sensor.occurence)
        end
        
        -- Sensor-Name linksbündig (Helles Eisblau/Weiß)
        lcd.setColor(CUSTOM_COLOR, col_name)
        lcd.drawText(current_x + 4, current_y + 1, displayName, font_flag + CUSTOM_COLOR)
        
        -- Messwert rechtsbündig (Kleine gelbe Schrift)
        lcd.setColor(CUSTOM_COLOR, valColor)
        lcd.drawText(current_x + col_w - 10, current_y + 1, sensor.val, font_flag + RIGHT + CUSTOM_COLOR)
        
        display_counter = display_counter + 1
    end
    
    -- Seitenanzeige unten rechts, falls mehrere Seiten existieren
    if total_pages > 1 then
        local page_str = string.format("Seite %d/%d", current_page, total_pages)
        lcd.setColor(CUSTOM_COLOR, col_gold)
        lcd.drawText(x + w - 8, y + h - 13, page_str, SMLSIZE + RIGHT + CUSTOM_COLOR)
    end
end

local function destroy(widget)
    s_list = nil
    ignore_sensors = nil
    unit_map = nil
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

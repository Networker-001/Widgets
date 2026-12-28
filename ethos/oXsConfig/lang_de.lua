-- /SCRIPTS/TOOLS/oXsConfig/lang_de.lua
return {
  main = {
    cat_all         = "Alle",
    log_ready       = "oXsConfig bereit.",
    log_list_fmt    = "Liste geladen (%d)",
    rp_feedback     = "RP2040 Rueckmeldung:",
    scr_missing     = "Screen-Datei fehlt:",

    tabs = { "Pins", "Param", "Volt", "Gyro", "Stabi", "Mix", "Befehle" },

    cmd_cal_fmt     = "Kalibrierung (0x%02X)",
    cmd_names       = {
      [0x10] = "Gyro Horizontal-Cal",
      [0x11] = "Gyro 6-Lagen Messung",
      [0x12] = "Gyro 6-Lagen Abschluss",
      [0x13] = "Gyro Vertikal-Cal",
      [0x14] = "Gyro Nullpunkt",
      [0x20] = "Volt/Curr Auto-Abgleich",
      [0x30] = "Stabi Mix Auto-Learn"
    }
  },

    pins = {
    opt_free          = "Frei (deaktivieren)",
    gpio_free_fmt     = "%02d: frei",
    scan_load_fmt     = " (Lade %d/%d)",

    log_scan_err      = "ERR: Schnellscan fehlgeschlagen",
    log_scan_ok       = "Schnellscan fertig (30 GPIOs)",
    log_scan_cnt_fmt  = "Pin-Belegung geladen (%d)",
    log_already_free  = "GPIO %d ist bereits frei",
    log_freed_fmt     = "GPIO %d freigegeben (255)",
    log_assigned_fmt  = "#%d -> GPIO %d gesendet",

    hw_uart0          = "Hardware: UART0 TX/RX + I2C",
    hw_uart1          = "Hardware: UART1 TX/RX + I2C",
    hw_adc            = "Hardware: ADC0..3 (Volt 1..4)",
    hw_dio            = "Digital I/O / PWM / PIO",

    conflict_title    = "KONFLIKT! Mehrfach belegt:",
    conflict_fmt      = "#%d & #%d auf diesem Pin!",
    assigned_fmt      = "Belegt: #%d %s",
    status_free       = "Status: FREI verfuegbar",

    allowed_funcs     = "Erlaubte Funktionen:",
    btn_assign        = "Zuweisen & Senden",
    btn_reread        = "Neu lesen",
    save_hint         = "Danach Tab 'Befehle' -> Save!",

    help_title        = "Anleitung Pin-Manager:",
    help_1            = "1. Links GPIO 0..29 antippen.",
    help_2            = "   Gruen=Frei, Blau=Belegt,",
    help_3            = "   Rot=Doppelbelegung!",
    help_4            = "2. Rechts Funktion waehlen &",
    help_5            = "   'Zuweisen & Senden' tippen.",
    help_6            = "Danach Tab 'Befehle' -> Save!"
  },

  params = {
    cat_all         = "Alle",
    cat_label       = "Kategorie:",
    param_fmt       = "Parameter (%d/%d):",
    editor_label    = "Neuer Wert",
    loading         = "Lade...",
    btn_fetch       = "Abrufen",
    btn_send        = "Senden",
    tip_1           = "Tipp: Danach im Tab 'Befehle'",
    tip_2           = "'Save Config' ausfuehren!",

    detail_title    = "Parameter-Details:",
    cur_prefix      = "Aktuell: ",
    mode_enum       = "Modus: Feste Auswahl-Liste",
    range_pin       = "Bereich: GPIO 0..29 / 255",
    range_ch        = "Bereich: Kanal 1..16 / 255",
    min_prefix      = "Min: ",
    max_prefix      = "Max: ",
    wait_rp2040     = "Warte auf Daten vom RP2040...",

    hint_yes        = "'Y' = JA (Aktiv)",
    hint_no         = "'N' = NEIN (Aus)",
    hint_on         = "Status: EIN (1)",
    hint_off        = "Status: AUS (0)",
    hint_pin_off    = "255 = Pin deaktiviert",
    hint_pin_fmt    = "RP2040 GPIO %d",
    hint_ch_off     = "255 = Kein Kanal",
    hint_ch_fmt     = "RC-Kanal %d",
    hint_disabled   = "255 = Deaktiviert",
    
    enum_28 = {
      [255] = "255 = Pin deaktiviert",
      [2]   = "RP2040 GPIO 2 (SDA)",
      [6]   = "RP2040 GPIO 6 (SDA)",
      [10]  = "RP2040 GPIO 10 (SDA)",
      [14]  = "RP2040 GPIO 14 (SDA)",
      [18]  = "RP2040 GPIO 18 (SDA)",
      [22]  = "RP2040 GPIO 22 (SDA)",
      [26]  = "RP2040 GPIO 26 (SDA)"
    },
    enum_29 = {
      [255] = "255 = Pin deaktiviert",
      [3]   = "RP2040 GPIO 3 (SCL)",
      [7]   = "RP2040 GPIO 7 (SCL)",
      [11]  = "RP2040 GPIO 11 (SCL)",
      [15]  = "RP2040 GPIO 15 (SCL)",
      [19]  = "RP2040 GPIO 19 (SCL)",
      [23]  = "RP2040 GPIO 23 (SCL)",
      [27]  = "RP2040 GPIO 27 (SCL)"
    },

    enum_32 = {
      [67] = "'C' = CRSF / ELRS",
      [83] = "'S' = FrSky S.Port",
      [70] = "'F' = FrSky F.Port",
      [74] = "'J' = Jeti ExBus",
      [72] = "'H' = Graupner HoTT",
      [77] = "'M' = Multiplex MSB",
      [73] = "'I' = FlySky IBus",
      [88] = "'X' = Spektrum SRXL2"
    },
    enum_42 = {
      [85] = "'U' = UBLOX GPS",
      [78] = "'N' = NMEA GPS",
      [67] = "'C' = CADIS GPS"
    },
    enum_44 = {
      [72] = "'H' = Hold (Halten)",
      [67] = "'C' = Custom (Festwerte)"
    },
    enum_53 = {
      [0] = "0 = Normal (AUS)",
      [1] = "1 = Invertiert (EIN)"
    },
    enum_57 = {
      [255] = "255 = Kein ESC",
      [72]  = "'H' = Hobbywing",
      [75]  = "'K' = Kontronik",
      [74]  = "'J' = Jeti",
      [67]  = "'C' = Castle",
      [66]  = "'B' = BLHeli / KISS"
    },
    enum_93 = {
      [1] = "1 = Normal",
      [2] = "2 = Mittel",
      [3] = "3 = Stark"
    },
    enum_94 = {
      [1] = "1 = Faktor x2",
      [2] = "2 = Faktor x4",
      [3] = "3 = Faktor x8",
      [4] = "4 = Faktor x16"
    },
    enum_96 = {
      [0]  = "0 = AUS",
      [1]  = "1 = EIN",
      [78] = "'N' = NEIN (AUS)",
      [89] = "'Y' = JA (EIN)"
    },
    enum_115 = {
      [0] = "0 = Aus",
      [1] = "1 = LTM",
      [2] = "2 = LTM SIM",
      [3] = "3 = FRSKY",
      [4] = "4 = FRSKY SIM"
    },
    enum_120 = {
     [78] = "'N' = NEIN (AUS)",
     [89] = "'Y' = JA (EIN)",
     [0]  = "0 = AUS",
     [1]  = "1 = EIN"
   },
   enum_148 = {
     [0] = "0 = Standard RP2040",
     [1] = "1 = Pimoroni Servo 2040"
   }

  },

  volt = {
    input_names      = { "Volt 1", "Volt 2", "Volt 3", "Volt 4" },
    input_fmt        = "%d/%d: %s (ID %d)",
    sensor_fmt       = "Sensor (%d/%d): %s",

    target_curr      = "1. Last-Soll",
    target_volt      = "1. Akku-Soll",
    scale_label      = "2. Teiler-Faktor",
    loading          = "Lade...",

    log_not_loaded   = "ERR: Daten noch nicht geladen!",
    log_scale_wait   = "ERR: Scale noch nicht geladen!",
    log_val_low      = "ERR: Ist-Wert zu klein (<=0.05)",
    log_offset_fmt   = "Nullpunkt Offset=%dmV",

    btn_auto         = "Auto-Abgleich & Senden",
    btn_zero_curr    = "Strom-Nullpunkt (0.00 A)",
    btn_send_scale   = "Teiler-Faktor senden",

    box_title_fmt    = "Abgleich (%s):",
    ist_fmt          = "Telemetrie Ist:  %.2f %s",
    soll_fmt         = "Messgeraet Soll: %.2f %s",
    diff_fmt         = "Abweichung:     %+.2f %s",
    curr_info_fmt    = "Offset: %d mV | Scale: %.3f",
    new_scale_fmt    = "Neuer Teiler-Faktor: %.3f",
    help_hint        = "Tippe auf [?] fuer Anleitung",
    meas_point       = "Messpunkt: Direkt am Akku",

    help_title_fmt   = "Anleitung (%s):",
    help_curr_1      = "1. Motor AUS (Nullstrom).",
    help_curr_2      = "2. 'Strom-Nullpunkt' druecken.",
    help_curr_3      = "3. Halbgas -> Wattmeter lesen.",
    help_curr_4      = "4. Last-Soll setzen & Abgleich.",
    help_volt_1      = "1. Multimeter direkt am Akku",
    help_volt_2      = "   (VOR Spannungsteiler) lesen.",
    help_volt_3      = "2. Wert oben als Soll setzen.",
    help_volt_4      = "3. 'Auto-Abgleich' druecken.",
    help_save        = "Danach Tab 'Befehle' -> Save!"
  },

  stabi = {
    roll_name     = "1: Querruder (Roll)",
    roll_short    = "Quer (Roll)",
    roll_test1    = "Modell nach RECHTS kippen:",
    roll_test2    = "Rechtes Querruder muss RUNTER!",

    pitch_name    = "2: Hoehenruder (Pitch)",
    pitch_short   = "Hoehe (Pitch)",
    pitch_test1   = "Modell-Nase nach UNTEN:",
    pitch_test2   = "Hoehenruder muss nach OBEN!",

    yaw_name      = "3: Seitenruder (Yaw)",
    yaw_short     = "Seite (Yaw)",
    yaw_test1     = "Modell-Nase nach RECHTS:",
    yaw_test2     = "Seitenruder muss nach LINKS!",

    log_ch_set    = "Kanaele gesetzt: %d/%d/%d",
    log_no_mix    = "ERR: Keine Mischer erkannt!",

    axis_fmt      = "Achse (%d/%d): %s",
    gain_label    = "Achsen-Gain (0..127)",
    btn_send_ch   = "Kanaele CH %d/%d/%d senden",
    btn_send_gain = "Achsen-Gain senden",
    loading       = "Lade...",

    mode_stab     = "Modus (Stabilize):",
    mode_hold     = "Modus (Hold):",
    mode_load     = "Modus (Lade...):",
    ctrl_ch       = "Steuer-CH (#59):",

    gain_info     = "Achsen-Gain: %d (%d %%)",
    mix_info      = "EdgeTX Mischer: Q=%d H=%d S=%d",
    ground_test   = "Boden-Test (Stabi EIN):",
    help_hint     = "Tippe auf [?] fuer Anleitung",

    help_title    = "Anleitung Stabi-Setup:",
    help_1        = "1. Kanaele Q/H/S senden.",
    help_2        = "2. Achsen-Gain (0..127) setzen.",
    help_3        = "3. Haken: Stabilize vs. Hold.",
    help_4        = "4. Steuer-CH (#59) mit -/+.",
    help_5        = "Danach Tab 'Befehle' -> Save!"
  },
  gyro = {
    status_ready    = "Bereit zur Kalibrierung",
    status_reset    = "6-Lagen verworfen (Reset)",
    status_horiz    = "Sende Horizontal-Cal...",
    status_vert     = "Sende Vertikal-Cal...",
    status_gyro0    = "Sende Gyro-Nullpunkt...",
    status_meas_fmt = "Messe Lage %d/6...",
    status_calc     = "Berechne 6-Lagen...",

    pose1_name      = "1: Normal (Waagerecht)",
    pose1_short     = "1: Normal",
    pose1_hint      = "Modell normal auf Tisch.",

    pose2_name      = "2: Rueckenlage (Kopf)",
    pose2_short     = "2: Ruecken",
    pose2_hint      = "Modell 180 Grad auf Ruecken.",

    pose3_name      = "3: Linke Flaeche unten",
    pose3_short     = "3: Links",
    pose3_hint      = "Linke Flaeche senkrecht.",

    pose4_name      = "4: Rechte Flaeche unten",
    pose4_short     = "4: Rechts",
    pose4_hint      = "Rechte Flaeche senkrecht.",

    pose5_name      = "5: Nase nach oben",
    pose5_short     = "5: Nase hoch",
    pose5_hint      = "Rumpf senkrecht, Nase oben.",

    pose6_name      = "6: Nase nach unten",
    pose6_short     = "6: Nase runter",
    pose6_hint      = "Rumpf senkrecht, Nase unten.",

    sec1_title      = "1. Einbaulage & Gyro-Null:",
    btn_horiz       = "Horiz",
    btn_vert        = "Vert",
    btn_gyro0       = "Gyro0",

    sec2_title      = "2. 6-Lagen-Kalibrierung:",
    btn_measure     = "Aktuelle Lage messen",
    btn_finish      = "Abschliessen",
    btn_reset       = "Reset",
    progress_fmt    = "Fortschritt (%d/6 - Tippen=Wahl):",

    title_1a        = "1a: Horizontal (Tisch)",
    title_1b        = "1b: Vertikal (Nase)",
    title_1c        = "1c: Gyro-Nullpunkt",
    live_deg        = "Live (Grad)",

    hint_1a         = "Modell waagerecht hinstellen.",
    hint_1b         = "Modell senkrecht, Nase oben!",
    hint_1c         = "Modell still halten -> Gyro0",

    help_title      = "Anleitung Gyro-Kalibrierung:",
    help_1          = "1. Horiz, Vert & Gyro0 druecken.",
    help_2          = "2. Alle 6 Lagen ruhig messen.",
    help_3          = "3. Verwackelt? Kaestchen 1-6",
    help_4          = "   tippen oder 'Reset' nutzen.",
    help_5          = "4. 'Abschliessen' -> Tab Befehle",
    help_6          = "   und 'Save Config' ausfuehren!"
  },
mix = {
    log_no_mix     = "ERR: Keine Ruder-Mischer!",
    log_sent_fmt   = "Auto-Learn (%d CH) gesendet!",
    log_read_ok    = "EdgeTX Mischer eingelesen",

    title_slots    = "Ruder-Zuordnung (%d Kanaele):",
    btn_read       = "1. EdgeTX auslesen",
    btn_send       = "2. Senden & Flash speichern",
    note_1         = "Beruecksichtigt Input, Mixer",
    note_2         = "und Servo-Min/Max/Reverse!",

    detail_title   = "Kanal-Details (us-Hub):",
    detail_ch_fmt  = "CH%d: Mitte %d (%d..%d)",
    detail_hint1   = "Tippe auf Q/H/S fuer Details",
    detail_hint2   = "Tippe auf [?] fuer Anleitung",
    no_channels    = "Keine Ruder-Kanaele gefunden.",

    help_title     = "Knueppelloses Auto-Learn:",
    help_1         = "Liest Input-Weight, Mischer",
    help_2         = "(Diff/V-Leitwerk/Delta) und",
    help_3         = "Output-Min/Max aus EdgeTX",
    help_4         = "und berechnet die exakten",
    help_5         = "us-Werte ohne Knueppeln!"
  },
    commands = {
    title_sec       = "System-Befehle:",
    btn_exec        = "Befehl ausfuehren",
    btn_confirm_del = "WIRKLICH LOESCHEN?",
    log_warn        = "WARNUNG: Nochmal druecken!",
    log_send_prefix = "Sende: ",

    unsaved_fmt     = "Ungespeichert (%d):",
    all_saved       = "Alles im Flash gespeichert.",
    more_fmt        = "... +%d weitere Aenderungen",

    save_title      = "Save Config (Flash)",
    save_desc       = {
      "Speichert alle geaenderten",
      "Parameter dauerhaft im Flash",
      "des RP2040.",
      "Kein Neustart erforderlich."
    },

    reboot_title    = "Save & Reboot",
    reboot_desc     = {
      "Speichert die Konfiguration",
      "im Flash und startet den",
      "RP2040 sofort neu.",
      "Wichtig bei Pin-/PID-Aenderung!"
    },

    drop_title      = "Drop & Reboot",
    drop_desc       = {
      "Startet den RP2040 sofort",
      "neu, OHNE zu speichern.",
      "Verwirft ungespeicherte",
      "Test-Aenderungen im RAM."
    },

    reset_title     = "Flash loeschen",
    reset_desc      = {
      "ACHTUNG: Setzt ALLE Werte",
      "auf Werkseinstellungen",
      "zurueck und startet den",
      "RP2040 neu!"
    },

    exit_title      = "Beenden (Exit)",
    exit_desc       = {
      "Beendet oXsConfig und kehrt",
      "zurueck zum EdgeTX-Menue.",
      "Vorher Save Config nicht",
      "vergessen!"
    }
  }

}

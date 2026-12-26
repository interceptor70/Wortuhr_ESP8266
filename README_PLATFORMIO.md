PlatformIO Setup für dieses Projekt
=================================

Kurzanleitung (Deutsch):

- Dieses Repo enthält Arduino/ESP8266-Quellcode im Ordner `src/`.
- Die beigefügte `platformio.ini` richtet ein ESP8266-Environment ein.

Schnellbefehle (Terminal):

```bash
# D1 mini bauen
pio run -e d1_mini

# Firmware auf COM3 hochladen
pio run -e d1_mini -t upload --upload-port COM3

# Seriellen Monitor auf COM3 öffnen
pio device monitor -p COM3 -b 115200
```

Hinweise:
- Das Environment `d1_mini` ist für den WeMos D1 mini mit 4 MB Flash und 3 MB LittleFS konfiguriert.
- `LED_LAYOUT_HORIZONTAL_1` verwendet 11×11 LEDs in horizontalen Zickzack-Zeilen. Die Minutenanzeigen liegen auf 112, 114, 116 und 118; LED 114 zeigt bei aktivem Alarm dessen Farbe vorrangig an.
- Animationen unterstützen 11 Zeilen; bei älteren Dateien ohne `Zeile_10` bleibt diese zunächst schwarz. Für den aktualisierten Editor muss der LittleFS-Inhalt aktualisiert werden.
- Ein `uploadfs`-Upload ersetzt den bestehenden LittleFS-Inhalt.
- Ergänze oder entferne Bibliotheken unter `lib_deps` in `platformio.ini` je nach Projektbedarf.
- PlatformIO kompiliert `.ino`-Dateien im Ordner `src/` automatisch.

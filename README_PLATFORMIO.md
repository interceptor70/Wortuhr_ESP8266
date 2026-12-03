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
- Ein `uploadfs`-Upload ersetzt den bestehenden LittleFS-Inhalt.
- Ergänze oder entferne Bibliotheken unter `lib_deps` in `platformio.ini` je nach Projektbedarf.
- PlatformIO kompiliert `.ino`-Dateien im Ordner `src/` automatisch.

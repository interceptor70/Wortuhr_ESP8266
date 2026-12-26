# FHEM-Modul für die WLAN-Wortuhr

Das Modul `98_Wortuhr.pm` bindet die WLAN-Wortuhr in FHEM ein. Es liest Zustände und Sensorwerte über die API der Wortuhr aus und steuert die Uhr über HTTP-Befehle.

## Unterstützte Funktionen

- Zustandsabfrage und regelmäßiges Polling
- Temperatur, Luftfeuchtigkeit, Luftdruck und LDR-Wert
- WLAN-, System-, Audio- und Wetterinformationen
- Modus-, Einstellungs-, Alarm- und Timersteuerung
- Nachrichten, Lauftexte, Ereignisse und Animationen
- MP3-Dateien und Audio-Presets
- Kalenderanzeige über das FHEM-Modul `CALVIEW`
- Erinnerungen für Mülltermine mit Animation, Audio und Text

## Installation

1. Die Datei `98_Wortuhr.pm` aus diesem Verzeichnis in das FHEM-Modulverzeichnis kopieren, üblicherweise:

   ```text
   /opt/fhem/FHEM/98_Wortuhr.pm
   ```

2. FHEM neu starten oder das Modul neu laden:

   ```text
   reread 98_Wortuhr.pm
   ```

3. Die IP-Adresse der Wortuhr anpassen. Die Uhr muss über HTTP erreichbar sein.

4. Das FHEM-Gerät anlegen:

   ```text
   define meineWortuhr Wortuhr
   attr meineWortuhr ip 192.168.1.100
   ```

Ersetze `192.168.1.100` durch die tatsächliche IP-Adresse der Wortuhr.

## Grundeinstellungen

```text
attr meineWortuhr interval_api 60
attr meineWortuhr interval_cal 3600
attr meineWortuhr cal_count 3
attr meineWortuhr reminder_time_start 9
attr meineWortuhr reminder_interval 60
```

- `interval_api`: Abfrageintervall für die Wortuhr in Sekunden
- `interval_cal`: Aktualisierungsintervall für Kalenderinformationen in Sekunden
- `cal_count`: Anzahl der angezeigten nächsten Kalendereinträge
- `reminder_time_start`: früheste Uhrzeit für Müll-Erinnerungen
- `reminder_interval`: Mindestabstand zwischen Erinnerungen in Minuten

## Wichtige Befehle

```text
get meineWortuhr status
get meineWortuhr settings
get meineWortuhr all

set meineWortuhr current_mode MODE_TIME
set meineWortuhr Helligkeit 60
set meineWortuhr Transition Snake
set meineWortuhr TransitionTest
set meineWortuhr Nachricht text Hallo Welt
set meineWortuhr Lauftext Guten Morgen
set meineWortuhr Animation HERZ
set meineWortuhr reboot
```

Weitere Set-Befehle werden abhängig von den Attributen und verfügbaren Presets dynamisch erzeugt.

## Nachrichten und Ereignisse

Ein einfacher Lauftext:

```text
set meineWortuhr Nachricht text Paket angekommen buzzer off
```

Eine Nachricht mit Vor- und Nachanimation:

```text
set meineWortuhr Nachricht ALARM Alarm! KERZE
```

Ein definiertes Ereignis:

```text
set meineWortuhr Event text Feiertagsgruss color 5 audio 733 preani FEUERWERK postani FEUERWERK
```

## Presets

Presets werden als Attribute mit `Name=Wert` und mehreren Einträgen durch Semikolon getrennt konfiguriert.

```text
attr meineWortuhr lauftext_presets GutenMorgen=Guten Morgen|1|0
attr meineWortuhr nachricht_presets Paket=Paket ist da|2|0||HERZ
attr meineWortuhr event_presets Geburtstag=Alles Gute zum Geburtstag|9|720|HERZ|HERZ
attr meineWortuhr audio_presets Begruessung=700|100
```

Danach sind unter anderem folgende Befehle verfügbar:

```text
set meineWortuhr LauftextPreset GutenMorgen
set meineWortuhr NachrichtPreset Paket
set meineWortuhr EventPreset Geburtstag
set meineWortuhr AudioPreset Begruessung
```

MP3-Dateien aus `Sounds/mp3` werden als `AudioPreset`-Auswahl angeboten und über ihre vierstellige Dateinummer abgespielt.

## Müll-Erinnerungen

Für Müll-Erinnerungen muss ein FHEM-Gerät mit dem Namen `myCalView` vorhanden sein und Kalenderdaten bereitstellen.

Die Konfiguration erfolgt je Müllart:

```text
attr meineWortuhr muell_gelb_config MUELL_GELB,700,9
attr meineWortuhr muell_bio_config MUELL_BRAUN,700,9
attr meineWortuhr muell_rest_config MUELL_BRAUN_SCHWARZ,700,9
attr meineWortuhr muell_papier_config MUELL_BLAU,700,9
```

Format je Attribut:

```text
Animation,Audio,Farbschema
```

Eine Erinnerung quittieren:

```text
set meineWortuhr Muell_erledigt
```

## Kalender

Mit einem vorhandenen `CALVIEW`-Gerät werden bis zu `cal_count` Termine gelesen und als Readings bereitgestellt:

- `cal_1_event`
- `cal_1_days`
- `next_event_info`
- `calLastUpdate`

Kalenderdaten können manuell aktualisiert werden:

```text
set meineWortuhr Kalender_Update
```

## Attribute

Wichtige Attribute:

- `ip`: IP-Adresse oder Hostname der Wortuhr
- `interval_api`: API-Abfrageintervall
- `interval_cal`: Kalenderaktualisierung
- `cal_count`: Anzahl der Kalendereinträge
- `baikal_url`, `baikal_user`, `baikal_password`: Baikal-/CalDAV-Konfiguration
- `animations`: durch Komma getrennte Liste verfügbarer Animationen
- `lauftext_presets`: Lauftext-Presets
- `nachricht_presets`: Nachrichten-Presets
- `event_presets`: Ereignis-Presets
- `audio_presets`: Audio-Presets
- `audio_sounds_dir`: Verzeichnis mit MP3-Dateien
- `muell_gelb_config`: Konfiguration gelber Müll
- `muell_bio_config`: Konfiguration Biomüll
- `muell_rest_config`: Konfiguration Restmüll
- `muell_papier_config`: Konfiguration Papiermüll
- `reminder_time_start`: Beginn des Erinnerungszeitraums
- `reminder_interval`: Erinnerungsabstand
- `silent_after`: optionales Ende stiller Erinnerungen

## Wichtigste Readings

- `state`, `version`, `last_api_update`
- `temperature`, `humidity`, `pressure`
- `wifi_rssi`, `wifi_ssid`, `ip_address`
- `free_heap`, `cpu_frequency`
- `ldr_value`, `ldr_brightness`
- `speaker`, `volume`
- `moonphase`, `sunrise`, `sunset`
- `current_mode`, `event_timer`, `auto_mode_timer`
- `weather_temperature`, `weather_humidity`, `weather_wind`, `weather_icon`
- `next_event_info`, `reminder_status`, `next_reminder_time`

## Fehlerprüfung

Bei Problemen zunächst prüfen:

1. Ist die Wortuhr eingeschaltet und im WLAN erreichbar?
2. Ist `attr meineWortuhr ip <Adresse>` korrekt gesetzt?
3. Ist `/apidata` im Browser erreichbar?
4. Ist die FHEM-HTTP-Schnittstelle verfügbar?
5. FHEM-Log auf HTTP-, JSON- oder Verbindungsfehler prüfen:

   ```text
   logfile /var/log/fhem/fhem.log
   ```

## Dateien

- `98_Wortuhr.pm`: FHEM-Modul
- `README.md`: Installation, Konfiguration und Befehlsübersicht

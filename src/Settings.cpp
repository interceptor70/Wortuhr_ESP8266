//******************************************************************************
// Settings.cpp  –  jetzt mit LittleFS statt EEPROM
//******************************************************************************

#include "Settings.h"
#include <LittleFS.h>

Settings::Settings()
{
    loadFromEEPROM();   // Name bleibt, Inhalt ändert sich
}

Settings::~Settings()
{
}

// Set all defaults
void Settings::resetToDefault()
{
    mySettings.magicNumber = SETTINGS_MAGIC_NUMBER;
    mySettings.version = SETTINGS_VERSION;
    strcpy(mySettings.systemname, WIFIHOSTNAME);
    mySettings.useAbc = true;
    mySettings.brightness = 70;
    mySettings.color = WHITE;
    mySettings.colorChange = COLORCHANGE_FIVE;
    mySettings.transition = TRANSITION_ALLE_NACHEINANDER;
    mySettings.modeChange = true;
    mySettings.itIs = true;
    mySettings.alarm1 = false;
    mySettings.alarm1Time = 0;
    mySettings.alarm1Weekdays = 0b11111110;
    mySettings.alarm2 = false;
    mySettings.alarm2Time = 0;
    mySettings.alarm2Weekdays = 0b11111110;
    mySettings.nightOffTime = 10860;
    mySettings.dayOnTime = 18000;
    mySettings.hourBeep = true;
    mySettings.volume = 100;
    mySettings.sprecher = true;          // vicki
    mySettings.randomsound = false;
    mySettings.weekdaysoundfile[0] = 8; // Sonntag
    mySettings.weekdaysoundfile[1] = 0;
    mySettings.weekdaysoundfile[2] = 1;
    mySettings.weekdaysoundfile[3] = 2;
    mySettings.weekdaysoundfile[4] = 3;
    mySettings.weekdaysoundfile[5] = 4;
    mySettings.weekdaysoundfile[6] = 5;  // Samstag
    mySettings.weekendlater = true;
    mySettings.vickihans24h = true;
    strcpy(mySettings.ntphost, NTP_SERVER);
    mySettings.corner_color = ORANGE;
    mySettings.corner_colorChange = COLORCHANGE_FIVE;
    mySettings.bg_color = 0x320032;
    mySettings.enable_bg_color = 0;
    strcpy(mySettings.openweatherapikey, DEFAULTAPIKEY);
    strcpy(mySettings.openweatherlocation, LOCATION);
    for (int i = 0; i < 9; i++) mySettings.highscore[i] = 0;
    mySettings.highscore[1] = 40;
    mySettings.highscore[2] = 163;
    mySettings.highscore[3] = 176;
    mySettings.standort_hoehe = HOEHE_UEBER_0;
    mySettings.auto_mode_change = AUTO_MODECHANGE_TIME / 60;
    mySettings.ani_sunrise = true;
    mySettings.ani_sunset = true;
    mySettings.latitude = LATITUDE;
    mySettings.longitude = LONGITUDE;
    mySettings.singlegong = false;
    mySettings.networkDmxEnabled = true;
    mySettings.networkDmxPort = DDP_PORT;
    mySettings.networkDmxProtocol = 0;

    saveToEEPROM();   // speichert jetzt in LittleFS
}

// -------------------------------------------------
// Laden aus LittleFS
// -------------------------------------------------
void Settings::loadFromEEPROM()
{
    if (!LittleFS.begin()) {
        Serial.println(F("LittleFS mount failed – using defaults"));
        resetToDefault();
        return;
    }

    File file = LittleFS.open("/settings.bin", "r");
    if (!file) {
        Serial.println(F("No settings file found – using defaults"));
        resetToDefault();
        return;
    }

    size_t size = file.size();
    if (size != sizeof(mySettings)) {
        Serial.printf("Settings file size mismatch (%u vs %u) – using defaults\n",
                      size, sizeof(mySettings));
        file.close();
        resetToDefault();
        return;
    }

    file.read((uint8_t*)&mySettings, sizeof(mySettings));
    file.close();

    // Version / Magic prüfen
    if (mySettings.magicNumber != SETTINGS_MAGIC_NUMBER ||
        (mySettings.version != 2 && mySettings.version != 3 && mySettings.version != 4 &&
         mySettings.version != SETTINGS_VERSION))
    {
        Serial.println(F("Settings version/magic mismatch – resetting"));
        resetToDefault();
        return;
    }

    if (mySettings.version != SETTINGS_VERSION) {
        if ((mySettings.version == 2 && mySettings.transition == 20) ||
            (mySettings.version == 3 && mySettings.transition == 26) ||
            (mySettings.version == 4 && mySettings.transition == 30))
            mySettings.transition = TRANSITION_ALLE_NACHEINANDER;
        else if ((mySettings.version == 2 && mySettings.transition == 21) ||
                 (mySettings.version == 3 && mySettings.transition == 27) ||
                 (mySettings.version == 4 && mySettings.transition == 31))
            mySettings.transition = TRANSITION_RANDOM;
        mySettings.version = SETTINGS_VERSION;
        if (!saveToEEPROM()) Serial.println(F("ERROR: Could not save migrated settings"));
    }

#ifdef DEBUG
    Serial.println(F("Settings loaded from LittleFS."));
#endif
}

// -------------------------------------------------
// Speichern in LittleFS
// -------------------------------------------------
bool Settings::saveToEEPROM()
{
    if (!LittleFS.begin()) {
        Serial.println(F("ERROR: LittleFS mount failed"));
        return false;
    }

    File file = LittleFS.open("/settings.bin", "w");
    if (!file) {
        Serial.println(F("ERROR: Could not open /settings.bin for writing"));
        return false;
    }

    size_t written = file.write((uint8_t*)&mySettings, sizeof(mySettings));
    file.close();

    if (written != sizeof(mySettings)) {
        Serial.println(F("ERROR: Could not write all settings to LittleFS"));
        return false;
    }

#ifdef DEBUG
    Serial.println(F("Settings saved to LittleFS (/settings.bin)."));
#endif
    return true;
}
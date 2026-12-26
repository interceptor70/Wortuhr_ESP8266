##############################################################################
# FHEM Modul für WLAN-Wortuhr - Version 2.1
# Features: BME280, LDR, CALVIEW, M�ll-Reminder mit erweiterten Info-Readings
##############################################################################
package main;

use strict;
use warnings;
use JSON;
use Time::HiRes qw(gettimeofday);
use Time::Local;
use POSIX qw(strftime);
use Encode qw(encode_utf8 decode_utf8);

our $readingFnAttributes;

sub Wortuhr_Initialize($) {
    my ($hash) = @_;
    $hash->{DefFn}    = "Wortuhr_Define";
    $hash->{SetFn}    = "Wortuhr_Set";
    $hash->{GetFn}    = "Wortuhr_Get";
    $hash->{GetList}  = "status:noArg settings:noArg all:noArg";
    $hash->{AttrList} = "ip " .
                        "baikal_url baikal_user baikal_password " .
                        "interval_api interval_cal cal_count " .
                        "animations lauftext_presets nachricht_presets event_presets audio_presets " .
                        "audio_sounds_dir " .
                        "muell_gelb_config muell_bio_config muell_rest_config muell_papier_config " .
                        "reminder_time_start reminder_interval silent_after " .
                        $readingFnAttributes;
}

sub Wortuhr_Define($$) {
    my ($hash, $def) = @_;
    my @a = split("[ \t][ \t]*", $def);
    $hash->{NAME} = $a[0];
    InternalTimer(gettimeofday()+2, "Wortuhr_Poll", $hash, 0);
    InternalTimer(gettimeofday()+5, "Wortuhr_FetchCalendar", $hash, 0);
    return undef;
}

sub Wortuhr_SendRequest($$$;$) {
    my ($ip, $path, $params, $hash) = @_;
    if ($path eq "commitSettings" && @$params && @$params < 10) {
        my %used = map { $_->[0] => 1 } @$params;
        for my $key (qw(a1 a2 hb srand sprech wsl sg vh24 mc sunr suns br ab co cco cc ccc bgce tr no do ii)) {
            next if ($used{$key});
            push @$params, [$key => ""];
            last if (@$params >= 10);
        }
    }
    my $query = join("&", map { Wortuhr_UrlEncode($_->[0]) . "=" . Wortuhr_UrlEncode($_->[1]) } @$params);
    my $request = { url => "http://$ip/$path" . ($query ne "" ? "?$query" : "") };
    if ($hash && $path =~ /^(?:commitSettings|control)$/) {
        $request->{timeout} = 10;
        $request->{callback} = sub {
            my ($http, $err, $data) = @_;
            if ($err) {
                Log3($hash, 2, "Wortuhr $path failed: $err");
                return;
            }
            Wortuhr_RequestApi($hash, "");
        };
    }
    HttpUtils_NonblockingGet($request);
}

sub Wortuhr_Set($@) {
    my ($hash, @a) = @_;
    my ($name, $cmd, @args) = @a;
    my $val = join(" ", @args);
    my $ip = AttrVal($name, "ip", "");
    my @mode_names = qw(MODE_TIME MODE_ANSAGE MODE_WEEKDAY MODE_DATE MODE_MOONPHASE MODE_TEMPERATUR MODE_LUFTFEUCHTE MODE_LUFTDRUCK MODE_WETTER MODE_EXT_TEMPERATUR MODE_EXT_LUFTFEUCHTE MODE_SEKUNDEN MODE_IP MODE_TEST MODE_RED MODE_GREEN MODE_BLUE MODE_WHITE MODE_TIMER MODE_AUS);
    my @mode_numbers = (0..18, 20);
    my %mode_values;
    @mode_values{@mode_names} = @mode_numbers;
    my %transition_values = (
        NORMAL => 0, FARBENMEER => 1, HOCH => 2, RUNTER => 3, LINKS => 4, RECHTS => 5,
        LINKSUNTEN => 6, RECHTSUNTEN => 7, MITTE => 8, FADE => 9, MATRIX => 10,
        SPIRALELINKS => 11, SPIRALERECHTS => 12, ZEILENWEISE => 13, REGENBOGEN => 14,
        MITTELINKSHERUM => 15, QUADRATE => 16, KREISE => 17, SNAKE => 18,
        ALLE_NACHEINANDER => 20, ZUFALL => 21
    );
    $transition_values{"$_"} = $_ for (0..18, 20, 21);
    my @setting_choices = (
        [Alarm1 => "a1"], [Alarm1Zeit => "a1t"],
        [Alarm1Sonntag => "a1w1"], [Alarm1Montag => "a1w2"], [Alarm1Dienstag => "a1w3"],
        [Alarm1Mittwoch => "a1w4"], [Alarm1Donnerstag => "a1w5"], [Alarm1Freitag => "a1w6"], [Alarm1Samstag => "a1w7"],
        [Alarm2 => "a2"], [Alarm2Zeit => "a2t"],
        [Alarm2Sonntag => "a2w1"], [Alarm2Montag => "a2w2"], [Alarm2Dienstag => "a2w3"],
        [Alarm2Mittwoch => "a2w4"], [Alarm2Donnerstag => "a2w5"], [Alarm2Freitag => "a2w6"], [Alarm2Samstag => "a2w7"],
        [Stundenschlag => "hb"], [TimerMinuten => "ti"], [volume => "vol"],
        [Zufallsstundensound => "srand"], [StundensoundSonntag => "wsf0"], [StundensoundMontag => "wsf1"],
        [StundensoundDienstag => "wsf2"], [StundensoundMittwoch => "wsf3"], [StundensoundDonnerstag => "wsf4"],
        [StundensoundFreitag => "wsf5"], [StundensoundSamstag => "wsf6"], [speaker => "sprech"],
        [WochenendeSpaeterLauter => "wsl"], [Singlegong => "sg"], [Ansage24h => "vh24"],
        [AutoModus => "mc"], [AutoModusTimer => "amct"], [Sonnenaufgang => "sunr"], [Sonnenuntergang => "suns"],
        [Helligkeit => "br"], [ABC => "ab"], [Hauptfarbe => "co"], [Minutenfarbe => "cco"],
        [Hauptfarbwechsel => "cc"], [Minutenfarbwechsel => "ccc"], [HintergrundfarbenModus => "bgce"],
        [HintergrundfarbeHex => "bgc"], [Transition => "tr"], [NachtAus => "no"], [TagEin => "do"],
        [EsIst => "ii"], [timeserver => "ntphost"], [systemname => "sysname"],
        [OpenWeatherApiKey => "owkey"], [OpenWeatherStadt => "owloc"], [StandortHoehe => "hoehe"],
        [Latitude => "latitude"], [Longitude => "longitude"], [UhrzeitDatumSetzen => "st"],
        [SpieleHighscoresLoeschen => "hsres"]
    );
    my %setting_widgets = (
        Alarm1 => "on,off", Alarm2 => "on,off", Alarm1Zeit => "time", Alarm2Zeit => "time",
        Alarm1Sonntag => "on,off", Alarm1Montag => "on,off", Alarm1Dienstag => "on,off",
        Alarm1Mittwoch => "on,off", Alarm1Donnerstag => "on,off", Alarm1Freitag => "on,off", Alarm1Samstag => "on,off",
        Alarm2Sonntag => "on,off", Alarm2Montag => "on,off", Alarm2Dienstag => "on,off",
        Alarm2Mittwoch => "on,off", Alarm2Donnerstag => "on,off", Alarm2Freitag => "on,off", Alarm2Samstag => "on,off",
        Stundenschlag => "on,off", TimerMinuten => "textField", volume => "slider,0,1,30",
        Zufallsstundensound => "on,off",
        StundensoundSonntag => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        StundensoundMontag => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        StundensoundDienstag => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        StundensoundMittwoch => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        StundensoundDonnerstag => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        StundensoundFreitag => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        StundensoundSamstag => "select,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16",
        speaker => "select,Hans,Vicki", WochenendeSpaeterLauter => "on,off", Singlegong => "on,off", Ansage24h => "on,off",
        AutoModus => "on,off", AutoModusTimer => "textField", Sonnenaufgang => "on,off", Sonnenuntergang => "on,off",
        Helligkeit => "slider,0,1,100", ABC => "on,off", Hauptfarbe => "slider,0,1,24", Minutenfarbe => "slider,0,1,24",
        Hauptfarbwechsel => "select,0,1,2,3", Minutenfarbwechsel => "select,0,1,2,3,4",
        HintergrundfarbenModus => "select,0,1,2", HintergrundfarbeHex => "colorpicker,RGB",
        Transition => "select,normal,farbenmeer,hoch,runter,links,rechts,linksunten,rechtsunten,mitte,fade,matrix,spiralelinks,spiralerechts,zeilenweise,regenbogen,mittelinksherum,quadrate,kreise,snake,alle_nacheinander,zufall",
        NachtAus => "time", TagEin => "time", EsIst => "on,off",
        timeserver => "textField", systemname => "textField", OpenWeatherApiKey => "textField",
        OpenWeatherStadt => "textField", StandortHoehe => "textField", Latitude => "textField",
        Longitude => "textField", UhrzeitDatumSetzen => "textField", SpieleHighscoresLoeschen => "select,1"
    );
    my $setting_set_list = join(" ", map {
        $_->[0] . (exists($setting_widgets{$_->[0]}) ? ":" . $setting_widgets{$_->[0]} : "")
    } @setting_choices);
    my %setting_key_lookup = map { $_->[1] => $_->[1] } @setting_choices;
    $setting_key_lookup{$_->[0]} = $_->[1] for @setting_choices;
    my $animations = AttrVal($name, "animations", "ALARM,AUGE,BALLSPIRALE,BAUM,ERDE,FEUERWERK,GAME_OVER,HERZ,HERZ2,HERZ3,HERZ4,KERZE,MUELL_BLAU,MUELL_BRAUN,MUELL_BRAUN_SCHWARZ,MUELL_GELB,PACMAN,PROST,SPIRALE,SUNRISE,SUNSET,TELEFON,TESTBILD,VENTILATOR,WETTER_01D,WETTER_01NA,WETTER_01NB,WETTER_02D,WETTER_02NA,WETTER_02NB,WETTER_03,WETTER_04,WETTER_09,WETTER_10D,WETTER_10NA,WETTER_10NB,WETTER_11,WETTER_12,WETTER_13,WETTER_50,WINTER,Z0000,Z0800,Z0900,Z1000,Z1100,Z1200,Z1300,Z1400,Z1500,Z1600,Z1700,Z1800,Z1900,Z2000,Z2100,Z2200");
    my %animation_options;
    my @animation_names;
    for my $animation (split(/,/, $animations)) {
        $animation =~ s/^\s+|\s+$//g;
        if ($animation ne "") {
            $animation = uc($animation);
            push @animation_names, $animation;
            $animation_options{$animation} = 1;
        }
    }
    $animation_options{KEINE} = 1;
    my @lauftext_names = Wortuhr_PresetNames($hash, "lauftext_presets");
    my @nachricht_names = Wortuhr_PresetNames($hash, "nachricht_presets");
    my @event_names = Wortuhr_PresetNames($hash, "event_presets");
    my @audio_names = Wortuhr_PresetNames($hash, "audio_presets");
    my @audio_file_names = Wortuhr_AudioFileNames($hash);
    my @audio_options = @audio_names ? @audio_names : qw(OK Magisch Weihnachten Geburtstag Neujahr);
    push @audio_options, @audio_file_names;
    my $preset_defaults = " LauftextPreset:" . (@lauftext_names ? join(",", @lauftext_names) : "GutenMorgen,KeinePresetdefiniert") .
                          " NachrichtPreset:" . (@nachricht_names ? join(",", @nachricht_names) : "Paket,Alarm,Auge,AlarmAuge,AugeAlarm,KeinePresetdefiniert") .
                          " EventPreset:" . (@event_names ? join(",", @event_names) : "Neujahr,Weihnachten,Geburtstag") .
                          " Animation:" . $animations .
                          " AudioPreset:" . join(",", @audio_options);
    my $set_list = "Muell_erledigt:noArg Kalender_Update:noArg testReminder:noArg TransitionTest:noArg " .
                   "current_mode:select," . join(",", @mode_numbers) . " " .
                   "Nachricht Event Einstellung " . $setting_set_list . " " .
                   $preset_defaults . " " .
                   "reboot:noArg WifiReset:noArg MP3Reset:noArg";

    return "Fehler: IP fehlt" if ($ip eq "");

    my %setting_alias = map { $_->[0] => $_->[1] } @setting_choices;

    if ($cmd =~ /^(Muell_erledigt|done)$/i) {
        $hash->{helper}{done_day} = strftime("%Y%m%d", localtime());
        readingsBeginUpdate($hash);
        readingsBulkUpdate($hash, "reminder_status", "erledigt");
        readingsBulkUpdate($hash, "next_reminder_time", "quittiert");
        readingsEndUpdate($hash, 1);
        Wortuhr_SendRequest($ip, "control", [[mode => 0], [sound => 0]]);
    }
    elsif ($cmd eq "Nachricht") {
        my %params = (buzzer => 0, color => 1, audio => 0);
        my ($use_event, $buzzer_set) = (0, 0);
        if (@args >= 3 && $animation_options{uc($args[0])} && $animation_options{uc($args[-1])}) {
            my $preani = uc(shift @args);
            my $postani = uc(pop @args);
            $params{text} = join(" ", @args);
            $params{preani} = $preani;
            $params{postani} = $postani;
            $use_event = 1;
        }
        elsif (@args >= 2 && $args[0] =~ /^(?:text|buzzer|color|audio|preani|postani)$/) {
            return "Nachricht erwartet Parameter/Wert-Paare" if (@args % 2);
            while (@args) {
                my ($key, $value) = splice(@args, 0, 2);
                return "Unbekannter Nachrichten-Parameter $key" if ($key !~ /^(?:text|buzzer|color|audio|preani|postani)$/);
                $value = lc($value) eq "on" ? 1 : 0 if ($key eq "buzzer" && $value =~ /^(?:on|off)$/i);
                $params{$key} = $value;
                $use_event = 1 if ($key =~ /^(?:audio|preani|postani)$/);
                $buzzer_set = 1 if ($key eq "buzzer");
            }
        } else {
            $params{text} = $val;
        }
        return "Text fehlt" if (!defined($params{text}) || $params{text} eq "");
        if ($use_event) {
            return "buzzer kann nicht mit Animationen verwendet werden; nutze audio" if ($buzzer_set);
            Wortuhr_SendRequest($ip, "setEvent", [
                [text => $params{text}], [color => $params{color}], [audio => $params{audio}],
                [preani => ($params{preani} // "")], [postani => ($params{postani} // "")]
            ]);
        } else {
            Wortuhr_SendRequest($ip, "showText", [map { [$_ => $params{$_}] } qw(buzzer color text)]);
        }
    }
    elsif ($cmd eq "Event") {
        my %params = (color => 1, audio => 700, preani => "ALARM", postani => "ALARM");
        if (@args >= 2 && $args[0] =~ /^(?:text|color|audio|preani|postani)$/) {
            return "Event erwartet Parameter/Wert-Paare" if (@args % 2);
            while (@args) {
                my ($key, $value) = splice(@args, 0, 2);
                return "Unbekannter Event-Parameter $key" if ($key !~ /^(?:text|color|audio|preani|postani)$/);
                $params{$key} = $value;
            }
        } else {
            $params{text} = $val;
        }
        return "Event-Text fehlt" if (!defined($params{text}) || $params{text} eq "");
        Wortuhr_SendRequest($ip, "setEvent", [map { [$_ => $params{$_}] } qw(text color audio preani postani)]);
    }
    elsif ($cmd eq "current_mode" || $cmd eq "Modus") {
        my $mode = defined($args[0]) ? $mode_values{uc($args[0])} : undef;
        $mode = $args[0] if (!defined($mode) && defined($args[0]));
        return "Ungueltiger Modus" if (!defined($mode) || $mode !~ /^(?:[0-9]|1[0-8]|20)$/);
        return "Sound muss on/off oder 0/1 sein" if (defined($args[1]) && $args[1] !~ /^(?:[01]|on|off)$/i);
        my $sound = defined($args[1]) ? ($args[1] =~ /^(?:1|on)$/i ? 1 : 0) : 0;
        Wortuhr_SendRequest($ip, "control", [[mode => $mode], [sound => $sound]], $hash);
    }
    elsif ($cmd eq "TransitionTest") {
        Wortuhr_SendRequest($ip, "control", [[mode => 0], [sound => 0]], $hash);
    }
    elsif ($cmd =~ /^(?:Einstellungen|Einstellung)$/) {
        my @setting_args = map { split(/,/, $_, -1) } @args;
        return "Einstellung erwartet Name/Wert-Paare" if (!@setting_args || @setting_args % 2);
        my @params;
        my %boolean_keys = map { $_ => 1 } qw(a1 a2 hb srand wsl sg vh24 mc sunr suns ab ii);
        while (@setting_args) {
            my ($name, $value) = splice(@setting_args, 0, 2);
            return "Unbekannte Einstellung $name" if (!exists $setting_key_lookup{$name});
            my $key = $setting_key_lookup{$name};
            if ($key eq "tr") {
                my $transition = $transition_values{uc($value)};
                return "$name erwartet einen bekannten Transition-Effekt" if (!defined($transition));
                $value = $transition;
            }
            if ($key eq "sprech") {
                return "$name erwartet Hans oder Vicki" if ($value !~ /^(?:Hans|Vicki)$/i);
                $value = $value =~ /^Vicki$/i ? 1 : 0;
            }
            elsif ($key eq "amct") {
                return "AutoModusTimer muss mindestens 2 Minuten betragen" if ($value !~ /^\d+$/ || $value < 2);
                push @params, [mc => 1];
            }
            elsif ($key =~ /^a[12]w([1-7])$/) {
                my $weekday_value = 1 << $1;
                return "$name erwartet on/off" if ($value !~ /^(?:on|off|0|1|$weekday_value)$/i);
                $value = $value =~ /^(?:on|1)$/i ? $weekday_value : $value =~ /^off$/i ? 0 : $value;
            }
            elsif ($key =~ /^a[12]t$/ || $key eq "no" || $key eq "do") {
                return "$name erwartet eine Uhrzeit im Format HH:MM" if ($value !~ /^(?:[01]\d|2[0-3]):[0-5]\d$/);
            }
            $value = lc($value) eq "on" ? 1 : 0 if ($boolean_keys{$key} && $value =~ /^(?:on|off)$/i);
            push @params, [$key => $value];
        }
        Wortuhr_SendRequest($ip, "commitSettings", \@params, $hash);
    }
    elsif (exists $setting_alias{$cmd}) {
        my $key = $setting_alias{$cmd};
        return "$cmd erwartet einen Wert" if (!defined($args[0]) || $args[0] eq "");
        my %boolean_keys = map { $_ => 1 } qw(a1 a2 hb srand wsl sg vh24 mc sunr suns ab ii);
        my @params;
        if ($key eq "amct") {
            return "$cmd muss mindestens 2 Minuten betragen" if ($args[0] !~ /^\d+$/ || $args[0] < 2);
            @params = ([mc => 1], [amct => $args[0]]);
        }
        elsif ($key eq "tr") {
            my $transition = $transition_values{uc($args[0])};
            return "$cmd erwartet einen bekannten Transition-Effekt" if (!defined($transition));
            @params = ([tr => $transition]);
        }
        elsif ($key =~ /^a[12]w([1-7])$/) {
            my $weekday_value = 1 << $1;
            return "$cmd erwartet on/off" if ($args[0] !~ /^(?:on|off|0|1|$weekday_value)$/i);
            my $value = $args[0] =~ /^(?:on|1)$/i ? $weekday_value : $args[0] =~ /^off$/i ? 0 : $args[0];
            @params = ([$key => $value]);
        }
        else {
            if ($boolean_keys{$key}) {
                return "$cmd erwartet on/off oder 0/1" if ($args[0] !~ /^(?:[01]|on|off)$/i);
            }
            elsif ($key eq "sprech") {
                return "$cmd erwartet Hans oder Vicki" if ($args[0] !~ /^(?:Hans|Vicki)$/i);
            }
            elsif ($key =~ /^a[12]t$/ || $key eq "no" || $key eq "do") {
                return "$cmd erwartet eine Uhrzeit im Format HH:MM" if ($args[0] !~ /^(?:[01]\d|2[0-3]):[0-5]\d$/);
            }
            my $value = $key eq "sprech" ? ($args[0] =~ /^Vicki$/i ? 1 : 0)
                      : $boolean_keys{$key} ? ($args[0] =~ /^(?:1|on)$/i ? 1 : 0)
                      : $args[0];
            @params = ([$key => $value]);
        }
        Wortuhr_SendRequest($ip, "commitSettings", \@params, $hash);
        readingsSingleUpdate($hash, "brightness", $args[0], 1) if ($key eq "br");
    }
    elsif ($cmd =~ /^(Kalender_Update|updateCalendar)$/i) { Wortuhr_FetchCalendar($hash); }
    elsif ($cmd =~ /^(testReminder)$/i) { Wortuhr_CheckReminder($hash, 1); }
    elsif ($cmd eq "reboot") { Wortuhr_SendRequest($ip, "reboot", []); }
    elsif ($cmd eq "WifiReset") { Wortuhr_SendRequest($ip, "wifireset", []); }
    elsif ($cmd eq "MP3Reset") { Wortuhr_SendRequest($ip, "mp3reset", []); }
    elsif ($cmd eq "LauftextPreset") {
        my %defaults = (
            GutenMorgen => "Guten Morgen|1|0",
            KeinePresetdefiniert => "Bitte Presets konfigurieren|1|0"
        );
        my $preset = Wortuhr_PresetValue($hash, "lauftext_presets", $args[0] // "") // $defaults{$args[0] // ""};
        return "Unbekannter Lauftext-Preset" if (!defined($preset));
        my ($text, $color, $buzzer) = split(/\|/, $preset, 3);
        Wortuhr_SendRequest($ip, "showText", [[color => ($color // 1)], [buzzer => ($buzzer // 0)], [text => ($text // "")]]);
    }
    elsif ($cmd eq "NachrichtPreset") {
        my %defaults = (
            Paket => "Paket ist da|2|0||HERZ",
            Alarm => "Alarm|1|0|ALARM|ALARM",
            Auge => "Auge|1|0|AUGE|AUGE",
            AlarmAuge => "Alarm dann Auge|1|0|ALARM|AUGE",
            AugeAlarm => "Auge dann Alarm|1|0|AUGE|ALARM",
            KeinePresetdefiniert => "Bitte Presets konfigurieren|1|0||"
        );
        my $preset = Wortuhr_PresetValue($hash, "nachricht_presets", $args[0] // "") // $defaults{$args[0] // ""};
        return "Unbekannter Nachrichten-Preset" if (!defined($preset));
        my ($text, $color, $audio, $preani, $postani) = split(/\|/, $preset, 5);
        Wortuhr_SendRequest($ip, "setEvent", [[text => $text], [color => ($color // 1)], [audio => ($audio // 0)], [preani => ($preani // "")], [postani => ($postani // "")]]);
    }
    elsif ($cmd eq "EventPreset") {
        my %defaults = (
            Neujahr => "Happy New Year!|5|733|FEUERWERK|FEUERWERK",
            Weihnachten => "Frohe Weihnachten!|1|719|KERZE|WINTER",
            Geburtstag => "Alles Gute zum Geburtstag|9|720|HERZ|HERZ"
        );
        my $preset = Wortuhr_PresetValue($hash, "event_presets", $args[0] // "") // $defaults{$args[0] // ""};
        return "Unbekannter Event-Preset" if (!defined($preset));
        my ($text, $color, $audio, $preani, $postani) = split(/\|/, $preset, 5);
        Wortuhr_SendRequest($ip, "setEvent", [[text => $text], [color => ($color // 1)], [audio => ($audio // 700)], [preani => ($preani // "ALARM")], [postani => ($postani // "ALARM")]]);
    }
    elsif ($cmd eq "Animation") {
        my $animation = uc(join("", @args));
        return "Keine Animation ausgewaehlt" if ($animation eq "");
        if ($animation =~ /^\d+$/) {
            my $animation_index = int($animation);
            $animation = $animation_names[$animation_index - 1] // "";
        }
        return "Unbekannte Animation" if (!$animation_options{$animation});
        readingsSingleUpdate($hash, "animation_status", "starte $animation", 1);
        HttpUtils_NonblockingGet({
            url => "http://$ip/myaniselect?value=" . Wortuhr_UrlEncode($animation),
            method => "POST",
            timeout => 10,
            callback => sub {
                my ($request, $err, $data) = @_;
                my $status = $err ? "Fehler: $err" : ($data =~ /^OK\b/ ? "gestartet" : "Fehler: $data");
                readingsSingleUpdate($hash, "animation_status", "$animation: $status", 1);
            }
        });
    }
    elsif ($cmd eq "AudioPreset") {
        my %defaults = (
            OK => "700|100", Magisch => "701|100", Weihnachten => "719|100",
            Geburtstag => "720|100", Neujahr => "733|100"
        );
        my $wanted = $args[0] // "";
        my $preset = Wortuhr_PresetValue($hash, "audio_presets", $wanted) // $defaults{$wanted};
        if (!defined($preset) && $wanted =~ /^([0-9]{4})_/ ) {
            $preset = $1 . "|100";
        }
        if (!defined($preset) && $wanted =~ /^([0-9]+)$/) {
            $preset = $wanted . "|100";
        }
        return "Unbekannter Audio-Preset" if (!defined($preset));
        my ($soundfile, $volume) = split(/\|/, $preset, 2);
        Wortuhr_SendRequest($ip, "PlayAudio", [[soundfile => $soundfile], [volume => ($volume // 100)]]);
    }
    else { return "Unknown argument $cmd, choose one of $set_list"; }
    return undef;
}

sub Wortuhr_Get($@) {
    my ($hash, @a) = @_;
    my ($name, $cmd) = @a;
    my $ip = AttrVal($name, "ip", "");
    return "Fehler: IP fehlt" if ($ip eq "");
    if ($cmd eq "status") {
        Wortuhr_RequestApi($hash, "wifi,time,system,ldr,audio,bme280,sun,event_mode");
        return undef;
    }
    if ($cmd eq "settings") {
        Wortuhr_RequestApi($hash, "settings");
        return undef;
    }
    if ($cmd eq "all") {
        Wortuhr_RequestApi($hash, "");
        return undef;
    }
    return "Unknown argument $cmd, choose one of status:noArg settings:noArg all:noArg";
}

sub Wortuhr_UrlEncode($) {
    my ($value) = @_;
    $value = encode_utf8($value // "");
    $value =~ s/([^A-Za-z0-9_.~-])/sprintf("%%%02X", ord($1))/ge;
    return $value;
}

sub Wortuhr_Poll($) {
    my ($hash) = @_;
    my $name = $hash->{NAME};
    my $ip = AttrVal($name, "ip", "");
    if($ip ne "") {
        Wortuhr_RequestApi($hash, "");
    }
    InternalTimer(gettimeofday() + AttrVal($name, "interval_api", 60), "Wortuhr_Poll", $hash, 0);
}

sub Wortuhr_FetchCalendar($) {
    my ($hash) = @_;
    my $name = $hash->{NAME};
    my $cal_device = $main::defs{"myCalView"};
    return if (!$cal_device);
    my $readings = $cal_device->{READINGS};
    
    readingsBeginUpdate($hash);
    my $today_str = strftime("%Y%m%d", localtime());
    my $count = 0;
    my $next_info = "Keine Termine";

    if(($hash->{helper}{done_day} // "") ne $today_str) {
        delete $hash->{helper}{done_day};
        readingsBulkUpdate($hash, "reminder_status", "offen") if(ReadingsVal($name,"reminder_status","") eq "erledigt");
    }

    foreach my $r (sort keys %{$readings}) {
        if ($r =~ /^(\d{4})\.(\d{2})\.(\d{2})-00:00$/) {
            my ($y, $m, $d) = ($1, $2, $3);
            my $event = $readings->{$r}{VAL};
            $count++;
            last if ($count > AttrVal($name, "cal_count", 3));
            my $diff = int((timelocal(0,0,0,$d,$m-1,$y-1900) - timelocal(0,0,0,(localtime)[3,4,5])) / 86400);
            readingsBulkUpdate($hash, "cal_".$count."_event", $event);
            readingsBulkUpdate($hash, "cal_".$count."_days", $diff);
            if($count == 1) { $next_info = "$event (" . ($diff==0?"heute":$diff==1?"morgen":"in $diff Tagen") . ")"; }
        }
    }
    readingsBulkUpdate($hash, "next_event_info", $next_info);
    readingsBulkUpdate($hash, "calLastUpdate", strftime("%Y-%m-%d %H:%M:%S", localtime()));
    readingsEndUpdate($hash, 1);
    Wortuhr_CheckReminder($hash, 0);
    InternalTimer(gettimeofday() + AttrVal($name, "interval_cal", 3600), "Wortuhr_FetchCalendar", $hash, 0);
}

sub Wortuhr_CheckReminder($$) {
    my ($hash, $force) = @_;
    my $name = $hash->{NAME};
    my $now = time();
    my $today = strftime("%Y%m%d", localtime());
    my $status = ReadingsVal($name, "reminder_status", "offen");
    
    if (!$force && ($status eq "erledigt" || ($hash->{helper}{done_day} // "") eq $today)) { return; }

    my $startH = AttrVal($name, "reminder_time_start", 9);
    my $intM = AttrVal($name, "reminder_interval", 60);
    my $last = $hash->{helper}{lastReminderTime} // 0;
    my $nextT = $last + ($intM * 60);

    # Info-Readings berechnen
    readingsBeginUpdate($hash);
    readingsBulkUpdate($hash, "next_reminder_check", strftime("%H:%M:%S", localtime($now + 60))); # N�chster Check-Zyklus
    
    my $event = ReadingsVal($name, "cal_1_event", "");
    my $days = ReadingsVal($name, "cal_1_days", 99);
    my $config = "";
    if ($event =~ /Gelb|Wertstoff/i) { $config = AttrVal($name, "muell_gelb_config", ""); }
    elsif ($event =~ /Bio/i)         { $config = AttrVal($name, "muell_bio_config", ""); }
    elsif ($event =~ /Rest/i)        { $config = AttrVal($name, "muell_rest_config", ""); }
    elsif ($event =~ /Papier/i)      { $config = AttrVal($name, "muell_papier_config", ""); }

    if ($config && $days <= 1) {
        my ($ani) = split(",", $config);
        readingsBulkUpdate($hash, "next_reminder_payload", ($days==0?"Heute":"Morgen") . ": $event | Ani: $ani");
        readingsBulkUpdate($hash, "next_reminder_time", ($now < $nextT) ? strftime("%H:%M", localtime($nextT)) : "jetzt");
    }
    readingsEndUpdate($hash, 1);

    # Sende-Logik
    if ($force || ($now >= $nextT && strftime("%H", localtime()) >= $startH)) {
        if ($config && ($days <= 1 || $force)) {
            my ($ani, $audio, $color) = split(",", $config);
            my $txt = ($days == 0 ? "Heute:+" : "Morgen:+") . $event;
            $txt =~ s/ /+/g;
            $hash->{helper}{lastReminderTime} = $now;
            readingsBeginUpdate($hash);
            readingsBulkUpdate($hash, "last_reminder_sent", strftime("%H:%M:%S", localtime()));
            readingsBulkUpdate($hash, "reminder_status", "offen");
            readingsEndUpdate($hash, 1);
            HttpUtils_NonblockingGet({ url => "http://".AttrVal($name,"ip","")."/setEvent?text=$txt&color=$color&audio=$audio&preani=$ani&postani=$ani" });
        }
    }
}

sub Wortuhr_ProcessApiData($$$) {
    my ($hash, $err, $data) = @_;
    my $name = $hash->{NAME};
    readingsSingleUpdate($hash, "state", $err ? "offline" : "online", 1);
    return if ($err || !$data);
    my $decoded = eval { decode_json($data) };
    return if (!$decoded);

    readingsBeginUpdate($hash);
    readingsBulkUpdate($hash, "temperature", $decoded->{bme280}{temperature} // "-");
    readingsBulkUpdate($hash, "humidity", $decoded->{bme280}{humidity} // "-");
    readingsBulkUpdate($hash, "pressure", $decoded->{bme280}{pressure_rel} // $decoded->{bme280}{pressure} // "-");
    readingsBulkUpdate($hash, "wifi_rssi", $decoded->{wifi}{rssi} // "-");
    readingsBulkUpdate($hash, "wifi_ssid", $decoded->{wifi}{ssid} // "-");
    readingsBulkUpdate($hash, "wifi_bssid", $decoded->{wifi}{bssid} // "-");
    readingsBulkUpdate($hash, "ip_address", $decoded->{wifi}{ip} // "-");
    readingsBulkUpdate($hash, "systemname", $decoded->{wifi}{systemname} // "-");
    readingsBulkUpdate($hash, "timeserver", $decoded->{time}{timeserver} // "-");
    readingsBulkUpdate($hash, "ntp_error_count", $decoded->{time}{"ntp-error"} // "-");
    readingsBulkUpdate($hash, "free_heap", $decoded->{system}{freeheap} // "-");
    readingsBulkUpdate($hash, "cpu_frequency", $decoded->{system}{cpufreq} // "-");
    readingsBulkUpdate($hash, "speaker", $decoded->{audio}{speaker} // "-");
    readingsBulkUpdate($hash, "volume", $decoded->{audio}{volume} // "-");
    readingsBulkUpdate($hash, "ldr_brightness", $decoded->{ldr}{brightness} // "-");
    readingsBulkUpdate($hash, "ldr_value", $decoded->{ldr}{ldrvalue} // "-");
    readingsBulkUpdate($hash, "moonphase", $decoded->{time}{moonphase} // "-");
    readingsBulkUpdate($hash, "current_mode", $decoded->{event_mode}{currentmode} // "-");
    readingsBulkUpdate($hash, "event_timer", $decoded->{event_mode}{eventtimer} // "-");
    readingsBulkUpdate($hash, "auto_mode_timer", $decoded->{event_mode}{automodetimer} // "-");
    readingsBulkUpdate($hash, "weather_temperature", $decoded->{openweather}{temperature} // "-");
    readingsBulkUpdate($hash, "weather_humidity", $decoded->{openweather}{humidity} // "-");
    readingsBulkUpdate($hash, "weather_wind", $decoded->{openweather}{windspeed} // "-");
    readingsBulkUpdate($hash, "weather_icon", $decoded->{openweather}{weathericon1} // "-");

    if (exists $decoded->{settings}) {
        my $s = $decoded->{settings};
        for my $key (qw(systemname brightness use_abc main_color main_color_change corner_color corner_color_change transition mode_change auto_mode_change it_is alarm1 alarm1_time alarm1_weekdays alarm2 alarm2_time alarm2_weekdays night_off day_on hour_beep volume speaker randomsound weekendlater 12_24 ntphost bg_color enable_bg_color openweather_location openweather_height latitude longitude singlegong ani_sunrise ani_sunset)) {
            readingsBulkUpdate($hash, "setting_".$key, $s->{$key}) if (exists $s->{$key});
        }
        for my $i (0..6) {
            readingsBulkUpdate($hash, "setting_weekday_sound_".$i, $s->{weekday_sound}[$i]) if (exists $s->{weekday_sound} && exists $s->{weekday_sound}[$i]);
        }
    }

    my $mode = $decoded->{event_mode}{currentmode};
    readingsBulkUpdate($hash, "version", $decoded->{version} // "-");
    if ($decoded->{sun}{sunrise}) { readingsBulkUpdate($hash, "sunrise", strftime("%H:%M", localtime($decoded->{sun}{sunrise}))); }
    if ($decoded->{sun}{sunset}) { readingsBulkUpdate($hash, "sunset", strftime("%H:%M", localtime($decoded->{sun}{sunset}))); }
    readingsBulkUpdate($hash, "last_api_update", strftime("%Y-%m-%d %H:%M:%S", localtime()));
    readingsEndUpdate($hash, 1);
    readingsDelete($hash, $_) for qw(Lautstaerke Modus Sprecher Systemname TimerMinuten Zeitserver last_set_status);
}

sub Wortuhr_RequestApi($$) {
    my ($hash, $group) = @_;
    my $ip = AttrVal($hash->{NAME}, "ip", "");
    my $url = "http://$ip/apidata" . ($group ne "" ? "?group=" . Wortuhr_UrlEncode($group) : "");
    HttpUtils_NonblockingGet({
        url => $url,
        timeout => 10,
        callback => sub {
            my ($p, $err, $data) = @_;
            Wortuhr_ProcessApiData($hash, $err, $data);
        }
    });
}

sub Wortuhr_AudioFileNames($) {
    my ($hash) = @_;
    my @names;
    my $name = $hash->{NAME};
    my $configured = AttrVal($name, "audio_sounds_dir", "");
    my @dirs;
    push @dirs, $configured if ($configured ne "");

    if ($INC{"98_Wortuhr.pm"}) {
        my $module_dir = $INC{"98_Wortuhr.pm"};
        $module_dir =~ s{[\\/][^\\/]+$}{};
        push @dirs, "$module_dir/../Sounds/mp3";
    }

    for my $dir (@dirs) {
        next if ($dir eq "" || !-d $dir);
        for my $file (sort glob("$dir/*.mp3")) {
            my ($base) = $file =~ m{[\\/]([^\\/]+)$};
            next if (!$base);
            $base =~ s/\.mp3$//i;
            $base =~ s/[^A-Za-z0-9]+/_/g;
            $base =~ s/^_+|_+$//g;
            push @names, $base if ($base ne "");
        }
        last if (@names);
    }
    return @names;
}

sub Wortuhr_PresetNames($$) {
    my ($hash, $attr) = @_;
    my $defaults = AttrVal($hash->{NAME}, $attr, "");
    my @names;
    for my $entry (split(/;/, $defaults)) {
        $entry =~ s/^\s+|\s+$//g;
        my ($name) = split(/=/, $entry, 2);
        push @names, $name if ($name ne "");
    }
    return @names;
}

sub Wortuhr_PresetValue($$$) {
    my ($hash, $attr, $wanted) = @_;
    my $defaults = AttrVal($hash->{NAME}, $attr, "");
    for my $entry (split(/;/, $defaults)) {
        my ($name, $value) = split(/=/, $entry, 2);
        $name =~ s/^\s+|\s+$//g;
        $value =~ s/^\s+|\s+$//g;
        return $value if ($name eq $wanted);
    }
    return undef;
}

sub Wortuhr_UpdateSettingReadings($$$) {
    my ($hash, $key, $value) = @_;
    return if (!defined($key));

    my %reading_map = (
        sysname => "systemname", br => "brightness", ab => "use_abc",
        co => "main_color", cc => "main_color_change", cco => "corner_color",
        ccc => "corner_color_change", tr => "transition", mc => "mode_change",
        amct => "auto_mode_change", ii => "it_is", a1 => "alarm1", a1t => "alarm1_time",
        a2 => "alarm2", a2t => "alarm2_time", no => "night_off", do => "day_on",
        hb => "hour_beep", vol => "volume", sprech => "speaker", srand => "randomsound",
        wsl => "weekendlater", vh24 => "12_24", ntphost => "ntphost",
        bgce => "enable_bg_color", bgc => "bg_color", owloc => "openweather_location",
        hoehe => "openweather_height", latitude => "latitude", longitude => "longitude",
        sg => "singlegong", sunr => "ani_sunrise", suns => "ani_sunset", owkey => "openweather_api_key"
    );

    readingsBeginUpdate($hash);
    if (exists $reading_map{$key}) {
        my $reading_value = $value;
        if ($key eq "sprech") {
            $reading_value = $value == 1 ? "Vicki" : "Hans";
            readingsBulkUpdate($hash, "speaker", $reading_value);
        }
        elsif ($key =~ /^a[12]w([1-7])$/) {
            my $alarm = $key =~ /^a1/ ? "alarm1_weekdays" : "alarm2_weekdays";
            my $weekday_bit = 1 << $1;
            my $old = ReadingsVal($hash->{NAME}, "setting_".$alarm, 0);
            $reading_value = $value =~ /^(?:on|1)$/i ? ($old | $weekday_bit) : ($old & ~$weekday_bit);
            readingsBulkUpdate($hash, "setting_".$alarm, $reading_value);
            return readingsEndUpdate($hash, 1);
        }
        elsif ($key =~ /^wsf([0-6])$/) {
            readingsBulkUpdate($hash, "setting_weekday_sound_".$1, $value);
        }

        if ($key =~ /^(?:a1|a2|hb|srand|wsl|sg|vh24|mc|sunr|suns|ab|ii)$/) {
            $reading_value = $value =~ /^(?:1|on)$/i ? 1 : 0;
        }
        readingsBulkUpdate($hash, "setting_".$reading_map{$key}, $reading_value);

        readingsBulkUpdate($hash, "brightness", $value) if ($key eq "br");
        if ($key eq "vol") {
            readingsBulkUpdate($hash, "volume", $value);
            readingsBulkUpdate($hash, "Lautstaerke", $value);
        }
    }
    readingsEndUpdate($hash, 1);
}

sub Wortuhr_UpdateSettingsFromParams($$) {
    my ($hash, $params) = @_;
    for my $param (@$params) {
        Wortuhr_UpdateSettingReadings($hash, $param->[0], $param->[1]);
    }
}

1;

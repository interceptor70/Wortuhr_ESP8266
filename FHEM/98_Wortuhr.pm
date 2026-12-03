##############################################################################
# FHEM Modul für WLAN-Wortuhr - Version 2.1
# Features: BME280, LDR, CALVIEW, Müll-Reminder mit erweiterten Info-Readings
##############################################################################
package main;

use strict;
use warnings;
use JSON;
use Time::HiRes qw(gettimeofday);
use Time::Local;
use POSIX qw(strftime);
use Encode qw(decode_utf8);

our $readingFnAttributes;

sub Wortuhr_Initialize($) {
    my ($hash) = @_;
    $hash->{DefFn}    = "Wortuhr_Define";
    $hash->{SetFn}    = "Wortuhr_Set";
    $hash->{AttrList} = "ip " .
                        "baikal_url baikal_user baikal_password " .
                        "interval_api interval_cal cal_count " .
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

sub Wortuhr_Set($@) {
    my ($hash, @a) = @_;
    my ($name, $cmd, @args) = @a;
    my $val = join(" ", @args);
    my $ip = AttrVal($name, "ip", "");
    my $set_list = "Muell_erledigt:noArg Kalender_Update:noArg testReminder:noArg " .
                   "Modus:0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,20 " .
                   "Lauftext Helligkeit:slider,0,1,100 reboot:noArg";

    return "Fehler: IP fehlt" if ($ip eq "");

    if ($cmd =~ /^(Muell_erledigt|done)$/i) {
        $hash->{helper}{done_day} = strftime("%Y%m%d", localtime());
        readingsBeginUpdate($hash);
        readingsBulkUpdate($hash, "reminder_status", "erledigt");
        readingsBulkUpdate($hash, "next_reminder_time", "quittiert");
        readingsEndUpdate($hash, 1);
        HttpUtils_NonblockingGet({ url=>"http://$ip/control?mode=0&sound=0" });
    }
    elsif ($cmd eq "Helligkeit") {
        my $raw = int($val * 2.55);
        HttpUtils_NonblockingGet({ url=>"http://$ip/commitSettings?br=$raw" });
        readingsSingleUpdate($hash, "brightness", $val, 1);
    }
    elsif ($cmd eq "Lauftext") {
        $val =~ s/ /+/g;
        HttpUtils_NonblockingGet({ url=>"http://$ip/showText?color=1&buzzer=0&text=$val" });
    }
    elsif ($cmd =~ /^(Kalender_Update|updateCalendar)$/i) { Wortuhr_FetchCalendar($hash); }
    elsif ($cmd =~ /^(testReminder)$/i) { Wortuhr_CheckReminder($hash, 1); }
    elsif ($cmd eq "reboot") { HttpUtils_NonblockingGet({ url=>"http://$ip/reboot" }); }
    else { return "Unknown argument $cmd, choose one of $set_list"; }
    return undef;
}

sub Wortuhr_Poll($) {
    my ($hash) = @_;
    my $name = $hash->{NAME};
    my $ip = AttrVal($name, "ip", "");
    if($ip ne "") {
        HttpUtils_NonblockingGet({
            url => "http://$ip/apidata",
            timeout => 10,
            callback => sub {
                my ($p, $err, $data) = @_;
                readingsSingleUpdate($hash, "state", $err ? "offline" : "online", 1);
                if(!$err && $data) {
                    my $decoded = eval { decode_json($data) };
                    if($decoded) {
                        readingsBeginUpdate($hash);
                        readingsBulkUpdate($hash, "temperature", $decoded->{bme280}{temperature} // "-");
                        readingsBulkUpdate($hash, "humidity", $decoded->{bme280}{humidity} // "-");
                        readingsBulkUpdate($hash, "pressure", $decoded->{bme280}{pressure_rel} // $decoded->{bme280}{pressure});
                        readingsBulkUpdate($hash, "wifi_rssi", $decoded->{wifi}{rssi} // "-");
                        readingsBulkUpdate($hash, "version", $decoded->{version} // "-");
                        readingsBulkUpdate($hash, "moonphase", $decoded->{time}{moonphase} // "-");
                        if($decoded->{sun}{sunrise}) { readingsBulkUpdate($hash, "sunrise", strftime("%H:%M", localtime($decoded->{sun}{sunrise}))); }
                        if($decoded->{sun}{sunset}) { readingsBulkUpdate($hash, "sunset", strftime("%H:%M", localtime($decoded->{sun}{sunset}))); }
                        readingsEndUpdate($hash, 1);
                    }
                }
            }
        });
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
    readingsBulkUpdate($hash, "next_reminder_check", strftime("%H:%M:%S", localtime($now + 60))); # Nächster Check-Zyklus
    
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

1;

# Progress

Entscheidungen, Messungen und Fallstricke für die weitere Arbeit. Aufbau, Installation und Bedienung stehen in `README.md`.

## Stand (2026-12-27)
- Branch `nspanel_sgeyer`, `main` enthält nur das Original von blakadder.
- Skript, Treiber und `nspanel_defaults.json` laufen auf dem Panel (Tasmota 15.2.0), Display geflasht mit `lui-release.tft` (Protokollversion 55).
- Das Panel heißt seit 2026-12-24 `Pan1` (vorher `nspanel`). Es ist eingebaut, der Feldtest läuft. Zugriff auf das Panel nur nach Freigabe durch den Nutzer.
- Vom Nutzer bestätigt: Thermostat und Einstellfelder in HA, Button1, Wischen vom Rand, Farben und Helligkeit.
- Notbetrieb von Hand am Display mit gestoppter App und mit gestopptem Mosquitto getestet, im Log mitgelesen.
- Nach der Umbenennung geprüft: Die App bedient das Display, die Statussymbole sind richtig zugeordnet, Sollwerte aus HA kommen auf der Thermostatkarte an.

## Nächste Schritte
1. Pan1: Feldtest fortsetzen. Klickerkennung und Raumtemperatur nach Rückkehr zur Uhr sind seit 2026-12-27 korrigiert auf dem Panel. Einzel- und Doppelklick hat der Nutzer an den Rollos bestätigt, die Raumtemperatur ist im Log geprüft.
2. Pan2 (zweites NSPanel am Sofa, noch Original-Firmware) auf Tasmota umstellen. Anforderung: Der linke Taster gibt an Pan2.1 einen Impuls von 1,5 s, die Steuerung schaltet damit alle Lichter in Wohn-Essbereich und Küche aus. Pan2.2 ist nicht verdrahtet. `nspanel_custom.be` passt dort nicht unverändert, es würde ein Thermostat anlegen und Relay2 regeln. Offen ist, was das Display zeigen soll.

## Offen
- Button2 ist für eine spätere MQTT-Nachricht reserviert, nicht anderweitig belegen.
- Kontakte und Klemmenlage (links/rechts) der Relais mit Durchgangsprüfer am Leistungsteil prüfen.
- Messwert nach dem Einbau mit einem Thermometer vergleichen, Korrektur über `temp_offset`. Der Anstieg von 20,9 auf 22,3 °C am Tisch kam laut Nutzer vor allem von der Hand am Panel.
- Displayfehler `1A` (ungültige Variable) trat zweimal nach `entityUpd` im Notbetrieb auf, Ursache unbekannt, ohne sichtbare Folge.
- Schaltet ein Thermostat-Befehl das Relais, ist der Name in der Konsolenantwort manchmal verstümmelt. Der Befehl selbst wirkt. Vermutung: verschachteltes `tasmota.cmd()`.

## Entscheidungen

### Regelung
- Die Regelung bleibt im Berry-Skript, damit die Heizung ohne HA weiterläuft.
- `control()` liest den echten Zustand von Relay2 (`tasmota.get_power()[1]`), weil Tasmota ihn nach einem Neustart wiederherstellt (PowerOnState 3).
- Thermostat deaktiviert: Es wird auf den Frostschutz geregelt.
- Sensorausfall: Nach 15 min ohne plausiblen Wert (-10 bis 50 °C) geht die Heizung aus. Bewusst ohne Frostschutz in diesem Zustand.
- Die Mindestpause gilt auch nach einer Sollwertänderung von Hand (Entscheidung des Nutzers).
- Der Sollwert wird erst 5 s nach der letzten Änderung gespeichert.

### Relais und Taster
- Button1: Einzelklick gibt 1,5 s an Relay1 (alle Rollos hoch), Doppelklick 0,5 s (alle runter). `PulseTime1 15` begrenzt auch das Schalten aus HA.
- Ausgewertet wird der Impuls von einer Siemens Logo (I19): ab 1,0 s Impulslänge (B130) löst B131 aus, darunter B128. Die Richtung hat der Nutzer über HA geprüft, der Kommentar im Logo-Plan ("kurz: alle AUF, lang: alle ZU") ist vertauscht.
- B130 fällt erst 0,5 s nach dem Impuls ab, die Logo zieht einen früheren zweiten Impuls mit dem ersten zusammen. Deshalb sind Klicks bis 0,7 s nach dem Impuls gesperrt.
- Ein Doppelklick 3,5 s nach einem Einzelklick blieb ohne Wirkung, bei stehenden Rollos funktioniert er. Vermutung: Die Logo nimmt während der Fahrt keinen Richtungswechsel an (Blöcke B135 bis B142 nicht gesehen).
- Tasmota meldet mit `SetOption13 0` erst 0,5 s nach dem Klick `Button1#State` 10 (einfach) oder 11 (doppelt). Verworfen: zweiter Klick bricht den Impuls ab, die Länge hing dann vom Klickabstand ab.
- Gemessen: Relay1 = GPIO22, Relay2 = GPIO19.
- Namen nach der Haustechnik des Nutzers: Pan1.1 = Relay1 (Rollo zentral), Pan1.2 = Relay2 (Heizung). In Tasmota: Topic und DeviceName `Pan1`, FriendlyName1/2 `Pan1.1`/`Pan1.2`.
- HA-Entitäten: `switch.pan1_1`, `switch.pan1_2`, `climate.pan1`. HA behält beim Umbenennen in Tasmota die alten Entity-IDs der Schalter, sie müssen in HA geändert werden: `switch.pan1_pan1_2` wird `switch.pan1_1`, `switch.pan1` wird `switch.pan1_2`. Wetter: `weather.forecast_home_2`.
- Nach einer Änderung des Topics bleiben die gespeicherten MQTT-Einträge unter dem alten Namen stehen (Discovery, `SETTINGS`, `THERMOSTAT`, `LWT`) und müssen geleert werden. Topics und Entity-IDs in der `panels.yaml` der App und in Dashboards von Hand anpassen: Eine Dashboard-Karte mit der alten Entität sah aus, als käme der Sollwert nicht am Display an.

### Display
- Firmware nspanel-lovelace-ui (joBr99) mit HA als Backend. Verworfen: eigene HMI. Eine Einstellseite am Display ist wegen des Aufwands zurückgestellt.
- `nspanel_lovelace_ui.be` bleibt unverändert (GPL-3.0). Der eigene Befehl `CustomSend` ersetzt den des Treibers.
- Alle Nachrichten an das Display laufen durch `LocalUI.send()`. Dort ersetzt das Skript Zeiten und Helligkeit der App.
- Rückkehr zur Uhr und Dimmen am Panel gemessen: 5,2 s und 10,3 s bei 5 s und 10 s Einstellung.
- Das Ein/Aus-Symbol ist grün (an) oder rot (aus) und schaltet um.
- Das Display vergisst beim Verlassen der Uhr die Raumtemperatur, die App schickt sie nur jede Minute oder bei Änderung. Das Skript wiederholt deshalb bei `renderCurrentPage` die letzte Zeitnachricht.
- Die App schickt Wetter und Symbole nach jedem Seitenwechsel zweimal, das war als Neuaufbau zu sehen. `LocalUI.send()` verwirft unveränderte Wiederholungen bis zum nächsten `pageType`.

### Einstellungen
- Vorrang: in HA geänderter Wert (`_persist.json`), dann `nspanel_defaults.json`, dann der eingebaute Wert in `Settings.params`.
- Fest im Skript bleiben Rollo-Impuls, Sensor-Timeout und Wartezeit bis zum Notbetrieb.
- Messintervall höchstens 300 s wegen des Sensor-Timeouts von 900 s.

### Notbetrieb
- Antwortet das Backend nicht innerhalb von 2 s auf ein Ereignis, bedient das Skript das Display. Jedes weitere Tippen startet die 2 s neu.
- Ohne Berührung übernimmt es nach 2,5 min ohne Backend-Nachricht (geprüft jede Minute).
- Wischgesten auf der Uhr lösen nichts aus, weil das Backend sie nicht beantwortet.
- Kommt wieder ein Backend-Befehl, meldet das Skript `event,startup,55,eu`, damit das Backend das Display neu aufbaut.

## Fallstricke

### Displayfirmware
- Die Firmware dimmt die Uhr beim Anzeigen sofort. Deshalb gilt bis zum Dimmen `dimmode~79~80`. Beide Werte gleich geht nicht, dann kehrt die Karte nicht mehr von selbst zurück.
- Die Firmware färbt nur aktive Tasten, deshalb wird das Ein/Aus-Symbol immer als aktiv gesendet.
- Druck auf den linken, rechten oder oberen Rand der Karte meldet `event,buttonPress2,,button`. Wischen in der Mitte meldet die Firmware nicht.
- Displaynachrichten können abgeschnitten ankommen (`hvac_action,he`). Nur genau `heat`/`off` und Sollwerte vom Frostschutz bis 30 °C werden angenommen.
- Für die Original-Firmware ist kein funktionierender Download bekannt, das Flashen gilt als endgültig.
- Das Flashen blieb 548 Byte vor dem Ende stehen, weil der Server die Verbindung vor dem Auslesen des Puffers schloss. Abhilfe ohne Neustart: `Br nextion.flash_buff = nextion.tcp.readbytes(548)`, dann `Br nextion.write_block()`. Die Byte-Zahl an den fehlenden Rest anpassen.
- `UpdateDriverVersion` nicht benutzen, der Befehl überschreibt `autoexec.be`.

### Tasmota und Berry
- Globale Variablen, die in Klassen vorkommen, müssen oben in `nspanel_custom.be` deklariert sein, sonst lädt das Skript nicht (`undeclared`).
- `tasmota.millis()` ist int32: Eine negative Differenz bedeutet mehr als 24 Tage und zählt als abgelaufen.
- `tasmota.set_timer()` liefert nil, deshalb werden eigene Timer-IDs vergeben.
- Upload per HTTP: Nach einem Neustart zuerst `/ufsd` aufrufen, sonst scheitert `/ufsu` mit "Not enough space".
- Neue Mosquitto-Logins gelten erst nach dessen Neustart.

## Tests
- `BERRY=/pfad/zu/berry tests/run.sh` prüft das Skript mit simuliertem Tasmota. Unter Windows in Git Bash ausführen.
- Berry aus https://github.com/berry-lang/berry bauen. Vorher in `default/berry_conf.h` wie auf dem ESP32 `BE_INTGER_TYPE 0` (32 Bit) und `BE_USE_SINGLE_FLOAT 1` setzen. Benutzt wurde bisher Commit 9f6fbc9 unter Windows mit `BE_INTGER_TYPE 1`, dort ebenfalls 32 Bit.
- `run.be` deklariert die Globalen des Skripts absichtlich nicht, sonst fällt ein `undeclared` nicht auf.
- `map.has()` gibt es nur in Tasmota, `run.sh` ersetzt es in der Kopie.
- Am Panel lassen sich Ereignisse mit dem Konsolenbefehl `Br` simulieren, z. B. `Br local_ui.on_event("event,buttonPress2,screensaver,bExit,1")`.

## Alte Display-Firmware
Das letzte Skript für die Original-Firmware steht in Commit 2311ff0, die Protokollnotizen dazu in `progress.md` bis Commit 0607b64.

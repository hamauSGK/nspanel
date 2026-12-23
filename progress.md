# Progress

## Ziel
- Sonoff NSPanel (Tasmota) als Raumthermostat
- Relay2 (rechts): Fußbodenheizung, vom Thermostat gesteuert
- Relay1 (links): von Button1 (links) getriggert
- Button2 (rechts): ungenutzt, reserviert für eine spätere MQTT-Nachricht (nicht anderweitig belegen)

## Stand
- Eigene Umsetzung: `nspanel_custom.be` auf Branch `nspanel_sgeyer`. `main` enthält nur das Original von blakadder.
- Button1 löst einen Impuls von 1,5 s auf Relay1 aus (kein Umschalten), laut README so gewollt.

## Entscheidungen (2026-12-23)
- `control()` liest den echten Zustand von Relay2 (`tasmota.get_power()[1]`), weil Tasmota ihn nach einem Neustart wiederherstellt (PowerOnState 3).
- Thermostat deaktiviert: Es wird auf 10 °C Frostschutz geregelt.
- Sensorausfall: Nach 15 min ohne plausiblen Wert (-10 bis 50 °C) geht die Heizung aus. Bewusst ohne Frostschutz in diesem Zustand.
- `tasmota.millis()` ist int32: Eine negative Differenz bedeutet mehr als 24 Tage und zählt als abgelaufen.
- `tasmota.set_timer()` liefert nil, deshalb vergibt ButtonHandler eigene Timer-IDs ("btn1").
- `t_enabled` wird gespeichert, TelePeriod steht auf 60 s.

## Prüfung
- In Berry (32-Bit-int, Upstream-Quellcode) mit simuliertem Tasmota getestet: Neustart, Hysterese, Frostschutz, Sensorausfall, Überlauf, Button1.
- Test-Fallen: Upstream-Berry kennt `map.has()` nicht (Tasmota schon), und Überschreiben von `print` lässt den Interpreter abstürzen.
- Am Panel getestet (2026-12-23, Tasmota 15.2.0, ohne Netzspannungsteil): dieselben Fälle bestanden, der Neustart-Fehler war mit dem alten Skript reproduzierbar. Temperatur und Button1 dabei über den Konsolenbefehl `Br` simuliert.
- Button1 physisch gedrückt: Impuls von rund 1,5 s bestätigt.
- Relais-Pins am Panel gemessen: Relay1 = GPIO22, Relay2 = GPIO19. Button1-Impuls und Thermostat schalten jeweils nur ihren Pin.
- Widgets sind bewusst leer, das Skript löscht beim Start alle acht Plätze.
- Upload per HTTP: Nach einem Neustart zuerst `/ufsd` aufrufen, sonst scheitert `/ufsu` mit "Not enough space".

## Display-Protokoll (am Panel gemessen)
- Das Nachrichtenende kommt aus dem Längenfeld (Byte 3-4). Die Suche nach dem letzten `}` scheitert, wenn ein CRC-Byte 0x7D ist (so bei 21 °C im manuellen Modus).
- `split_55()` liefert die neueste Nachricht zuerst, daher wird die Liste rückwärts verarbeitet.
- Steht `ATCEnable:1` mit in der Nachricht, ignoriert das Display `ATCExpect0`. Beides wird getrennt gesendet.
- Auf `ATCEnable:1` antwortet das Display mit Modus und Sollwert (Echo). Nachkommastellen schneidet es ab.
- Echos werden über den Vergleich der ganzen Grade erkannt. Änderungen vom Display werden nicht zurückgesendet.
- Verworfene Hypothese: Das Echo hängt an `ATCMode:1`.
- Von Hand bestätigt: 10 Änderungen im Abstand von rund 0,6 s, alle übernommen, Endwert 21 °C.

## Offen
- Messwert nach dem Einbau mit einem Thermometer vergleichen: Der Anstieg von 20,9 auf 22,3 °C am Tisch kam laut Nutzer vor allem von der Hand am Panel. Unkritisch, später ggf. Offsetkorrektur.
- Der Auto-Modus des Displays (`ATCExpect1`) wird nicht ausgewertet.
- Schaltet ein Thermostat-Befehl das Relais, ist der Name in der Konsolenantwort manchmal verstümmelt. Der Befehl selbst wirkt. Vermutung: verschachteltes `tasmota.cmd()`.
- Kontakte und Klemmenlage (links/rechts) der Relais mit Durchgangsprüfer am Leistungsteil prüfen.

## Neue Oberfläche (Entscheidung 2026-12-23)
- Display-Firmware: nspanel-lovelace-ui (joBr99) mit Home Assistant (HA) als Backend, als App in HA installiert. Verworfen: eigene HMI.
- Hauptbildschirm: Uhrzeit, Datum, Wetter mit 4 Tagen Vorhersage, dazu Raumtemperatur und Status beider Relais.
- Raumtemperatur über `timeAdditionalTemplate` (eigene Zeile zwischen Uhr und Datum), Relais über `statusIcon1`/`statusIcon2`.
- Die Regelung bleibt im Berry-Skript, damit die Heizung ohne HA weiterläuft. HA bekommt sie per MQTT-Discovery als Climate-Entität mit 0,1er-Schritten.
- `nspanel_custom.be` spricht nicht mehr selbst mit dem Display, sondern lädt `nspanel_lovelace_ui.be` (unveränderter Treiber von joBr99, GPL-3.0). `autoexec.be` auf dem Panel bleibt unverändert.
- `UpdateDriverVersion` nicht benutzen: Der Befehl überschreibt `autoexec.be`.
- Zurück von der Thermostatkarte: Druck auf den linken, rechten oder oberen Rand meldet `event,buttonPress2,,button`, das Skript macht daraus `event,sleepReached,cardThermo`, im Notbetrieb wechselt es selbst zur Uhr. Wischen in der Mitte meldet die Firmware nicht.
- Die Mindestpause von 3 min gilt auch nach einer Sollwertänderung von Hand (Entscheidung des Nutzers).
- Der Sollwert wird erst 5 s nach der letzten Änderung gespeichert.
- Status retained auf `stat/<topic>/THERMOSTAT`.
- Stand: Display am 2026-12-23 geflasht (`lui-release.tft`, Protokollversion 55), Skript mit Notbetrieb läuft auf dem Panel. Bestanden: 0,1er-Sollwerte und Ein/Aus über MQTT, Hysterese, Mindestpause, Button1-Impuls (Temperatur und Taste per `Br` simuliert).
- Flash-Falle: Der Treiber blieb 548 Byte vor dem Ende stehen, weil der Server die Verbindung vor dem Auslesen des Puffers schloss. Abhilfe ohne Neustart: `Br nextion.flash_buff = nextion.tcp.readbytes(548)`, dann `Br nextion.write_block()`.
- Vom Nutzer bestätigt: `climate.nspanel` in HA bedienbar, Button1 physisch mit verbundenem MQTT.
- HA-Entitäten: `switch.pan1` = Relay2 (Heizung), `switch.pan1_pan1_2` = Relay1 (Rollo zentral), `weather.forecast_home_2`.
- Relay1 ist mit `PulseTime1 15` in Tasmota auf 1,5 s begrenzt und fällt deshalb auch beim Schalten aus HA von selbst ab (am Panel über MQTT getestet).
- Notbetrieb von Hand mit gestoppter App: Übernahme nach 2 s, Sollwert und Aus in Ordnung. Mit gestopptem Mosquitto ebenso, dort auch Ein über die Flamme.
- Vom Nutzer bestätigt: Wischen vom Rand mit dem Finger, Einstellfelder in HA, Farben und Helligkeit.
- Offen: Displayfehler `1A` (ungültige Variable) trat zweimal nach `entityUpd` im Notbetrieb auf, Ursache unbekannt, ohne sichtbare Folge.
- Alle Nachrichten an das Display laufen durch `LocalUI.send()`. Dort ersetzt das Skript die Werte der App (`sleepTimeout`, `sleepBrightness`, `screenBrightness` in der App sind wirkungslos): Rückkehr zur Uhr nach 5 s, Dimmen 10 s nach der letzten Eingabe, Helligkeit 5 % / 80 % (Standardwerte, am Panel gemessen: 5,2 s und 10,3 s).
  - Die Firmware dimmt die Uhr beim Anzeigen sofort. Deshalb gilt bis zum Dimmen `dimmode~79~80`. Beide Werte gleich geht nicht, dann kehrt die Karte nicht mehr von selbst zurück.
  - Das Ein/Aus-Symbol ist grün (an) oder rot (aus) und schaltet um. Die Firmware färbt nur aktive Tasten, deshalb wird es immer als aktiv gesendet.
- Einstellungen (Klasse `Settings`): Zahlenfelder in HA per MQTT-Discovery, Befehl `PanelSetting <key> <wert>`, Zustand retained auf `stat/<topic>/SETTINGS`.
  - Vorrang: in HA geänderter Wert (`_persist.json` auf dem Panel), dann `nspanel_defaults.json`, dann der eingebaute Wert in `Settings.params`. `PanelDefaults` verwirft alle Änderungen.
  - `nspanel_defaults.json` muss wie das Skript auf das Panel geladen werden. Eine Änderung der Datei wirkt nur auf Werte, die in HA nicht verstellt sind.
  - Fest im Skript bleiben Rollo-Impuls, Sensor-Timeout und Wartezeit bis zum Notbetrieb (Entscheidung). Messintervall höchstens 300 s wegen des Sensor-Timeouts von 900 s.
  - Am Panel getestet: Setzen über den Broker, Neustart, Zurücksetzen.
- Displaynachrichten können abgeschnitten ankommen (`hvac_action,he`). Nur genau `heat`/`off` und Sollwerte vom Frostschutz bis 30 °C werden angenommen.
- Notbetrieb ohne HA (Klasse `LocalUI`), am Panel mit abgeklemmtem `CustomSend` getestet:
  - Displayereignisse sind per `tasmota.add_rule("CustomRecv", ...)` lesbar (am Panel bestätigt). Der eigene `CustomSend`-Befehl ersetzt den des joBr99-Treibers.
  - `nextion` und `thermostat` müssen oben im Skript deklariert sein, sonst lädt es nicht (`undeclared`). Beim Simulieren nicht vorab deklarieren, sonst fällt das nicht auf.
  - Antwortet das Backend nicht innerhalb von 2 s auf ein Ereignis, sendet das Skript `pageType~cardThermo` und `entityUpd~...` selbst.
  - Auch ohne Berührung übernimmt es nach 2,5 min ohne Backend-Nachricht (geprüft jede Minute). Wischgesten lösen nichts aus, weil das Backend sie nicht beantwortet.
  - Kommt wieder ein Backend-Befehl, meldet das Skript `event,startup,55,eu`, damit das Backend das Display neu aufbaut.
- MQTT am Panel: verbunden mit Mosquitto auf 192.168.178.89, Topic `nspanel`. Neue Mosquitto-Logins gelten erst nach dessen Neustart.
- Für die Original-Firmware des Displays ist kein funktionierender Download bekannt, das Flashen gilt als endgültig.
- Der Abschnitt "Display-Protokoll" betrifft nur die Original-Firmware (Skript bis Commit 2311ff0).

# Progress

## Ziel
- Sonoff NSPanel (Tasmota) als Raumthermostat
- Relay2 (rechts): Fußbodenheizung, vom Thermostat gesteuert
- Relay1 (links): von Button1 (links) getriggert
- Button2 (rechts): ungenutzt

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
- Messwert nach dem Einbau mit einem Thermometer vergleichen: Am Tisch stieg er während der Tests von 20,9 auf 22,3 °C, Ursache ungeklärt (evtl. Eigenerwärmung).
- Der Auto-Modus des Displays (`ATCExpect1`) wird nicht ausgewertet.
- Schaltet ein Thermostat-Befehl das Relais, ist der Name in der Konsolenantwort manchmal verstümmelt. Der Befehl selbst wirkt. Vermutung: verschachteltes `tasmota.cmd()`.
- Kontakte und Klemmenlage (links/rechts) der Relais mit Durchgangsprüfer am Leistungsteil prüfen.

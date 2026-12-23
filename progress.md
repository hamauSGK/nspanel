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

## Offen
- Test am Gerät.
- Am Gerät zu prüfen: Das Skript sendet `ATCMode:1` (Auto), wertet aber nur `ATCExpect0` (manuell) aus.
- Widget-Platzhalter "Index 1" bis "Index 8" werden noch angezeigt.

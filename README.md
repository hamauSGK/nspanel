# NSPanel Hacking
Fork of [Blakadders](https://github.com/blakadder/nspanel) tasmota implementation for the Sonoff NSPanel.

## Blakadder Docs
Sonoff NSPanel protocol and hacking information and Tasmota Berry driver.

NSPanel protocol [manual](https://blakadder.github.io/nspanel/)

Tasmota driver [`nspanel.be`](https://github.com/blakadder/nspanel/blob/main/nspanel.be)

[Installation and configuration for Tasmota](https://templates.blakadder.com/sonoff_NSPanel.html)

## Original Blakadder Features
- NSPanel Display-Control
- Weather-Integration (wttr.in)
- Widget-Support
- Clock & Date sync
- Wifi Status
- Nextion-Commando Support

## Custom Features
Implementation in Berry-Script [`nspanel_custom.be`](https://github.com/hamauSGK/nspanel/blob/nspanel_sgeyer/nspanel_custom.be)

Buttons are detached from Relays, Relays are controlled by berry script!

### **Astable Relay on Button1 Toggle**
A press on Button1 switches ON Relay1, the relay switches OFF automatically after 1,5s (ButtonHandler). A second button press within 1,5s switches the Relay1 OFF immediately.

### **Thermostat on Relay2**
The thermostat uses the internal temperature sensor and triggers Relay2 that is connected to the underfloor heating system.
Updated on TelePeriod (each 1 minute)

#### Settings
- **Set-Temperature**: set via display oder tasmota command (default: 22°C)
- **Hysteresis**: default 0,5°C
- **frost protection**: default min. 10°C, also active while the thermostat is disabled
- **sensor failure**: heating is switched OFF after 15 min without a valid temperature (no frost protection in this state)
- **min. time between relay switches**: default 3 min

Display times and brightness, temperature offset, hysteresis, min. time, frost protection and measuring interval are adjustable in Home Assistant (device `nspanel`). The panel stores changed values. Defaults are in `nspanel_defaults.json`, upload it to the panel next to the script.

#### Commands (console)

```bash
# Solltemperatur setzen (16-30°C, Minimum 10°C Frostschutz)
ThermostatSetpoint 21.5

# Thermostat aktivieren/deaktivieren
ThermostatEnable 1    # oder ON
ThermostatEnable 0    # oder OFF

# Status abfragen
ThermostatStatus

# Einstellungen anzeigen, ändern, auf nspanel_defaults.json zurücksetzen
PanelSetting
PanelSetting dim_low 5
PanelDefaults
```
**Status-Ausgabe Beispiel:**
```json
{"current":20.5,"setpoint":22.0,"heating":true,"enabled":true}
```


```bash
# Sensor calibration
AdcGpio38
```
**Status-Ausgabe Beispiel:**
```json
 {"AdcGpio38":[11200,10000,3950,0]}
```
```bash
# Sensorkalibration Data type MF52A
# 11200: Vorwiderstand (Spannungsteiler)
# 10000: R25 = 10k
# 3950: beta-Wert 
# 0: don't care
```

## Persistency

### NSPanel
- dim (dim status)
- loc (location)
- weather_interval
- tempunit

### Thermostat
- t_setpoint
- t_enabled

## Architektur
### Klassen-Struktur

```
NSPanel (Blakadder Original)
  ├─ Display-Kommunikation
  ├─ Wetter-Updates
  └─ Widget-Verwaltung

ButtonHandler (Custom)
  └─ Toggle-Logik für Button1

Thermostat (Custom)
  ├─ Temperatur-Regelung
  ├─ Relay2-Steuerung
  └─ Display-Integration
```

### Dependency Injection (Unidirektional)

```
NSPanel
  ├→ thermostat_handler (Referenz zu Thermostat)
  └→ send() Methode

Thermostat
  └→ send_callback (Lambda zu nsp.send)

ButtonHandler
  └→ Komplett unabhängig
```

## Resources

* [NxPanel](https://community.openhab.org/t/nxpanel-replacement-firmware-for-sonoff-nspanel/132869) - custom display firmware
* [sballano/nspanel_thermostat](https://github.com/sballano/nspanel_thermostat) - custom thermostat HMI
* [joBr99/nspanel-lovelance-ui](https://github.com/joBr99/nspanel-lovelance-ui) - custom HMI with HomeAssistant Lovelance UI Design
* [marcfager/nspanel-mf](https://github.com/marcfager/nspanel-mf) - custom HMI, includes home screen with weather data and clock, media player card, control of 8 lights (easily expandable), bootup screen and disable screen for alarm
* [gijsje/ns-panel/](https://github.com/gijsje/ns-panel/) - custom HMI with esphome config
* [TyzzyT/Sonoff-NSPanel-with-ESPHome](https://github.com/TyzzyT/Sonoff-NSPanel-with-ESPHome) - example ESPHome config

### UI
 - `eu-background.xcf` - Gimp format XCF file to help you layout your custom UI.  Set as the background image in Nextion Editor then use `vis <id>,0` to hide it.  It shows the section of the screen which is hidden by the bezel in the EU version.  The alignment marks take this in to account, so the centre intersection in the image is the centre of the screen on the real device.

## To-do List
- [ ] persistency
- [ ] AdcParam1 command is deprecated for tasmota v15.2.0 -> new command: AdcGpio38, should be changed in template 
- [ ] Send MQTT message on Button2 press (e.g for "Ins Bett geh Taster")
- [ ] Home Assistant blueprint? for thermostat page 
- [ ] scheduled set temperature - Home-Assistant integration

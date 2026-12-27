# NSPanel Room Thermostat
Sonoff NSPanel (EU) with Tasmota as room thermostat for an underfloor heating system. The display runs [nspanel-lovelace-ui](https://github.com/joBr99/nspanel-lovelace-ui) by joBr99 with Home Assistant as its backend. The temperature control runs on the panel itself and keeps working without Home Assistant.

Fork of [blakadder/nspanel](https://github.com/blakadder/nspanel), see [Original Project](#original-project).

## Features
- Clock, date, weather forecast, room temperature and relay states on the main screen
- Thermostat page with setpoints in steps of 0.1°C
- Thermostat, relays and settings in Home Assistant via MQTT
- Local fallback: setpoint and on/off stay adjustable on the display if Home Assistant or the MQTT broker is down
- Button1 triggers a pulse on Relay1, 1.5 s for a single and 0.5 s for a double click

## Files

| File | Purpose | On the panel |
|---|---|---|
| `nspanel_custom.be` | Thermostat, button, settings and local fallback | yes |
| `nspanel_lovelace_ui.be` | Display driver by joBr99, unmodified | yes |
| `nspanel_defaults.json` | Default settings | yes |
| `progress.md` | Decisions, measurements and pitfalls (German) | no |
| `tests/` | Tests with a simulated Tasmota, see `progress.md` | no |
| `nspanel.be` | Original driver by blakadder for the stock display firmware, not used here | no |

## Hardware Assignment

| Part | Function |
|---|---|
| Relay1 (left, GPIO22) | Pulse output, here for the central shutter control |
| Relay2 (right, GPIO19) | Underfloor heating, controlled by the thermostat |
| Button1 (left) | Triggers the pulse on Relay1 |
| Button2 (right) | Unused, reserved for an MQTT message |
| Internal NTC (GPIO38) | Room temperature |

The script detaches the buttons from the relays (`SetOption73 1`) and enables the detection of double clicks (`SetOption13 0`).

## Installation
Tested with Tasmota 15.2.0 (`tasmota32-nspanel`) and display protocol version 55.

1. Install Tasmota and apply the NSPanel template, see the [installation guide](https://templates.blakadder.com/sonoff_NSPanel.html).
2. Configure MQTT in Tasmota. The examples below use the topic `nspanel`.
3. Upload `nspanel_lovelace_ui.be`, `nspanel_custom.be` and `nspanel_defaults.json` to the panel (Tools > Manage File System). Create `autoexec.be` there with this line and restart the panel:
   ```berry
   load("nspanel_custom.be")
   ```
4. Flash the display from the Tasmota console. No working download of the stock display firmware is known, so consider this step final.
   ```
   FlashNextion http://nspanel.pky.eu/lui-release.tft
   ```
   If flashing stops shortly before the end, see `progress.md`.
5. Install the NSPanel Lovelace UI app in Home Assistant, see its [documentation](https://docs.nspanel.pky.eu/), and add the panel to its `panels.yaml`.

Do not use the command `UpdateDriverVersion`, it overwrites `autoexec.be`.

### Example panels.yaml
Replace the entity names with your own.

```yaml
nspanels:
  nspanel:
    panelRecvTopic: tele/nspanel/RESULT
    panelSendTopic: cmnd/nspanel/CustomSend
    model: eu
    locale: de_DE
    timeZone: Europe/Berlin
    timeFormat: "%H:%M"
    dateFormat: full
    timeAdditionalTemplate: "{% set t = state_attr('climate.nspanel', 'current_temperature') %}{{ '%.1f°C' % t if t is number else '' }}"
    updateMode: manual
    screensaver:
      type: screensaver
      statusIcon1:
        entity: switch.relay1
        icon: mdi:window-shutter
        color:
          "on": [253, 216, 53]
          "off": [120, 120, 120]
      statusIcon2:
        entity: switch.relay2
        icon: mdi:radiator
        color:
          "on": [255, 120, 0]
          "off": [120, 120, 120]
      entities:
        - entity: weather.home
        - entity: weather.home
          day: 1
        - entity: weather.home
          day: 2
        - entity: weather.home
          day: 3
        - entity: weather.home
          day: 4
    cards:
      - type: cardThermo
        title: Heizung
        entity: climate.nspanel
```

`sleepTimeout`, `sleepBrightness` and `screenBrightness` have no effect here, the panel uses its own [settings](#settings).

## Operation

### Display
- Tap the clock to open the thermostat page.
- The power symbol is green while the thermostat is on and red while it is off. A tap toggles it.
- The flame turns the thermostat on. It shows the operating mode, not whether the relay is on.
- Swipe from the left, right or top edge to return to the clock. This also happens without touch after the return time.

### Pulse on Relay1
| Button1 | Pulse | Shutters |
|---|---|---|
| Single click | 1.5 s | all up |
| Double click | 0.5 s | all down |

A Siemens Logo evaluates the pulse length, its limit is 1.0 s. The pulse starts about 0.5 s after the click, because Tasmota waits for a second one. Clicks during a pulse and 0.7 s after it are ignored. When Home Assistant switches the relay on, `PulseTime1` ends the pulse after 1.5 s.

### Thermostat on Relay2
- Heating turns on below setpoint minus hysteresis and off above setpoint plus hysteresis.
- After each switching the relay keeps its state for the minimum pause, also after a manual setpoint change. Turning the thermostat off takes effect at once.
- Frost protection stays active while the thermostat is off. It is also the lowest possible setpoint, the highest on the display and in Home Assistant is 30°C.
- Without a valid temperature for 15 min heating turns off. There is no frost protection in this state.

### Local Fallback
The panel serves the display itself if the backend does not answer a touch within 2 s or sends nothing for 2.5 min. The titles then show `(ohne HA)`. As soon as the backend sends again, it takes over and rebuilds the display.

## Home Assistant
The panel announces these entities by MQTT discovery as device `nspanel`:
- `climate.nspanel` for setpoint and on/off
- a number field for each setting
- a button "Standardwerte laden" that restores the default settings

The relays are provided by the Tasmota integration of Home Assistant.

## Settings

| Key | Name in Home Assistant | Default | Range |
|---|---|---|---|
| `return_s` | Rückkehr zur Uhr | 5 s | 3 to 60 |
| `dim_s` | Dimmen nach | 10 s | 5 to 300 |
| `dim_low` | Helligkeit gedimmt | 5 % | 0 to 50 |
| `dim_high` | Helligkeit in Benutzung | 80 % | 20 to 100 |
| `temp_offset` | Temperaturkorrektur | 0.0°C | -5 to 5 |
| `hysteresis` | Hysterese | 0.5°C | 0.1 to 1 |
| `min_pause` | Mindestpause Heizung | 3 min | 1 to 30 |
| `frost_protection` | Frostschutz | 10°C | 5 to 15 |
| `sensor_interval` | Messintervall Temperatur | 60 s | 10 to 300 |

Changed values are stored on the panel and take precedence over `nspanel_defaults.json`. Editing the file therefore only affects settings that were not changed, until the defaults are restored. After editing, upload the file to the panel and restart it. If the file is missing or invalid, built-in values apply.

## Console Commands

| Command | Function |
|---|---|
| `ThermostatSetpoint 21.5` | Set the setpoint |
| `ThermostatEnable 1` / `ThermostatEnable 0` | Turn the thermostat on / off |
| `ThermostatStatus` | Show the thermostat state |
| `PanelSetting` | Show all settings |
| `PanelSetting dim_low 5` | Change a setting |
| `PanelDefaults` | Restore the default settings |
| `AdcGpio38` | Show the sensor calibration |

`ThermostatStatus` contains:
```json
{"current":20.5,"setpoint":22.0,"heating":true,"enabled":true}
```

`AdcGpio38` returns `[11200,10000,3950,0]` for the NTC (MF52A): series resistor 11200 ohm, 10000 ohm at 25°C, beta value 3950, last value unused. Use the setting `temp_offset` for a simple correction.

## MQTT Topics

| Topic | Content |
|---|---|
| `stat/nspanel/THERMOSTAT` | Thermostat state, retained |
| `stat/nspanel/SETTINGS` | Settings, retained |
| `tele/nspanel/RESULT` | Display events for the backend (`CustomRecv`) |
| `cmnd/nspanel/CustomSend` | Display commands from the backend |
| `cmnd/nspanel/<command>` | Console commands listed above |

## Persistency
Tasmota stores these values in `_persist.json` on the panel:
- `t_setpoint`: setpoint, written 5 s after the last change
- `t_enabled`: thermostat on/off
- `settings`: changed settings only

## Architecture

```
Home Assistant app <-- MQTT --> LocalUI <--> Nextion driver <--> Display
Home Assistant     <-- MQTT --> Thermostat, Settings
```

| Class | Task |
|---|---|
| `Settings` | Loads, checks, stores and announces the settings |
| `ButtonHandler` | Pulse on Relay1 |
| `Thermostat` | Temperature control, Relay2, climate entity |
| `LocalUI` | Passes messages to the display, applies own display settings, serves the display in fallback |
| `Nextion` | Serial protocol and flashing (`nspanel_lovelace_ui.be`) |

## To-do List
- [ ] Send an MQTT message on Button2 press (e.g. for "Ins Bett geh Taster")

## Original Project
[blakadder/nspanel](https://github.com/blakadder/nspanel) documents the stock display firmware and provides a driver for it:
- [Protocol manual](https://blakadder.github.io/nspanel/)
- [Tasmota driver `nspanel.be`](https://github.com/blakadder/nspanel/blob/main/nspanel.be)

## Resources
* [joBr99/nspanel-lovelace-ui](https://github.com/joBr99/nspanel-lovelace-ui) - display firmware and Home Assistant backend used here

### UI
- `resources/ui/eu-background.xcf` - Gimp format XCF file to help you layout your custom UI. Set as the background image in Nextion Editor then use `vis <id>,0` to hide it. It shows the section of the screen which is hidden by the bezel in the EU version. The alignment marks take this in to account, so the centre intersection in the image is the centre of the screen on the real device.

## License
[CC0 1.0](LICENSE), except `nspanel_lovelace_ui.be`, which is part of nspanel-lovelace-ui (GPL-3.0).

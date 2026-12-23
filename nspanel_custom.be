# Sonoff NSPanel room thermostat for Tasmota
# Display runs nspanel-lovelace-ui, Home Assistant is its backend
var nextion, thermostat, local_ui, settings   # used in classes before they are assigned
load("nspanel_lovelace_ui.be")
import persist

# Thermostat persist settings
if !persist.has("t_setpoint") persist.t_setpoint = 22.0 end
if !persist.has("t_enabled") persist.t_enabled = true end
persist.save()

#########################################
# CUSTOM EXTENSION: Settings Class
#########################################

# Parameters adjustable in Home Assistant. Defaults come from nspanel_defaults.json,
# changed values are stored on the panel and take precedence.
class Settings
  # key: name, min, max, step, unit, value if the file does not provide one
  static params = {
    "return_s": ["Rückkehr zur Uhr", 3, 60, 1, "s", 5],
    "dim_s": ["Dimmen nach", 5, 300, 1, "s", 10],
    "dim_low": ["Helligkeit gedimmt", 0, 50, 1, "%", 5],
    "dim_high": ["Helligkeit in Benutzung", 20, 100, 1, "%", 80],
    "temp_offset": ["Temperaturkorrektur", -5, 5, 0.1, "°C", 0.0],
    "hysteresis": ["Hysterese", 0.1, 1, 0.1, "°C", 0.5],
    "min_pause": ["Mindestpause Heizung", 1, 30, 1, "min", 3],
    "frost_protection": ["Frostschutz", 5, 15, 0.5, "°C", 10.0],
    "sensor_interval": ["Messintervall Temperatur", 10, 300, 1, "s", 60]
  }

  var values

  def init()
    self.load()
  end

  def load()
    import json
    var defaults, stored = persist.find("settings")
    try
      var f = open("nspanel_defaults.json")
      defaults = json.load(f.read())
      f.close()
    except .. as e, m
      log("Settings: Cannot read nspanel_defaults.json: " + str(m), 2)
    end
    self.values = {}
    for key: self.params.keys()
      var v = self.check(key, isinstance(stored, map) ? stored.find(key) : nil)
      if v == nil v = self.check(key, isinstance(defaults, map) ? defaults.find(key) : nil) end
      self.values[key] = v != nil ? v : self.params[key][5]
    end
  end

  # Returns the value in the type of the parameter, nil if it is invalid
  def check(key, v)
    var p = self.params[key]
    if (type(v) != "int" && type(v) != "real") || v < p[1] || v > p[2]
      return nil
    end
    return type(p[5]) == "int" ? int(v) : real(v)
  end

  def get(key)
    return self.values[key]
  end

  def set(key, text)
    import json
    var v = self.params.contains(key) ? self.check(key, json.load(text)) : nil
    if v == nil
      log("Settings: Ignoring " + str(key) + " " + str(text), 2)
      self.publish_state()
      return false
    end
    var stored = persist.find("settings")
    if !isinstance(stored, map) stored = {} end
    stored[key] = v
    persist.settings = stored
    thermostat.save_later()
    self.values[key] = v
    self.apply()
    return true
  end

  # Back to nspanel_defaults.json
  def reset()
    persist.settings = {}
    persist.save()
    self.load()
    self.apply()
  end

  def apply()
    thermostat.apply_settings()
    local_ui.send("timeout")
    local_ui.send("dimmode")
    tasmota.cmd("TelePeriod " + str(self.values["sensor_interval"]))
    self.publish_state()
  end

  def publish_state()
    import json
    import mqtt
    mqtt.publish("stat/" + thermostat.topic + "/SETTINGS", json.dump(self.values), true)
  end

  # Announce the parameters to Home Assistant (MQTT discovery)
  def publish_discovery()
    import json
    import mqtt
    var t = thermostat.topic
    for key: self.params.keys()
      var p = self.params[key]
      mqtt.publish("homeassistant/number/" + t + "/" + key + "/config", json.dump({
        "name": p[0],
        "unique_id": t + "_" + key,
        "device": {"identifiers": [t + "_thermostat"]},
        "availability_topic": "tele/" + t + "/LWT",
        "payload_available": "Online",
        "payload_not_available": "Offline",
        "entity_category": "config",
        "mode": "box",
        "min": p[1],
        "max": p[2],
        "step": p[3],
        "unit_of_measurement": p[4],
        "state_topic": "stat/" + t + "/SETTINGS",
        "value_template": "{{value_json." + key + "}}",
        "command_topic": "cmnd/" + t + "/PanelSetting",
        "command_template": key + " {{value}}"
      }), true)
    end
    mqtt.publish("homeassistant/button/" + t + "/defaults/config", json.dump({
      "name": "Standardwerte laden",
      "unique_id": t + "_defaults",
      "device": {"identifiers": [t + "_thermostat"]},
      "availability_topic": "tele/" + t + "/LWT",
      "payload_available": "Online",
      "payload_not_available": "Offline",
      "entity_category": "config",
      "command_topic": "cmnd/" + t + "/PanelDefaults"
    }), true)
    self.publish_state()
  end
end

#########################################
# CUSTOM EXTENSION: ButtonHandler Class
#########################################

class ButtonHandler : Driver
  var button_states     # map for button states
  var last_press_time   # map for debouncing
  var timeout_ms        # configurable timeout in milliseconds
  var debounce_ms       # debounce time in milliseconds
  
  def init(timeout, debounce)
    if !timeout timeout = 1500 end  # default 1.5 seconds
    if !debounce debounce = 200 end # default 200ms debounce
    self.timeout_ms = timeout
    self.debounce_ms = debounce
    self.button_states = {}
    self.last_press_time = {}
    
    # Initialize all button states to false
    self.button_states[1] = false
    self.button_states[2] = false
    self.last_press_time[1] = 0
    self.last_press_time[2] = 0
    
    tasmota.add_driver(self)
    log("ButtonHandler: Initialized with " + str(timeout) + "ms timeout and " + str(debounce) + "ms debounce", 3)
  end
  
    # Handle button press for any button
  def handle_button(button_num, value)
    # Get current time in milliseconds
    var now = tasmota.millis()
    var last_time = self.last_press_time[button_num]
    
    # # Debouncing: Ignore if pressed within debounce period
    # if (now - last_time) < self.debounce_ms
    #   log("ButtonHandler: Button" + str(button_num) + " debounced (ignored)", 4)
    #   return
    # end
    
    self.last_press_time[button_num] = now
    
    var is_active = self.button_states.has(button_num) && self.button_states[button_num]
    log("ButtonHandler: Button" + str(button_num) + " event=" + str(value) + " current_state=" + str(is_active), 3)
    
    # Only react to button press (not release)
    if value == 10 || value == 2
      var relay_cmd = "Power" + str(button_num)
      
      if !is_active
        # First press - toggle relay ON
        log("ButtonHandler: First press detected - turning ON", 3)
        tasmota.cmd(relay_cmd + " ON")
        self.button_states[button_num] = true
        
        # Set timer to turn off - capture button_num in closure
        var btn = button_num
        tasmota.set_timer(self.timeout_ms, /-> self.auto_off_relay(btn), "btn" + str(btn))
      else
        # Second press before timer - turn off immediately
        log("ButtonHandler: Second press detected - turning OFF immediately", 3)
        self.cancel_and_off(button_num)
      end
    end
  end
  
  # Auto-off after timeout
  def auto_off_relay(button_num)
    if self.button_states.has(button_num) && self.button_states[button_num]
      var relay_cmd = "Power" + str(button_num)
      tasmota.cmd(relay_cmd + " OFF")
      self.button_states[button_num] = false
      log("ButtonHandler: Timer expired - Relay" + str(button_num) + " OFF", 3)
    end
  end
  
  # Cancel timer and turn off immediately
  def cancel_and_off(button_num)
    tasmota.remove_timer("btn" + str(button_num))
    var relay_cmd = "Power" + str(button_num)
    tasmota.cmd(relay_cmd + " OFF")
    self.button_states[button_num] = false
    log("ButtonHandler: Button" + str(button_num) + " pressed again - Relay" + str(button_num) + " OFF", 3)
  end
end

#########################################
# CUSTOM EXTENSION: Thermostat Class
#########################################

class Thermostat : Driver
  var setpoint          # target temperature
  var hysteresis        # hysteresis in °C
  var min_cycle_time    # minimum time between relay switches (ms)
  var frost_protection  # minimum temperature
  var temp_offset       # correction added to the measured temperature
  var current_temp      # current room temperature
  var heating           # heating state
  var last_switch_time  # timestamp of last relay switch
  var enabled           # thermostat enabled/disabled
  var topic             # MQTT topic of this device
  var sensor_age        # seconds since last valid temperature
  var sensor_timeout    # heating is forced off above this age (s)
  
  def init()
    self.setpoint = persist.t_setpoint
    self.hysteresis = settings.get("hysteresis")
    self.min_cycle_time = settings.get("min_pause") * 60000
    self.frost_protection = settings.get("frost_protection")
    self.temp_offset = settings.get("temp_offset")
    self.current_temp = 20.0
    self.heating = false
    self.last_switch_time = 0
    self.enabled = persist.t_enabled
    self.topic = tasmota.cmd("Topic")["Topic"]
    self.sensor_age = 0
    self.sensor_timeout = 900
    
    tasmota.add_driver(self)
    log("Thermostat: Initialized - Setpoint=" + str(self.setpoint) + "°C, Hysteresis=" + str(self.hysteresis) + "°C", 3)
  end
  
  # Take over changed settings
  def apply_settings()
    self.hysteresis = settings.get("hysteresis")
    self.min_cycle_time = settings.get("min_pause") * 60000
    self.current_temp += settings.get("temp_offset") - self.temp_offset
    self.temp_offset = settings.get("temp_offset")
    if self.frost_protection != settings.get("frost_protection")
      self.frost_protection = settings.get("frost_protection")
      if self.setpoint < self.frost_protection
        self.set_setpoint(self.frost_protection)
      end
      self.publish_discovery()   # contains the minimum setpoint
    end
    self.control()
    self.publish_state()
  end

  # Announce the thermostat to Home Assistant (MQTT discovery)
  def publish_discovery()
    import json
    import mqtt
    var state_topic = "stat/" + self.topic + "/THERMOSTAT"
    var config = {
      "name": nil,
      "unique_id": self.topic + "_thermostat",
      "device": {"identifiers": [self.topic + "_thermostat"], "name": self.topic},
      "availability_topic": "tele/" + self.topic + "/LWT",
      "payload_available": "Online",
      "payload_not_available": "Offline",
      "modes": ["off", "heat"],
      "mode_state_topic": state_topic,
      "mode_state_template": "{{'heat' if value_json.enabled else 'off'}}",
      "mode_command_topic": "cmnd/" + self.topic + "/ThermostatEnable",
      "mode_command_template": "{{1 if value=='heat' else 0}}",
      "action_topic": state_topic,
      "action_template": "{{'heating' if value_json.heating else 'idle' if value_json.enabled else 'off'}}",
      "current_temperature_topic": state_topic,
      "current_temperature_template": "{{value_json.current}}",
      "temperature_state_topic": state_topic,
      "temperature_state_template": "{{value_json.setpoint}}",
      "temperature_command_topic": "cmnd/" + self.topic + "/ThermostatSetpoint",
      "temperature_unit": "C",
      "min_temp": self.frost_protection,
      "max_temp": 30,
      "temp_step": 0.1,
      "precision": 0.1
    }
    mqtt.publish("homeassistant/climate/" + self.topic + "/config", json.dump(config), true)
    self.publish_state()
  end

  # Publish state retained, so Home Assistant has it right after a restart
  def publish_state()
    import mqtt
    self.heating = tasmota.get_power()[1]
    mqtt.publish("stat/" + self.topic + "/THERMOSTAT", self.get_status(), true)
  end

  # Collect quick setpoint changes into one flash write
  def save_later()
    tasmota.remove_timer("tsave")
    tasmota.set_timer(5000, /-> persist.save(), "tsave")
  end

  # Update current temperature from sensor
  def update_temperature(temp)
    # implausible value, e.g. broken or shorted NTC
    if !(temp > -10 && temp < 50)
      log("Thermostat: Ignoring implausible temperature " + str(temp), 2)
      return
    end
    self.sensor_age = 0
    self.current_temp = temp
    log("Thermostat: Temperature updated to " + str(temp) + "°C", 4)
    self.control()
    self.publish_state()
  end
  
  # Turn heating off when the sensor stops delivering values
  def every_second()
    self.sensor_age += 1
    if self.sensor_age == self.sensor_timeout + 1
      log("Thermostat: No valid temperature for " + str(self.sensor_timeout) + "s", 2)
      self.control()
    end
  end

  # Set new setpoint temperature
  def set_setpoint(temp)
    # Enforce frost protection minimum
    if temp < self.frost_protection
      temp = self.frost_protection
      log("Thermostat: Setpoint clamped to frost protection minimum " + str(self.frost_protection) + "°C", 3)
    end
    
    self.setpoint = temp
    persist.t_setpoint = temp
    self.save_later()
    log("Thermostat: Setpoint changed to " + str(self.setpoint) + "°C", 3)
    self.control()
    self.publish_state()
  end
  
  # Enable/disable thermostat
  def set_enabled(state)
    self.enabled = state
    persist.t_enabled = state
    persist.save()
    
    if !state
      # Turn off heating when disabled
      if tasmota.get_power()[1]
        self.switch_relay(false)
      end
      log("Thermostat: Disabled", 3)
    else
      log("Thermostat: Enabled", 3)
      self.control()
    end
    self.publish_state()
  end
  
  # Switch heating relay
  def switch_relay(state)
    tasmota.cmd(state ? "Power2 ON" : "Power2 OFF")
    self.heating = state
    self.last_switch_time = tasmota.millis()
    log("Thermostat: Heating " + (state ? "ON" : "OFF") + " - Temp " + str(self.current_temp) + "°C", 3)
  end

  # Main thermostat control logic
  def control()
    # Relay may have been restored at boot or switched externally
    self.heating = tasmota.get_power()[1]

    if self.sensor_age > self.sensor_timeout
      if self.heating
        self.switch_relay(false)
      end
      return
    end

    # Frost protection stays active while disabled
    var target = self.enabled ? self.setpoint : self.frost_protection

    log("Thermostat: Current=" + str(self.current_temp) + "°C, Target=" + str(target) + "°C, Heating=" + str(self.heating), 4)

    # negative after int32 overflow, i.e. more than 24 days ago
    var since = tasmota.millis() - self.last_switch_time
    if self.last_switch_time != 0 && since >= 0 && since < self.min_cycle_time
      return
    end

    if !self.heating && self.current_temp < target - self.hysteresis
      self.switch_relay(true)
    elif self.heating && self.current_temp > target + self.hysteresis
      self.switch_relay(false)
    end
  end

  # Get current status as JSON
  def get_status()
    import string
    var status = string.format(
      '{"current":%.1f,"setpoint":%.1f,"heating":%s,"enabled":%s}',
      self.current_temp,
      self.setpoint,
      self.heating ? "true" : "false",
      self.enabled ? "true" : "false"
    )
    return status
  end
end

#########################################
# CUSTOM EXTENSION: LocalUI Class
#########################################

# Serves the display while Home Assistant does not answer
class LocalUI
  # icon font of the display firmware
  static icon_off = "\xEE\x90\xA4"
  static icon_heat = "\xEE\x88\xB7"
  static icon_celsius = "\xEE\x94\x83"
  static color_on = "19818"    # green
  static color_off = "61958"   # red

  var active        # true while the display is served locally
  var page          # page shown by LocalUI
  var last_rx       # timestamp of the last backend message
  var timeout_ms    # backend has to answer within this time
  var dim_in        # seconds from showing the clock until dimming

  def init(timeout)
    self.active = false
    self.page = "screensaver"
    self.last_rx = tasmota.millis()
    self.timeout_ms = timeout
    self.dim_in = settings.get("dim_s")
  end

  # Every message to the display passes here, own settings replace those of the backend
  def send(payload)
    import string
    var f = string.split(payload, "~")
    if f[0] == "timeout"
      payload = "timeout~" + str(settings.get("return_s"))
    elif f[0] == "dimmode"
      payload = self.dimmode(settings.get("dim_low"))
    elif f[0] == "pageType"
      if f[1] != "screensaver"
        tasmota.remove_timer("luidim")
      elif self.page != "screensaver"
        self.stay_bright(self.dim_in)
      end
      self.page = f[1]
    elif f[0] == "entityUpd" && size(f) > 44 && f[32] == "off" && f[44] == "heat"
      # Power symbol of cardThermo: always colored, a press toggles
      var on = f[31] == "0"
      f[30] = on ? self.color_on : self.color_off
      f[31] = "1"
      f[32] = on ? "off" : "heat"
      payload = f.concat("~")
    end
    nextion.send(payload)
  end

  def dimmode(low)
    var high = settings.get("dim_high")
    return "dimmode~" + str(low < high ? low : high - 1) + "~" + str(high) + "~6371~~0"
  end

  # The display firmware dims the clock at once. It returns from a card only
  # if both brightness values differ.
  def stay_bright(seconds)
    nextion.send(self.dimmode(100))
    tasmota.remove_timer("luidim")
    tasmota.set_timer(seconds * 1000, /-> nextion.send(self.dimmode(settings.get("dim_low"))), "luidim")
  end

  # Every message from the backend to the display passes here
  def from_backend(payload)
    self.last_rx = tasmota.millis()
    tasmota.remove_timer("lui")
    if self.active
      self.active = false
      log("LocalUI: Backend is back", 2)
      # Makes the backend build up the display from scratch
      tasmota.publish_result('{"CustomRecv":"event,startup,55,eu"}', "RESULT")
      return
    end
    self.send(payload)
  end

  # Every event from the display passes here
  def on_event(event)
    import string
    var parts = string.split(event, ",")
    if size(parts) < 2 || parts[0] != "event"
      return
    end
    self.dim_in = settings.get("dim_s")
    if parts[1] == "sleepReached"
      self.dim_in -= settings.get("return_s")
      if self.dim_in < 0 self.dim_in = 0 end
    end
    if parts[1] == "buttonPress2" && self.page == "screensaver"
      self.stay_bright(settings.get("dim_s"))
    end
    # Swipe from the edge of a card without neighbours: back to the main screen
    if size(parts) > 3 && parts[2] == "" && parts[3] == "button"
      if self.active
        self.show("screensaver")
      else
        tasmota.publish_result('{"CustomRecv":"event,sleepReached,cardThermo"}', "RESULT")
      end
      return
    end
    # The backend does not answer other events, e.g. swipes
    if !self.is_change(parts) && parts[1] != "startup" && parts[1] != "sleepReached" && !(size(parts) > 3 && parts[3] == "bExit")
      return
    end
    if self.active
      self.handle(parts)
      return
    end
    if self.is_change(parts)
      # Backend may be alive while Home Assistant itself is not
      tasmota.remove_timer("luiset")
      tasmota.set_timer(self.timeout_ms, /-> self.apply(parts), "luiset")
    else
      tasmota.remove_timer("lui")
      tasmota.set_timer(self.timeout_ms, /-> self.takeover(parts), "lui")
    end
  end

  # Thermostat change made on the display
  def is_change(parts)
    return size(parts) > 4 && (parts[3] == "tempUpd" || parts[3] == "hvac_action")
  end

  def takeover(parts)
    log("LocalUI: Backend does not answer, serving display locally", 2)
    self.active = true
    self.handle(parts)
  end

  # Apply a thermostat change, no-op if Home Assistant already did.
  # The display message may arrive truncated.
  def apply(parts)
    if parts[3] == "tempUpd"
      var target = real(parts[4]) / 10
      var diff = target - thermostat.setpoint
      if target >= thermostat.frost_protection && target <= 30 && (diff > 0.05 || diff < -0.05)
        thermostat.set_setpoint(target)
      end
    elif (parts[4] == "heat" || parts[4] == "off") && (parts[4] == "heat") != thermostat.enabled
      thermostat.set_enabled(parts[4] == "heat")
    end
  end

  def handle(parts)
    if parts[1] == "startup"
      self.send("timeout")
      self.send("dimmode")
      self.show("screensaver")
    elif parts[1] == "sleepReached"
      self.show("screensaver")
    elif self.is_change(parts)
      self.apply(parts)
      self.send_card()
    else
      self.show("cardThermo")
    end
  end

  def show(page)
    self.send("pageType~" + page)
    self.refresh()
  end

  def refresh()
    if self.page == "cardThermo"
      self.send_card()
    else
      self.send_clock()
    end
  end

  def send_clock()
    import string
    var now = tasmota.time_dump(tasmota.rtc()['local'])
    nextion.send(string.format("time~%02d:%02d~Raum %.1f °C (ohne HA)", now['hour'], now['min'], thermostat.current_temp))
    nextion.send(string.format("date~%02d.%02d.%d", now['day'], now['month'], now['year']))
  end

  # Field order is given by cardThermo of the display firmware
  def send_card()
    import math
    import string
    var on = thermostat.enabled
    var state = !on ? "Aus" : tasmota.get_power()[1] ? "Heizt" : "Bereit"
    var card = "entityUpd~Heizung (ohne HA)~delete~~~~~~delete~~~~~~thermostat"
    card += string.format("~%.1f °C~%d~%s", thermostat.current_temp, math.round(thermostat.setpoint * 10), state)
    card += string.format("~%d~300~1", int(thermostat.frost_protection * 10))
    card += string.format("~~~~~~~~~%s~35921~%d~off", self.icon_off, on ? 0 : 1)
    card += string.format("~~~~~~~~~%s~64512~%d~heat~~~~~~~~", self.icon_heat, on ? 1 : 0)
    card += "~Aktuell~Zustand~~" + self.icon_celsius + "~~1"
    self.send(card)
  end

  # Keep the clock running, also when nobody touches the display
  def every_minute()
    var since = tasmota.millis() - self.last_rx
    if !self.active && (since < 0 || since > 150000)
      log("LocalUI: No backend message, serving display locally", 2)
      self.active = true
      self.show("screensaver")
    elif self.active
      self.refresh()
    end
  end
end

#########################################
# Initialize Drivers
#########################################

settings = Settings()

# Initialize ButtonHandler with 1500ms timeout 200ms debounce for Button1
btn_handler = ButtonHandler(1500, 200)

# Initialize Thermostat
thermostat = Thermostat()

# Add rule for Button1 toggle functionality
tasmota.add_rule("Button1#State", /value -> btn_handler.handle_button(1, value))

# Serve the display locally if the backend does not answer within 2s
local_ui = LocalUI(2000)
tasmota.add_rule("CustomRecv", /value -> local_ui.on_event(value))
tasmota.add_rule("Time#Minute", /-> local_ui.every_minute())

# Replaces the command of nspanel_lovelace_ui.be
def custom_send(cmd, idx, payload, payload_json)
  local_ui.from_backend(payload)
  tasmota.resp_cmnd_done()
end

tasmota.remove_cmd('CustomSend')
tasmota.add_cmd('CustomSend', custom_send)

# Keep Home Assistant in sync
tasmota.add_rule("mqtt#connected", def ()
  thermostat.publish_discovery()
  settings.publish_discovery()
end)
tasmota.add_rule("Power2#State", /-> thermostat.publish_state())

#########################################
# Thermostat Commands
#########################################

# Set thermostat setpoint
def set_thermostat_setpoint(cmd, idx, payload)
  var temp = real(payload)
  thermostat.set_setpoint(temp)
  tasmota.resp_cmnd_str(thermostat.get_status())
end

tasmota.add_cmd('ThermostatSetpoint', set_thermostat_setpoint)

# Enable/disable thermostat
def set_thermostat_enable(cmd, idx, payload)
  var state = payload == "1" || payload == "ON" || payload == "on"
  thermostat.set_enabled(state)
  tasmota.resp_cmnd_str(thermostat.get_status())
end

tasmota.add_cmd('ThermostatEnable', set_thermostat_enable)

# Get thermostat status
def get_thermostat_status(cmd, idx, payload)
  tasmota.resp_cmnd_str(thermostat.get_status())
end

tasmota.add_cmd('ThermostatStatus', get_thermostat_status)

# Change a setting: PanelSetting <key> <value>, without parameters only show them
def panel_setting(cmd, idx, payload)
  import json
  import string
  var parts = string.split(payload, " ")
  if size(parts) == 2
    settings.set(parts[0], parts[1])
  end
  tasmota.resp_cmnd(json.dump({"PanelSetting": settings.values}))
end

tasmota.add_cmd('PanelSetting', panel_setting)

# Discard all changes and use nspanel_defaults.json
tasmota.add_cmd('PanelDefaults', def (cmd, idx, payload)
  settings.reset()
  tasmota.resp_cmnd_done()
end)

#########################################
# Temperature handling
#########################################

# Update thermostat with the measured temperature
def set_temp(value)
  import math
  # Round to 1 decimal place
  thermostat.update_temperature(math.round((real(value) + thermostat.temp_offset) * 10) / 10.0)
end

tasmota.add_rule("Tele#ANALOG#Temperature1", set_temp) # rule to run set_temp on teleperiod

tasmota.cmd("Rule3 1") # needed until Berry bug fixed
tasmota.cmd("WebLog 4")
#tasmota.cmd("SetOption1 1") # allow button multipress
#tasmota.cmd("SetOption13 1") # Allow immediate action on single button press
tasmota.cmd("SetOption73 1") # 1: detach buttons from relays
tasmota.cmd("ButtonDebounce 100") # Buttons Debounce 100ms
tasmota.cmd("PulseTime1 15") # Relay1 always switches off after 1.5s, also when switched by Home Assistant
#tasmota.cmd("ButtonTopic 0") # Buttons trigger local rules 
tasmota.cmd("TelePeriod " + str(settings.get("sensor_interval"))) # thermostat update interval in seconds
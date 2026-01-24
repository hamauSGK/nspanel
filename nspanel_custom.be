# Sonoff NSPanel Tasmota driver v0.47 | code by blakadder and s-hadinger
# Extended with ButtonHandler and Thermostat
var mode = "NSPanel"
import persist
var devicename = tasmota.cmd("DeviceName")["DeviceName"]
persist.tempunit = tasmota.get_option(8) == 1 ? "F" : "C"
if persist.has("dim")  else   persist.dim = "1"  end
var loc = persist.has("loc") ? persist.loc : "North Pole"
var weather_interval = persist.has("weather_interval") ? persist.weather_interval : "60"

# Thermostat persist settings
if !persist.has("t_setpoint") persist.t_setpoint = 22.0 end
if !persist.has("t_enabled") persist.t_enabled = true end
persist.save() # save persist file until serial bug fixed

  var widget = {
# 1 = toggle switch horizontal
# 2 = toggle switch double horizontal
# 3 = toggle switch triple horizontal
# 4 = toggle switch quad horizontal
# 6 = toggle switch vertical
# 7 = toggle switch double vertical
# 8 = toggle switch triple vertical
# 9 = toggle switch quad vertical
# 33 = RGB light strip
# 52 = CCT bulb
# 69 = RGB+CCT bulb
# leave empty brackets if you don't want a widget there
# ctype scene doesn't have an uiid
# index "name   ", "ctype", uiid | name max 8 characters, rest will be truncated)
  1: ["Index 1", "group", 1],
  2: ["Index 2", "group", 2],
  3: ["Index 3", "group", 3],
  4: ["Index 4", "group", 4],
  5: ["Index 5", "group", 33],
  6: ["Index 6", "device", 52],
  7: ["Index 7", "device", 69],
  8: ["Index 8", "scene"],
}

class NSPanel : Driver
  # set thermostat options
  static atc = { 
    "id":     "thermostat",
    "outlet": "1",  # outlet 1 = Relay2 for thermostat
    "etype":  "hot", # hot or cold
    "mirror":  true, # if true Tasmota will resend triggers as commands to keep the state on screen
  }

  static types = {
    '"switches":[{"outlet":':     0x87,
    "relation":   0x86,
    "ATC":      0x84,
    "index":    0x86,
    "params":     0x86,
    "wifiState":  0x85,
    "HMI_resources":0x86,
    "temp":     0x83,
    "year":     0x82,
    "weather":    0x81,
    "queryInfo":  0x80,
    "HMI_dimOpen":  0x87,
    "HMI_wallpaper":0x87,
  }
  static header = bytes('55AA') 

  var ser  # create serial port object
  var thermostat_handler  # reference to thermostat for message forwarding
       
  # intialize the serial port, if unspecified Tx/Rx are GPIO 16/17
  def init(tx, rx)
    if !tx   tx = 16 end
    if !rx   rx = 17 end
    self.ser = serial(rx, tx, 115200, serial.SERIAL_8N1)
    self.thermostat_handler = nil  # will be set later
    tasmota.add_driver(self)
  end
  
  # Set thermostat handler reference
  def set_thermostat_handler(handler)
    self.thermostat_handler = handler
    log("NSP: Thermostat handler registered", 3)
  end

  # determine type of message
  def findtype(value)
    import string
    for k:self.types.keys()
      if string.find(value, k) >= 0
        return self.types[k]
      end
    end
    return 0
  end

  def crc16(data, poly)
    if !poly  poly = 0xA001 end
    # CRC-16 MODBUS HASHING ALGORITHM
    var crc = 0xFFFF
    for i:0..size(data)-1
      crc = crc ^ data[i]
      for j:0..7
        if crc & 1
          crc = (crc >> 1) ^ poly
        else
          crc = crc >> 1
        end
      end
    end
    return crc
  end

  # encode using NSPanel protocol
  # input: payload:json string
  def encode(payload)
    var b = bytes()
    var nsp_type = self.findtype(payload)
    b += self.header
    b.add(nsp_type)       # add a single byte
    b.add(size(payload), 2)   # add size as 2 bytes, little endian
    b += bytes().fromstring(payload)
    var msg_crc = self.crc16(b)
    b.add(msg_crc, 2)       # crc 2 bytes, little endian
    return b
  end

  def split_55(b)
    var ret = []
    var s = size(b)   
    var i = s-2   # start from last-1
    while i > 0
      if b[i] == 0x55 && b[i+1] == 0xAA           
        ret.push(b[i..s-1]) # push last msg to list
        b = b[(0..i-1)]   # write the rest back to b
      end
      i -= 1
    end
    ret.push(b)
    return ret
  end

  # send a string payload (needs to be a valid json string)
  def send(payload)
    print("NSP: Sent =", payload)
    var payload_bin = self.encode(payload)
    self.ser.write(payload_bin)
    log("NSP: NSPanel payload sent = " + str(payload_bin), 3)
  end

  # send a nextion payload
  def encodenx(payload)
    var b = bytes().fromstring(payload)
    b += bytes('FFFFFF')
    return b
  end

  def sendnx(payload)
    var payload_bin = self.encodenx(payload)
    self.ser.write(payload_bin)
    log("NSP: Nextion command sent = " + str(payload_bin), 3)
  end

  # sets time and date according to Tasmota local time
  def set_clock()
    var now = tasmota.rtc()
    var time_raw = now['local']
    var nsp_time = tasmota.time_dump(time_raw)
    var time_payload = '{"year":' + str(nsp_time['year']) + ',"mon":' + str(nsp_time['month']) + ',"day":' + str(nsp_time['day']) + ',"hour":' + str(nsp_time['hour']) + ',"min":' + str(nsp_time['min']) + ',"week":' + str(nsp_time['weekday']) + '}'
    log('NSP: Time and date synced with ' + time_payload, 3)
    self.send(time_payload)
  end

  # sync main screen power bars with tasmota POWER status
  def set_power()
    var ps = tasmota.get_power()
    for i:0..1
      if ps[i] == true
        ps[i] = "on"
      else 
        ps[i] = "off"
      end
    end
    var json_payload = '{\"switches\":[{\"outlet\":0,\"switch\":\"' + ps[0] + '\"},{\"outlet\":1,\"switch\":\"' + ps[1] +  '\"}]}'
    log('NSP: Switch state updated with ' + json_payload)
    self.send(json_payload)
  end  

  # draw widgets
  def draw()
    var i = 1
    while i < 9
      if size(widget[i]) > 1
        var wdgt = ""
        if widget[i][1] == "scene"
          wdgt = '{"HMI_resources":[{"index":' + str(i) + ',"ctype":"' + widget[i][1] + '","id":"' + str(i) + '"}]}'
        else
          wdgt = '{"HMI_resources":[{"index":' + str(i) + ',"ctype":"' + widget[i][1] + '","id":"' + str(i) + '","uiid":' + str(widget[i][2]) + '}]}'
        end
        var name = '{"relation":[{"ctype":"' + widget[i][1] + '","id":"' + str(i) + '","name":"' + widget[i][0][0..7] + '"}]}'
        self.send(wdgt)
        self.send(name)
      else
      self.send('{"index":' + str(i) + ',"type":"delete"}')
      end
      i += 1
    end
  end

# update weather forecast, since the provider doesn't support range I winged it with FeelsLike temperature
  def set_weather()
    import json
      var weather_icon = {
        "": 30,      # Unknown             
        "113": 1,    # Sunny      
        "116": 2,    # PartlyCloudy   
        "119": 2,    # Cloudy             
        "122": 7,    # VeryCloudy           
        "143": 11,   # Fog                 
        "176": 40,   # LightShowers     
        "179": 24,   # LightSleetShowers 
        "182": 24,   # LightSleet        
        "185": 24,   # LightSleet        
        "200": 42,   # ThunderyShowers  
        "227": 20,   # LightSnow  
        "230": 22,   # HeavySnow        
        "248": 11,   # Fog                 
        "260": 11,   # Fog                 
        "263": 40,   # LightShowers     
        "266": 40,   # LightRain      
        "281": 24,   # LightSleet        
        "284": 24,   # LightSleet        
        "293": 40,   # LightRain      
        "296": 40,   # LightRain      
        "299": 18,   # HeavyShowers      
        "302": 18,   # HeavyRain        
        "305": 18,   # HeavyShowers      
        "308": 18,   # HeavyRain        
        "311": 24,   # LightSleet        
        "314": 24,   # LightSleet        
        "317": 24,   # LightSleet        
        "320": 20,   # LightSnow  
        "323": 22,   # LightSnowShowers 
        "326": 22,   # LightSnowShowers 
        "329": 22,   # HeavySnow        
        "332": 22,   # HeavySnow        
        "335": 29,   # HeavySnowShowers   
        "338": 22,   # HeavySnow        
        "350": 24,   # LightSleet        
        "353": 24,   # LightSleet        
        "356": 18,   # HeavyShowers      
        "359": 18,   # HeavyRain        
        "362": 24,   # LightSleetShowers 
        "365": 24,   # LightSleetShowers 
        "368": 22,   # LightSnowShowers 
        "371": 29,   # HeavySnowShowers   
        "374": 24,   # LightSleetShowers 
        "377": 24,   # LightSleet        
        "386": 42,   # ThunderyShowers  
        "389": 42,   # ThunderyHeavyRain  
        "392": 42,   # ThunderySnowShowers
        "395": 29,   # HeavySnowShowers   
      }   
    var temp
    var tmin
    var tmax
    var cl = webclient()
    var url = "http://wttr.in/" + loc + '?format=j2'
    cl.set_useragent("curl/7.72.0")
    cl.begin(url)
    if cl.GET() == "200" || cl.GET() == 200
      var b = json.load(cl.get_string())

      if persist.tempunit == "F"
        temp = b['current_condition'][0]['temp_F']
        tmin = b['weather'][0]['mintempF']
        tmax = b['weather'][0]['maxtempF']
      else
        temp = b['current_condition'][0]['temp_C']
        tmin = b['weather'][0]['mintempC']
        tmax = b['weather'][0]['maxtempC']
      end

      var wttr = '{"HMI_weather":' + str(weather_icon[b['current_condition'][0]['weatherCode']]) + ',"HMI_outdoorTemp":{"current":' + temp + ',"range":" ' + tmin + ', ' + tmax + '"}}'
      self.send(wttr)
      log('NSP: Weather update for location: ' + b['nearest_area'][0]['areaName'][0]['value'] + ", "+ b['nearest_area'][0]['country'][0]['value'])
    else
      log('NSP: Weather update failed!', 3)
    end
  end

  # commands to populate an empty screen, should be executed when screen initializes
  def screeninit()
    self.send('{"HMI_ATCDevice":{"ctype":"device","id":"' + self.atc['id'] + '","outlet":' + self.atc['outlet'] + ',"etype":"' + self.atc['etype'] + '"}')
    self.send('{"relation":[{"ctype":"device","id":"panel","name":"' + devicename + '","online":true}]}')
    self.send('{"HMI_dimOpen":' + persist.dim + '}')
    self.set_clock()
    self.set_power()
    self.set_weather()
    self.draw()
    # Send initial thermostat state to display (if handler is set)
    if self.thermostat_handler != nil
      self.thermostat_handler.send_to_display()
    end
    tasmota.cmd("State")
    tasmota.cmd("TelePeriod")
  end

  # read serial port and decode messages according to protocol used
  def every_100ms()
    if self.ser.available() > 0
    var msg = self.ser.read()   # read bytes from serial as bytes
    import string
      if size(msg) > 0
        print("NSP: Received Raw =", msg)
        if msg[0..1] == self.header
          mode = "NSPanel"
          var lst = self.split_55(msg)
          for i:0..size(lst)-1
            msg = lst[i]
              if self.atc['mirror'] == true
                if msg[2] == 0x84 self.ser.write(msg)   # resend messages with type 0x84 for thermostat page
                end
              end
            var j = size(msg) - 1
            while msg[j] != 0x7D
              msg = msg[0..-1]
              j -= 1
            end        
            msg = msg[5..j]
              if size(msg) > 2
                if msg == bytes('7B226572726F72223A307D') # don't publish {"error":0}
                else 
                var jm = string.format("{\"NSPanel\":%s}",msg.asstring())
                tasmota.publish_result(jm, "RESULT")
                # Forward message to thermostat for parsing (if handler is set)
                if self.thermostat_handler != nil
                  self.thermostat_handler.parse_display_message(msg.asstring())
                end
                end
              end
          end
        elif msg == bytes('000000FFFFFF88FFFFFF')
          log("NSP: Screen Initialized")   # print the message as string
          self.screeninit()
        else
          var jm = string.format("{\"NSPanel\":{\"Nextion\":\"%s\"}}",str(msg[0..-4]))
          tasmota.publish_result(jm, "RESULT")        end       
      end
    end
  end
end       

#########################################
# CUSTOM EXTENSION: ButtonHandler Class
#########################################

class ButtonHandler : Driver
  var button_timers     # map for multiple button timers
  var button_states     # map for button states
  var last_press_time   # map for debouncing
  var timeout_ms        # configurable timeout in milliseconds
  var debounce_ms       # debounce time in milliseconds
  
  def init(timeout, debounce)
    if !timeout timeout = 1500 end  # default 1.5 seconds
    if !debounce debounce = 200 end # default 200ms debounce
    self.timeout_ms = timeout
    self.debounce_ms = debounce
    self.button_timers = {}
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
        self.button_timers[button_num] = tasmota.set_timer(self.timeout_ms, 
          /-> self.auto_off_relay(btn))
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
      self.button_timers[button_num] = nil
      log("ButtonHandler: Timer expired - Relay" + str(button_num) + " OFF", 3)
    end
  end
  
  # Cancel timer and turn off immediately
  def cancel_and_off(button_num)
    if self.button_timers.has(button_num) && self.button_timers[button_num] != nil
      tasmota.remove_timer(self.button_timers[button_num])
      self.button_timers[button_num] = nil
    end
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
  var current_temp      # current room temperature
  var heating           # heating state
  var last_switch_time  # timestamp of last relay switch
  var enabled           # thermostat enabled/disabled
  var send_callback     # callback function for sending to display
  var last_message_time # TS des letzten Sendens
  
  def init()
    self.setpoint = persist.t_setpoint
    self.hysteresis = 0.5
    self.min_cycle_time = 180000  # 3 minutes in ms
    self.frost_protection = 10.0
    self.current_temp = 20.0
    self.heating = false
    self.last_switch_time = 0
    self.enabled = persist.t_enabled
    self.send_callback = nil  # will be set later
    self.last_message_time = 0
    
    tasmota.add_driver(self)
    log("Thermostat: Initialized - Setpoint=" + str(self.setpoint) + "°C, Hysteresis=" + str(self.hysteresis) + "°C", 3)
  end
  
  # Set callback function for display updates
  def set_send_callback(callback) # nsp.send(payload)
    self.send_callback = callback
    log("Thermostat: Send callback registered", 3)
  end
  
  # Parse display messages for thermostat control
  def parse_display_message(msg_string)
    import json
    var payload = json.load(msg_string)
    if payload == nil
      return
    end

    if(tasmota.millis() - self.last_message_time) < 1000
     log("Thermostat: Ignoring echo message", 4)
     return
    end
    
    # # Ignoriere während User am Slider zieht (ATCMode = 0)
    # if payload.has("ATCMode") && payload["ATCMode"] == 1
    #   # Nur verarbeiten wenn ATCExpect sich geändert hat UND 
    #   # genug Zeit vergangen ist seit letzter Nachricht
    #   var now = tasmota.millis()
    #   if (now - self.last_message_time) < 500
    #     log("Thermostat: User still adjusting, ignoring", 4)
    #     self.last_message_time = now
    #     return
    #   end
    #   self.last_message_time = now
    # end


    # Check for ATC (thermostat) messages
    if payload.has("ATCExpect0")
      var target = real(payload["ATCExpect0"])
      if target != self.setpoint
        log("Thermostat: Display setpoint changed to " + str(target) + "°C", 3)
        self.set_setpoint(target)
      end
    end
    
    if payload.has("ATCEnable")
      var enabled = payload["ATCEnable"] == 1
      if enabled != self.enabled
        log("Thermostat: Display " + (enabled ? "enabled" : "disabled"), 3)
        self.set_enabled(enabled)
      end
    end
  end
  
  # Send current thermostat state to display
  def send_to_display()
    if self.send_callback == nil
      log("Thermostat: Send callback not set, cannot send to display", 2)
      return
    end
    
    import string
    # Send ATC parameters to display
    var atc_mode = self.enabled ? 1 : 0
    #var atc_mode = 1
    var payload = string.format(
      '{"ATCMode":%d,"ATCExpect0":%.1f,"ATCEnable":%d}',
      atc_mode,
      self.setpoint,
      self.enabled ? 1 : 0
    )
    log("Thermostat: Sending to display: " + payload, 3)
    self.send_callback(payload)
    self.last_message_time = tasmota.millis()
  end
  
  # Update current temperature from sensor
  def update_temperature(temp)
    self.current_temp = temp
    log("Thermostat: Temperature updated to " + str(temp) + "°C", 4)
    self.control()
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
    persist.save()
    log("Thermostat: Setpoint changed to " + str(self.setpoint) + "°C", 3)
    self.send_to_display()
    self.control()
  end
  
  # Enable/disable thermostat
  def set_enabled(state)
    self.enabled = state
    #persist.t_enabled = state
    #persist.save()
    
    if !state
      # Turn off heating when disabled
      if self.heating
        tasmota.cmd("Power2 OFF")
        self.heating = false
      end
      log("Thermostat: Disabled", 3)
    else
      log("Thermostat: Enabled", 3)
      self.control()
    end
    
    self.send_to_display()
  end
  
  # Main thermostat control logic
  def control()
    if !self.enabled
      return
    end
    
    var now = tasmota.millis()
    var time_since_switch = now - self.last_switch_time
    
    # Apply frost protection
    var target = self.setpoint
    if target < self.frost_protection
      target = self.frost_protection
    end
    
    # Calculate heating thresholds
    var heat_on_temp = target - self.hysteresis
    var heat_off_temp = target + self.hysteresis
    
    log("Thermostat: Current=" + str(self.current_temp) + "°C, Target=" + str(target) + "°C, Heating=" + str(self.heating), 4)
    
    # Heating logic with hysteresis
    if !self.heating
      # Turn heating ON if below lower threshold
      if self.current_temp < heat_on_temp
        # Check minimum cycle time
        if time_since_switch >= self.min_cycle_time || self.last_switch_time == 0
          tasmota.cmd("Power2 ON")
          self.heating = true
          self.last_switch_time = now
          log("Thermostat: Heating ON - Temp " + str(self.current_temp) + "°C < " + str(heat_on_temp) + "°C", 3)
        else
          var wait_time = (self.min_cycle_time - time_since_switch) / 1000
          log("Thermostat: Waiting " + str(wait_time) + "s before next switch", 4)
        end
      end
    else
      # Turn heating OFF if above upper threshold
      if self.current_temp > heat_off_temp
        # Check minimum cycle time
        if time_since_switch >= self.min_cycle_time
          tasmota.cmd("Power2 OFF")
          self.heating = false
          self.last_switch_time = now
          log("Thermostat: Heating OFF - Temp " + str(self.current_temp) + "°C > " + str(heat_off_temp) + "°C", 3)
        else
          var wait_time = (self.min_cycle_time - time_since_switch) / 1000
          log("Thermostat: Waiting " + str(wait_time) + "s before next switch", 4)
        end
      end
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
# Initialize Drivers
#########################################

nsp = NSPanel()

# Initialize ButtonHandler with 1500ms timeout 200ms debounce for Button1
btn_handler = ButtonHandler(1500, 200)

# Initialize Thermostat
thermostat = Thermostat()

# Wire up dependencies (Unidirectional: NSPanel → Thermostat)
nsp.set_thermostat_handler(thermostat)
thermostat.set_send_callback(/payload -> nsp.send(payload))

# Add rule for Button1 toggle functionality
tasmota.add_rule("Button1#State", /value -> btn_handler.handle_button(1, value))

# Original Blakadder rules
tasmota.add_rule("power1#state", /-> nsp.set_power())
tasmota.add_rule("power2#state", /-> nsp.set_power())

# add NSPSend command to Tasmota
def nspsend(cmd, idx, payload, payload_json)
  # NSPSend2 sends Nextion commands
  if idx == 2
  var command = nsp.sendnx(payload)
  tasmota.resp_cmnd_done()
  # NSPSend sends NSPanel commands, requires valid payload
  else
  import json
  var command = nsp.send(json.dump(payload_json))
  tasmota.resp_cmnd_done()
  end
end

tasmota.add_cmd('NSPSend', nspsend)

# add NSPMode command to Tasmota
def modeselect(NSPMode, idx, payload)
  if payload == "1"
    nsp.sendnx('DRAKJHSUYDGBNCJHGJKSHBDN')
    tasmota.resp_cmnd_done()
    mode = "Nextion"
  elif payload == "0"
    nsp.sendnx('recmod=1')
    nsp.sendnx('recmod=1')
    mode = "NSPanel"
    tasmota.resp_cmnd_done()
  else
  tasmota.resp_cmnd_str('{"Mode":"' + mode + '"}')
  end
end

tasmota.add_cmd('NSPMode', modeselect)

# add NSPDim command to Tasmota
def dimopen(NSPDim, idx, payload)
  if payload == "0" || payload == "1"
    persist.dim = payload
    nsp.send('{"HMI_dimOpen":' + payload + '}')
    tasmota.resp_cmnd_done()
  else
    payload = str(persist.dim)
  end
  import string
  var jm = string.format("{\"NSPanel\":{\"Energy-saving\":%s}}",payload)
  tasmota.publish_result(jm, "RESULT")
end

tasmota.add_cmd('NSPDim', dimopen)

# add NSPLocation command to Tasmota
def setloc(NSPLocation, idx, payload)
  if size(payload) > 1
    persist.loc = payload
    tasmota.resp_cmnd_done()
    persist.save()
    loc = persist.loc
    nsp.set_weather()
  else
    payload = loc
  end
  import string
  var jm = string.format("{\"NSPanel\":{\"Location\":\"%s\"}}",payload)
  tasmota.publish_result(jm, "RESULT")
end

tasmota.add_cmd('NSPLocation', setloc)

# add NSPWInterval command to Tasmota
def setWInterval(NSPLocation, idx, p)
  var payload = int(p)
  if payload > 0
    persist.weather_interval = payload
    tasmota.resp_cmnd_done()
    persist.save()
    weather_interval = persist.weather_interval
    nsp.set_weather()
  else
    payload = weather_interval
  end
  import string
  var jm = string.format("{\"NSPanel\":{\"Weather Interval\":\"%d\"}}",payload)
  tasmota.publish_result(jm, "RESULT")
end

tasmota.add_cmd('NSPWInterval', setWInterval)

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

#########################################
# Temperature handling
#########################################

# Set displayed indoor temperature and update thermostat
def set_temp(value)
  import math
  import string
  # Round to 1 decimal place
  var temp = real(value)
  var temp_rounded = math.round(temp * 10) / 10.0
  
  # Update display with 1 decimal place - use "C" not "°C" for tempUnit
  var temp_str = string.format("%.1f", temp_rounded)
  var temp_payload = '{"temperature":' + temp_str + ',"tempUnit":"C"}'
  log('NSP: Indoor temperature set with ' + temp_payload, 3)
  nsp.send(temp_payload)
  
  # Update thermostat
  thermostat.update_temperature(temp_rounded)
end

tasmota.add_rule("Tele#ANALOG#Temperature1", set_temp) # rule to run set_temp on teleperiod

# set wifi icon status

def set_wifi(value)
  var rssi = (value-1)/20
  rssi = '{"wifiState":"connected","rssiLevel":' + str(rssi) + '}'
  log('NSP: Wi-Fi icon set with ' + rssi, 3)
  nsp.send(rssi)
end

def set_disconnect()
  nsp.send('{"wifiState":"nonetwork","rssiLevel":0}')
end

def sync_weather() # set weather every 60 minutes
  var interval = persist.has("weather_interval") ? int(persist.weather_interval) : 60
  nsp.set_weather()
  print("Weather forecast synced")
  tasmota.set_timer(interval*60*1000, sync_weather)
end

tasmota.cmd("Rule3 1") # needed until Berry bug fixed
tasmota.cmd("State")
tasmota.cmd("WebLog 4")
#tasmota.cmd("SetOption1 1") # allow button multipress
#tasmota.cmd("SetOption13 1") # Allow immediate action on single button press
tasmota.cmd("SetOption73 1") # 1: detach buttons from relays
tasmota.cmd("ButtonDebounce 100") # Buttons Debounce 100ms
#tasmota.cmd("ButtonTopic 0") # Buttons trigger local rules 
tasmota.add_rule("Time#Minute", /-> nsp.set_clock()) # set rule to update clock every minute
tasmota.add_rule("Tele#Wifi#RSSI", set_wifi) # set rule to update wifi icon
tasmota.add_rule("wifi#disconnected", set_disconnect) # set rule to change wifi icon on disconnect
tasmota.add_rule("mqtt#disconnected", set_disconnect) # set rule to change wifi icon on disconnect
tasmota.add_rule("system#boot", /-> nsp.screeninit()) 
tasmota.add_rule("time#initialized", sync_weather)

tasmota.cmd("TelePeriod")
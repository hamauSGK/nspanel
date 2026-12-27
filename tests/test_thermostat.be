# Control, storage, MQTT state, display driver, Button1
import persist
var th = thermostat
var temp = tasmota.rules["Tele#ANALOG#Temperature1"]
var P = /-> tasmota.power[1]
temp(22.0) chk("Neustart: im Hystereseband bleibt Relais an", P())
temp(22.6) chk("Neustart: ueber Ausschaltschwelle geht Relais aus", !P())
tasmota.power[1]=false th.heating=false
tasmota.ms += 60000 temp(21.0) chk("Mindestpause sperrt", !P())
tasmota.ms += 200000 temp(21.6) chk("Hysterese: 21.6 bleibt aus", !P())
temp(21.4) chk("Hysterese: 21.4 heizt", P())
th.set_enabled(false) chk("Deaktivieren schaltet sofort aus", !P())
chk("Zustand gespeichert", persist.t_enabled == false)
tasmota.ms += 200000 temp(15.0) chk("Deaktiviert: 15 Grad bleibt aus", !P())
temp(9.0) chk("Deaktiviert: Frostschutz heizt", P())
tasmota.ms += 200000 temp(10.6) chk("Deaktiviert: Frostschutz endet", !P())
th.set_enabled(true)
tasmota.ms += 200000 temp(20.0) chk("Heizt vor Sensorausfall", P())
if classof(th)
  for i:1..900 th.every_second() end
  chk("Sensor 900 s alt: noch an", P())
  th.every_second() chk("Sensor 901 s alt: aus", !P())
  tasmota.ms += 200000 th.set_setpoint(25.0) chk("Sensorausfall: Sollwert schaltet nicht ein", !P())
  temp(-40.0) chk("Unplausibler Wert ignoriert", !P() && th.current_temp==20.0)
  temp(20.0) chk("Sensor zurueck: heizt", P())
  th.set_setpoint(22.0)
end
tasmota.ms += 200000 temp(23.0) chk("aus vor Ueberlauf", !P())
tasmota.ms += 2147483647 tasmota.ms += 10000
chk("millis-Differenz ist negativ (32 bit)", tasmota.ms - th.last_switch_time < 0)
temp(18.0) chk("Ueberlauf: heizt", P())
th.set_enabled(true)
tasmota.timers=[]
var n0=persist.saves
for i:0..9 th.set_setpoint(21.0+i*0.1) end
chk("Schnelle Folge: noch nicht gespeichert", persist.saves==n0)
tasmota.adv(4900) chk("4,9 s: noch nicht", persist.saves==n0)
tasmota.adv(200) chk("5,1 s: genau einmal gespeichert", persist.saves==n0+1)
var last = def () return json.load(mqtt.out[-1][1]) end
chk("0,1er-Sollwert im Status", string.find(mqtt.out[-1][1],'"setpoint":21.9')>=0)
chk("Status retained auf stat-Topic", mqtt.out[-1][0]=="stat/nspanel/THERMOSTAT" && mqtt.out[-1][2])
temp(20.04) chk("Temperatur gemeldet", string.find(mqtt.out[-1][1],'"current":20.0')>=0)
tasmota.power[1]=true tasmota.rules["Power2#State"](1) chk("Relais 2 gemeldet", last()["heating"]==true)
tasmota.power[1]=false tasmota.rules["Power2#State"](0) chk("Relais 2 aus gemeldet", last()["heating"]==false)
th.set_enabled(false) chk("Aus gemeldet", last()["enabled"]==false)
th.set_enabled(true) chk("An gemeldet", last()["enabled"]==true)
var nm=size(mqtt.out)
tasmota.rules["mqtt#connected"](1)
chk("Discovery + Status", size(mqtt.out)==nm+13 && mqtt.out[nm][0]=="homeassistant/climate/nspanel/config" && mqtt.out[nm][2])
chk("Discovery unter 1100 Byte: "+str(size(mqtt.out[nm][1])), size(mqtt.out[nm][1])<1100)
rx.push(nextion.encode("event,startup,54,eu")) nextion.every_100ms()
chk("joBr99-Treiber: Displaynachricht kommt als CustomRecv", tasmota.pub != nil && string.find(tasmota.pub,"event,startup,54,eu")>=0)
nextion.send("time~12:00") chk("joBr99-Treiber sendet", tx[-1]==nextion.encode("time~12:00"))
var b = tasmota.rules["Button1#State"]
var L = /-> tasmota.power[0]
tasmota.timers=[]
# Length of the pulse in steps of 50 ms
def pulse() var n=0 while L() && n<5000 tasmota.adv(50) n+=50 end return n end
b(10) chk("Button: Einzelklick 1,5 s", pulse()==1500)
tasmota.adv(600) b(11) chk("Button: Sperre nach dem Impuls", !L())
tasmota.adv(100) b(11) chk("Button: Doppelklick 0,5 s", pulse()==500)
tasmota.adv(700) b(10) tasmota.adv(800) b(10) b(11) chk("Button: Klick im Impuls aendert ihn nicht", pulse()==700)
tasmota.adv(700) for v:[3,12,13,15] b(v) end chk("Button: Halten und Mehrfachklick ohne Wirkung", !L())
tasmota.power[0]=true b(11) tasmota.adv(600) chk("Button: Impuls aus HA wird nicht verkuerzt", L())
tasmota.power[0]=false b(11) chk("Button: danach wieder frei", pulse()==500)
chk("Doppelklick-Erkennung aktiv", tasmota.cmds.find("SetOption13 0") != nil)
chk("TelePeriod 60", tasmota.cmds.find("TelePeriod 60") != nil)

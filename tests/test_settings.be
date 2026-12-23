# Defaults file, stored values, limits, discovery
import persist
var th=thermostat var ui=local_ui
var set=tasmota.cmdf["PanelSetting"]
def S(k,v) set("PanelSetting",1,k+" "+v) end
def last(topic) var r for m:mqtt.out if m[0]==topic r=m end end return r end
chk("Standardwerte aus Datei", settings.get("return_s")==5 && settings.get("dim_high")==80 && settings.get("hysteresis")==0.5)
chk("TelePeriod aus Einstellung", tasmota.cmds.find("TelePeriod 60")!=nil)
mqtt.out.clear() tasmota.rules["mqtt#connected"]()
var n=0 var big=0 for m:mqtt.out if string.find(m[0],"homeassistant/number/")==0 n+=1 var j=json.load(m[1]) if j==nil || !m[2] || j["device"]["identifiers"][0]!="nspanel_thermostat" n-=100 end if size(m[1])>big big=size(m[1]) end end end
chk("9 Zahlenfelder angemeldet, retained, groesste "+str(big), n==9)
chk("Schaltflaeche und Klima angemeldet", last("homeassistant/button/nspanel/defaults/config")!=nil && last("homeassistant/climate/nspanel/config")!=nil)
chk("Zustand retained, alle Werte", last("stat/nspanel/SETTINGS")[2] && size(json.load(last("stat/nspanel/SETTINGS")[1]))==9)
sent()
S("return_s","8") chk("Rueckkehr sofort am Display", has(sent(),"timeout~8") && json.load(last("stat/nspanel/SETTINGS")[1])["return_s"]==8)
S("dim_low","2") chk("Dunkel sofort", has(sent(),"dimmode~2~80~"))
S("dim_low","50") S("dim_high","20") chk("gedimmt nie >= hell", has(sent(),"dimmode~19~20~"))
S("dim_high","90.0") chk("Ganzzahl auch bei 90.0", has(sent(),"dimmode~50~90~"))
S("hysteresis","0.3") S("min_pause","5") chk("Hysterese und Pause wirken", near(th.hysteresis,0.3) && th.min_cycle_time==300000)
S("sensor_interval","30") chk("Messintervall", tasmota.cmds.find("TelePeriod 30")!=nil)
th.temp_offset=0.0 th.update_temperature(21.0) S("temp_offset","-1.5") chk("Korrektur sofort", near(th.current_temp,19.5))
tasmota.rules["Tele#ANALOG#Temperature1"](21.04) chk("Korrektur bei neuer Messung", near(th.current_temp,19.5))
S("temp_offset","-1.0") chk("Korrektur nicht doppelt", near(th.current_temp,20.0))
th.set_setpoint(10.0) S("frost_protection","12") chk("Frostschutz hebt Sollwert, Klima neu angemeldet", near(th.setpoint,12.0) && json.load(last("homeassistant/climate/nspanel/config")[1])["min_temp"]==12)
var before=json.dump(settings.values)
for x:["return_s 2","return_s 61","return_s abc","return_s ","foo 5","hysteresis 0","dim_low -1","min_pause null","temp_offset 9"] set("",1,x) end
chk("Ungueltiges aendert nichts", json.dump(settings.values)==before)
var sv=persist.saves tasmota.adv(6000) chk("Gesammelt gespeichert", persist.saves==sv+1)
persist.settings=json.load(json.dump(persist.settings))
var s2=classof(settings)() chk("Neustart: letzte Werte statt Datei", json.dump(s2.values)==before)
persist.settings={"return_s":999,"dim_s":"x"} s2=classof(settings)() chk("Kaputter Speicher: Datei gilt", s2.get("return_s")==5 && s2.get("dim_s")==10)
persist.settings={"return_s":7} s2=classof(settings)() chk("Nur Geaendertes hat Vorrang", s2.get("return_s")==7 && s2.get("dim_low")==5)
settings.reset() chk("Standardwerte laden", settings.get("return_s")==5 && th.min_cycle_time==180000 && near(th.temp_offset,0) && size(persist.settings)==0)
import os
var o=open("nspanel_defaults.json","r") var orig=o.read() o.close()
def wr(x) var f=open("nspanel_defaults.json","w") f.write(x) f.close() end
wr("{\"dim_low\": 12, \"dim_s\": 9999}") s2=classof(settings)() chk("Geaenderte Datei wird gelesen, Unsinn darin nicht", s2.get("dim_low")==12 && s2.get("dim_s")==10)
wr("{kaputt") s2=classof(settings)() chk("Kaputte Datei: eingebaute Werte", s2.get("dim_low")==5)
os.remove("nspanel_defaults.json") s2=classof(settings)() chk("Fehlende Datei: eingebaute Werte", s2.get("frost_protection")==10)
wr(orig)

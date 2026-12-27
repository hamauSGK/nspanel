# Local fallback, truncated messages, power symbol, return and dimming
import persist
var th = thermostat
tasmota.power[1]=false th.enabled=true th.setpoint=21.0 th.update_temperature(20.8)
var ui = local_ui
var pubs=[]
def field(r,n) for x:r if string.find(x,"entityUpd~")==0 return string.split(x,"~")[n] end end end
tx.clear()
ui.on_event("event,buttonPress2,screensaver,bExit,1") tasmota.adv(300) ui.from_backend("pageType~cardThermo") tasmota.adv(5000)
chk("HA da: Backend bedient, kein Eingriff", !ui.active && size(sent())==2)
ui.on_event("event,buttonPress2,iid.1,tempUpd,213") tasmota.adv(200) th.set_setpoint(21.3) ui.from_backend("entityUpd~x") tasmota.adv(5000)
chk("HA da: Sollwert nur ueber HA", !ui.active && th.setpoint==21.3) sent()
ui.on_event("event,buttonPress2,iid.1,tempUpd,215") tasmota.adv(100) ui.from_backend("time~12:00~") tasmota.adv(5000)
chk("App lebt, HA-Kern weg: Sollwert trotzdem gesetzt", !ui.active && th.setpoint==21.5) sent()
ui.on_event("event,buttonPress2,screensaver,bExit,1") tasmota.adv(2100)
var r=sent()
chk("Ausfall: Karte erscheint nach 2 s", ui.active && has(r,"pageType~cardThermo"))
chk("Isttemperatur Feld 15", field(r,15)=="20.8 °C")
chk("Sollwert Feld 16", field(r,16)=="215")
chk("Min/Max/Schritt Felder 18-20", field(r,18)=="100" && field(r,19)=="300" && field(r,20)=="1")
chk("Tasten Felder 29-32 und 41-44", field(r,32)=="off" && field(r,44)=="heat" && field(r,43)=="1")
chk("Texte 53,54,56, Detail 58", field(r,53)=="Aktuell" && field(r,54)=="Zustand" && field(r,56)=="\xEE\x94\x83" && field(r,57)=="" && field(r,58)=="1")
var bad=0 for v:100..300 ui.on_event("event,buttonPress2,t,tempUpd,"+str(v)) if field(sent(),16)!=str(v) bad+=1 end end
chk("100..300 Zehntel ohne Rundungsfehler", bad==0)
ui.on_event("event,buttonPress2,t,hvac_action,off") chk("Ausschalten", !th.enabled && field(sent(),17)=="Aus")
ui.on_event("event,buttonPress2,t,hvac_action,heat") chk("Einschalten", th.enabled) sent()
ui.on_event("event,sleepReached,cardThermo") r=sent() chk("Zurueck zum Hauptbildschirm", has(r,"pageType~screensaver") && has(r,"Raum 20.8"))
ui.on_event("event,startup,55,eu") r=sent() chk("Panel startet ohne HA", has(r,"timeout~5") && has(r,"pageType~screensaver"))
tasmota.pub=nil ui.from_backend("time~12:01~")
chk("HA zurueck: Backend wird neu gestartet", !ui.active && tasmota.pub!=nil && string.find(tasmota.pub,"event,startup")>=0)
sent() ui.from_backend("pageType~screensaver") chk("danach normaler Betrieb", size(sent())==1)
sent()
ui.on_event("event,buttonPress2,t,tempUpd,300") th.set_setpoint(30.0) tasmota.adv(5000) ui.on_event("event,buttonPress2,t,tempUpd,300") tasmota.adv(5000)
chk("Tipp an der Obergrenze loest keinen Notbetrieb aus", !ui.active)
ui.on_event("event,buttonPress2,screensaver,swipeLeft") tasmota.adv(5000) chk("Wischen auch nicht", !ui.active)
ui.on_event("event,buttonPress2,t,hvac_action,off") tasmota.adv(2100) chk("Aus ohne HA nach 2 s", !th.enabled)
sent() tasmota.adv(150000) ui.every_minute() r=sent() chk("Ohne Lebenszeichen nach 2,5 min: Uhr lokal", ui.active && has(r,"time~09:05~Raum") && has(r,"date~03.01.2027"))
tasmota.rules["CustomRecv"]("event,buttonPress2,screensaver,bExit,1") chk("Regel CustomRecv verbunden", has(sent(),"pageType~cardThermo"))
sent() tasmota.pub=nil ui.on_event("event,buttonPress2,,button") r=sent()
chk("Wischen im Notbetrieb: Uhr lokal, nichts an App", ui.active && ui.page=="screensaver" && has(r,"pageType~screensaver") && has(r,"time~") && tasmota.pub==nil)
ui.from_backend("time~12:01~") ui.from_backend("pageType~cardThermo") tasmota.pub=nil sent() ui.on_event("event,buttonPress2,,button")
chk("Wischen mit App meldet sleepReached", !ui.active && size(sent())==0 && tasmota.pub!=nil && string.find(tasmota.pub,"event,sleepReached,cardThermo")>=0)

# truncated messages
th.set_enabled(true) th.set_setpoint(21.0) sent()
ui.active=true
for m:["he","h","hea","","of","heatX"] ui.on_event("event,buttonPress2,t,hvac_action,"+m) end
chk("Abgeschnittenes hvac_action aendert nichts (Notbetrieb)", th.enabled)
for m:["2","26","","1"] ui.on_event("event,buttonPress2,t,tempUpd,"+m) end
chk("Abgeschnittenes tempUpd aendert nichts", th.setpoint==21.0)
ui.active=false
ui.on_event("event,buttonPress2,t,hvac_action,he") tasmota.adv(2100) chk("Abgeschnitten mit HA: bleibt an", th.enabled && !ui.active)
th.set_enabled(false) ui.on_event("event,buttonPress2,t,hvac_action,of") tasmota.adv(2100) chk("Abgeschnitten: bleibt aus", !th.enabled)
# power symbol
ui.active=true
def pw(r) return field(r,30)+"/"+field(r,31)+"/"+field(r,32) end
sent() ui.send_card() r=sent() chk("Aus: rot, Druck schaltet ein", pw(r)=="61958/1/heat" && field(r,43)=="0" && field(r,44)=="heat")
ui.on_event("event,buttonPress2,t,hvac_action,heat") r=sent() chk("An: gruen, Druck schaltet aus", pw(r)=="19818/1/off" && field(r,43)=="1" && th.enabled)
ui.active=false
var app="entityUpd~Heizung~delete~~~~~~delete~~~~~~iid.X~21.2 °C~262~Heizung~100~300~1~~~~~~~~~I~35921~%s~off~~~~~~~~~J~64512~%s~heat~~~~~~~~~A~B~C~D~~1"
ui.from_backend(string.format(app,"0","1")) r=sent() chk("App-Karte an: gruen, sonst unveraendert", pw(r)=="19818/1/off" && size(string.split(r[0],"~"))==size(string.split(app,"~")) && field(r,16)=="262" && field(r,58)=="1" && field(r,41)=="J")
ui.from_backend(string.format(app,"1","0")) chk("App-Karte aus: rot", pw(sent())=="61958/1/heat")
var w="weatherUpdate~text~x~~1~F~3.2°C" ui.from_backend(w) chk("Andere Nachrichten unveraendert", sent()[0]==w)
# return and dimming
ui.from_backend("timeout~20") chk("Rueckkehr 5 s", sent()[0]=="timeout~5")
ui.from_backend("dimmode~20~80~6371~~0") chk("Helligkeit ersetzt", sent()[0]=="dimmode~5~80~6371~~0")
ui.from_backend("pageType~cardThermo") sent() tasmota.adv(60000) chk("Auf der Karte kein Dimmen durch Skript", size(sent())==0)
ui.on_event("event,sleepReached,cardThermo") ui.from_backend("pageType~screensaver") r=sent()
chk("Uhr erscheint hell, erst dimmode dann Seite", size(r)==2 && r[0]=="dimmode~79~80~6371~~0" && r[1]=="pageType~screensaver")
ui.on_event("event,renderCurrentPage") tasmota.adv(200) chk("Nach dem Notbetrieb keine veraltete Zeit", size(sent())==0)
tasmota.adv(4700) var a=size(sent()) tasmota.adv(200) r=sent()
chk("5 s spaeter dunkel (10 s nach Eingabe)", a==0 && size(r)==1 && r[0]=="dimmode~5~80~6371~~0")
ui.on_event("event,buttonPress2,screensaver,swipeLeft") a=sent() tasmota.adv(9900) var c=size(sent()) tasmota.adv(200) r=sent()
chk("Wischen auf der Uhr: 10 s hell", a[0]=="dimmode~79~80~6371~~0" && c==0 && r[0]=="dimmode~5~80~6371~~0")
ui.from_backend("pageType~screensaver") chk("Uhr neu aufgebaut: bleibt dunkel", size(sent())==1)
ui.on_event("event,buttonPress2,screensaver,bExit,1") ui.from_backend("pageType~cardThermo") sent() tasmota.adv(11000) chk("Karte offen: Dimmtimer geloescht", size(sent())==0)
ui.active=true ui.on_event("event,buttonPress2,,button") sent() tasmota.adv(9900) a=size(sent()) tasmota.adv(200) chk("Zurueckwischen im Notbetrieb: 10 s hell, dann dunkel", a==0 && has(sent(),"dimmode~5~"))
# room temperature on the clock
ui.active=false ui.from_backend("time~12:05~21.4°C") ui.from_backend("pageType~screensaver") sent()
ui.on_event("event,renderCurrentPage") r=sent() chk("Raumtemperatur sofort wieder da", size(r)==1 && r[0]=="time~12:05~21.4°C")
var i1="statusUpdate~~1~~2~~"
for k:1..2 ui.from_backend(w) ui.from_backend(i1) end r=sent() chk("Wetter und Symbole nur einmal", size(r)==2 && r[0]==w && r[1]==i1)
ui.from_backend("statusUpdate~~3~~2~~") chk("Geaendertes Symbol geht durch", size(sent())==1)
ui.from_backend(i1) chk("Zurueck zum alten Symbol geht durch", size(sent())==1)
ui.from_backend("pageType~screensaver") sent() ui.from_backend(w) ui.from_backend(i1) chk("Nach Seitenwechsel wieder gesendet", size(sent())==2)
ui.from_backend("pageType~cardThermo") sent() ui.on_event("event,renderCurrentPage") chk("Auf der Karte keine Zeitnachricht", size(sent())==0)
ui.active=true ui.show("screensaver") sent() ui.on_event("event,renderCurrentPage") chk("Notbetrieb: keine Zeitnachricht der App", size(sent())==0)
ui.from_backend("time~12:06~") ui.from_backend("pageType~screensaver") sent() ui.from_backend(w) ui.from_backend(i1) chk("Nach dem Notbetrieb: Wetter und Symbole gesendet", size(sent())==2)

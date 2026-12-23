# Simulated Tasmota for the tests
import string
class Driver end
class T
  var ms, power, timers, rules, cmds, cmdf
  def init() self.cmdf={} self.ms=5000 self.power=[false,false] self.timers=[] self.rules={} self.cmds=[] end
  def cmd(c)
    self.cmds.push(c)
    if string.find(c,"Power")==0 self.power[int(c[5..5])-1] = string.find(c,"ON")>0 end
    return {"DeviceName":"x","Topic":"nspanel"}
  end
  var pub def publish_result(a,b) self.pub=a end
  def get_option(i) return 0 end
  def add_driver(d) end
  def add_rule(k,f) self.rules[k]=f end
  def add_cmd(k,f) self.cmdf[k]=f end
  def millis(d) return self.ms + (d ? d : 0) end
  def get_power() return self.power.copy() end
  def set_timer(d,f,id) self.timers.push([self.ms+d,f,id]) end
  def remove_cmd(k) end def resp_cmnd_done() end def resp_cmnd(x) self.pub=x end def rtc() return {"local":0} end def time_dump(x) return {"hour":9,"min":5,"day":3,"month":1,"year":2027} end
  def remove_timer(id)
    var i=0
    while i<size(self.timers) if self.timers[i][2]==id self.timers.remove(i) else i+=1 end end
  end
  def adv(d)
    self.ms += d
    var i=0
    while i<size(self.timers)
      if self.timers[i][0]-self.ms<=0 var f=self.timers[i][1] self.timers.remove(i) f() else i+=1 end
    end
  end
end
var rx=[] var tx=[]
class serial static SERIAL_8N1=0 def init(a,b,c,d) end def write(b) tx.push(b) end def available() return size(rx) end def read() return rx.pop(0) end end
class webclient end
class tcpclient end
var log = def (a,b) end
var tasmota = T()
tasmota.power[1] = true   # relay restored at boot
var load = def (f) compile(f,"file")() end
import mqtt
import json
import math

var fails = 0
def chk(n,c) if !c fails+=1 end print((c ? "ok   " : "FAIL ")+n) end
def near(a,b) return a-b<0.01 && b-a<0.01 end
# messages sent to the display since the last call
def sent() var r=[] for b:tx r.push(b[4..-3].asstring()) end tx.clear() return r end
def has(r,s) for x:r if string.find(x,s)>=0 return true end end return false end

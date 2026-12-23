# Stub of the Tasmota module
var m = module("mqtt")
m.out = []
m.publish = def (t,p,r) m.out.push([t,p,r]) end
return m

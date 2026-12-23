# Stub of the Tasmota module
import introspect
var m = module("persist")
m.saves = 0
m.has = def (k) return introspect.contains(m, k) end
m.find = def (k) return introspect.get(m, k) end
m.save = def () m.saves += 1 end
return m

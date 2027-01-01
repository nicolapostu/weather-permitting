class_name ElementDef
extends RefCounted
## One of the six weather elements (DESIGN 4). Its temper multiplies every mood
## gain, and it is the licence a permit grants.

var id: String = ""
var name_key: String = ""
var temper: float = 0.0
## Wind speed this element carries, in metres per second; 0 for elements that
## do not blow. Breeze pushes clouds through their drag term.
var wind_mps: float = 0.0

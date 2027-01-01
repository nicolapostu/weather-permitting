class_name TicketTemplateDef
extends RefCounted
## One way a ticket can be completed (DESIGN 7). goal says which fields apply:
##   wet, dry, ice, snow, fog  share (and hold_s where the goal is held)
##   wind, rainbow             hold_s
##   strike                    strikes_min and strikes_max
##   live                      nothing more
##   collection                stray_solo and stray_coop, cloud size ids

var id: String = ""
var name_key: String = ""
var goal: String = ""
var share: float = 0.0
var hold_s: float = 0.0
var strikes_min: int = 0
var strikes_max: int = 0
var stray_solo: String = ""
var stray_coop: String = ""

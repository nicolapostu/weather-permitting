class_name TicketLineDef
extends RefCounted
## One written request. It belongs to a template or to a stand-alone keep
## condition, never both. text_key points into content/strings/en.csv.

var id: String = ""
var address_id: String = ""
var template_id: String = ""
var keep_id: String = ""
## Smallest cloud size id (s, m or l) that can do this line.
var min_cloud: String = ""
var text_key: String = ""

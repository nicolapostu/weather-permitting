class_name TicketDefs
extends RefCounted
## content/tickets.json: templates, keep conditions, written lines, and the
## shift rules that say how many tickets a team gets and what they pay.

class Shift:
	extends RefCounted
	## The clock of one shift (DESIGN 3).

	var length_s: float = 0.0
	var ticket_arrivals_s: Array[float] = []
	var closing_bell_s: float = 0.0
	var results_max_s: float = 0.0
	var shifts_per_week: int = 0
	var inspection_shift: int = 0


class PlayerRules:
	extends RefCounted
	## One row of the player-count table (DESIGN 3).

	var players: int = 0
	var tickets: int = 0
	var pay_multiplier: float = 0.0
	var largest_cloud: String = ""


var templates: Array[TicketTemplateDef] = []
var keeps: Array[KeepConditionDef] = []
var lines: Array[TicketLineDef] = []
var shift: Shift = null
var players: Array[PlayerRules] = []


func template(id: String) -> TicketTemplateDef:
	for template_def: TicketTemplateDef in templates:
		if template_def.id == id:
			return template_def
	return null


func keep(id: String) -> KeepConditionDef:
	for keep_def: KeepConditionDef in keeps:
		if keep_def.id == id:
			return keep_def
	return null


func rules_for(player_count: int) -> PlayerRules:
	for rules: PlayerRules in players:
		if rules.players == player_count:
			return rules
	return null

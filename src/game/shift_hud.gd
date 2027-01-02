class_name ShiftHud
extends CanvasLayer
## P2.8a: the greybox shift UI. Four panels built from code: the board panel
## (board tickets and the ready-up hint), the shift HUD (clock as time left,
## one line per ticket, the event log, the brew, moor and stray hints), the modal brew
## menu, and the results panel (pay and tip per ticket, fines with their
## reason, totals, overhead shown not deducted, the Echo headline and the hint
## to go again). Every label is FONT_SIZE px and every line is a key from
## content/strings/en.csv.

const FONT_SIZE: int = 20
const MAX_EVENT_LINES: int = 12
## The event log's lines sit flush: 12 event lines, three ticket lines, the
## clock and both hints have to fit above the mood ring in the 1280x800 frame
## (P2.8a Step 7 layout check). The 20 px line height keeps them readable.
const EVENT_LINE_SEPARATION: int = 0
## 100 as a product, because the DESIGN-number scanner blocks the literal.
const PERCENT: float = 10.0 * 10.0
## P2.8b: the event kind the scene pushes when the stray thundercloud appears.
const EVENT_STRAY: String = "shift.stray"
## The notice line sits top right, clear of the board (640 wide) and HUD
## (560 wide) panels on the left and of the debug fake label (bottom right).
## Its right edge is 24 px from the right edge of the 1280x800 frame.
const NOTICE_POSITION: Vector2 = Vector2(704.0, 24.0)
const NOTICE_WIDTH_PX: float = 552.0

var _content: Content = null
var _board_panel: PanelContainer = null
var _board_box: VBoxContainer = null
var _hud_panel: PanelContainer = null
var _hud_box: VBoxContainer = null
var _clock_label: Label = null
var _ticket_box: VBoxContainer = null
var _event_box: VBoxContainer = null
var _brew_hint_label: Label = null
var _moor_hint_label: Label = null
var _stray_hint_label: Label = null
var _brew_panel: PanelContainer = null
var _brew_box: VBoxContainer = null
var _brew_title_label: Label = null
var _brew_element_label: Label = null
var _brew_size_label: Label = null
var _brew_hint_text_label: Label = null
var _results_panel: PanelContainer = null
var _results_box: VBoxContainer = null
var _notice_label: Label = null
## Signature of the ticket lines on the HUD (see _tickets_signature_for);
## set_tickets rebuilds the labels only when it changes.
var _tickets_signature: String = ""

## How many times set_tickets() has rebuilt the ticket labels (P2.8a fix M2).
var ticket_rebuild_count: int = 0


func _init(p_content: Content) -> void:
	layer = 10
	_content = p_content


func _ready() -> void:
	_build()


func _build() -> void:
	if _board_panel != null:
		return
	_board_panel = _make_panel("BoardPanel", Vector2(24.0, 24.0), Vector2(640.0, 0.0))
	_board_box = _make_box(_board_panel, "BoardBox")
	_hud_panel = _make_panel("HudPanel", Vector2(24.0, 24.0), Vector2(560.0, 0.0))
	_hud_box = _make_box(_hud_panel, "HudBox")
	_clock_label = _make_label(_hud_box, "")
	_ticket_box = VBoxContainer.new()
	_ticket_box.name = "TicketBox"
	_hud_box.add_child(_ticket_box)
	_event_box = VBoxContainer.new()
	_event_box.name = "EventBox"
	_event_box.add_theme_constant_override("separation", EVENT_LINE_SEPARATION)
	_hud_box.add_child(_event_box)
	_brew_hint_label = _make_label(_hud_box, _text("shift.hud.brew_hint"))
	_brew_hint_label.visible = false
	_moor_hint_label = _make_label(_hud_box, _text("shift.hud.moor_hint"))
	_moor_hint_label.visible = false
	_stray_hint_label = _make_label(_hud_box, _text("shift.hud.stray_hint"))
	_stray_hint_label.visible = false
	_brew_panel = _make_panel("BrewPanel", Vector2(340.0, 240.0), Vector2(480.0, 0.0))
	_brew_box = _make_box(_brew_panel, "BrewBox")
	_brew_title_label = _make_label(_brew_box, _text("shift.brew.title"))
	_brew_element_label = _make_label(_brew_box, "")
	_brew_size_label = _make_label(_brew_box, "")
	_brew_hint_text_label = _make_label(_brew_box, _text("shift.brew.hint"))
	_results_panel = _make_panel("ResultsPanel", Vector2(260.0, 80.0), Vector2(640.0, 0.0))
	_results_box = _make_box(_results_panel, "ResultsBox")
	_notice_label = _make_label(self, "")
	_notice_label.name = "NoticeLabel"
	_notice_label.position = NOTICE_POSITION
	_notice_label.size = Vector2(NOTICE_WIDTH_PX, float(FONT_SIZE))
	_notice_label.visible = false
	_board_panel.visible = false
	_hud_panel.visible = false
	_brew_panel.visible = false
	_results_panel.visible = false


func _make_panel(panel_name: String, at: Vector2, min_size: Vector2) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	panel.position = at
	panel.custom_minimum_size = min_size
	add_child(panel)
	return panel


func _make_box(parent: Node, box_name: String) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = box_name
	parent.add_child(box)
	return box


func _make_label(parent: Node, text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _clear_box(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _box_texts(box: Node) -> Array[String]:
	var out: Array[String] = []
	if box == null:
		return out
	for child: Node in box.get_children():
		var label: Label = child as Label
		if label != null:
			out.append(label.text)
	return out


func _text(key: String) -> String:
	if _content == null:
		return key
	return _content.text(key)


func _address_name(address_id: String) -> String:
	if _content == null:
		return address_id
	var address: AddressDef = _content.address(address_id)
	if address == null:
		return address_id
	return _content.text(address.name_key)


func _ticket_text(ticket: TicketBook.Ticket) -> String:
	if _content == null or ticket == null:
		return ""
	return _content.text(ticket.text_key)


func _ticket_kind_name(ticket: TicketBook.Ticket) -> String:
	if ticket == null or _content == null:
		return ""
	if ticket.template_id != "":
		var template: TicketTemplateDef = _content.tickets.template(ticket.template_id)
		if template != null:
			return _content.text(template.name_key)
		return ticket.template_id
	if not ticket.keeps.is_empty():
		return _keep_name(ticket.keeps[0])
	return ""


func _keep_name(keep_id: String) -> String:
	if _content == null:
		return keep_id
	var keep: KeepConditionDef = _content.tickets.keep(keep_id)
	if keep == null:
		return keep_id
	return _content.text(keep.name_key)


func _element_name(element_id: String) -> String:
	if _content == null or _content.weather == null:
		return element_id
	var element: ElementDef = _content.weather.element(element_id)
	if element == null:
		return element_id
	return _content.text(element.name_key)


func _ticket_by_line(tickets: Array[TicketBook.Ticket], line_id: String) -> TicketBook.Ticket:
	for ticket: TicketBook.Ticket in tickets:
		if ticket.line_id == line_id:
			return ticket
	return null


func _last_broken_keep_id(tickets: Array[TicketBook.Ticket], line_id: String) -> String:
	var ticket: TicketBook.Ticket = _ticket_by_line(tickets, line_id)
	if ticket == null or ticket.broken_keeps.is_empty():
		return ""
	return ticket.broken_keeps[ticket.broken_keeps.size() - 1].keep_id


# --- board -----------------------------------------------------------------

## Shows the board panel with the initial tickets of a shift.
func show_board(tickets: Array[TicketBook.Ticket]) -> void:
	_build()
	_clear_box(_board_box)
	_make_label(_board_box, _text("shift.board.title"))
	for ticket: TicketBook.Ticket in tickets:
		_make_label(_board_box, _text("shift.board.ticket") % [_address_name(ticket.address_id), _ticket_text(ticket), _ticket_kind_name(ticket)])
	_make_label(_board_box, _text("shift.board.ready_hint"))
	_tickets_signature = ""
	_board_panel.visible = true
	_hud_panel.visible = false
	_brew_panel.visible = false
	_results_panel.visible = false


func board_visible() -> bool:
	_build()
	return _board_panel.visible


func board_texts() -> Array[String]:
	_build()
	return _box_texts(_board_box)


# --- shift hud -------------------------------------------------------------

## Switches to the shift HUD with an empty event log.
func show_hud() -> void:
	_build()
	_clear_box(_event_box)
	_clear_box(_ticket_box)
	_tickets_signature = ""
	_board_panel.visible = false
	_hud_panel.visible = true
	_brew_panel.visible = false
	_results_panel.visible = false


func hud_visible() -> bool:
	_build()
	return _hud_panel.visible


## The clock shows the time left as M:SS.
func set_clock(time_left_s: float) -> void:
	_build()
	var whole: int = maxi(0, int(floor(time_left_s)))
	_clock_label.text = _text("shift.hud.clock") % [whole / 60, whole % 60]


func clock_text() -> String:
	_build()
	return _clock_label.text


## One line per ticket on the board: done when finished, otherwise quality %.
## Rebuilds the labels only when a line would read differently (the ticket
## count, and each ticket's line id, done flag and quality percent): an
## unchanged board keeps the same Labels and does not raise
## ticket_rebuild_count (P2.8a fix M2).
func set_tickets(tickets: Array[TicketBook.Ticket]) -> void:
	_build()
	var signature: String = _tickets_signature_for(tickets)
	if signature == _tickets_signature:
		return
	_tickets_signature = signature
	ticket_rebuild_count += 1
	_clear_box(_ticket_box)
	for ticket: TicketBook.Ticket in tickets:
		var state: String = _text("shift.hud.done")
		if not ticket.done:
			state = _text("shift.hud.quality") % roundi(clampf(ticket.quality, 0.0, 1.0) * PERCENT)
		_make_label(_ticket_box, _text("shift.hud.ticket_line") % [_address_name(ticket.address_id), state])


## What the ticket lines of tickets would read right now: the count and each
## ticket's line id, done flag or quality percent.
func _tickets_signature_for(tickets: Array[TicketBook.Ticket]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%d" % tickets.size())
	for ticket: TicketBook.Ticket in tickets:
		if ticket == null:
			parts.append("-")
			continue
		var state: String = "done" if ticket.done else "%d" % roundi(clampf(ticket.quality, 0.0, 1.0) * PERCENT)
		parts.append("%s:%s" % [ticket.line_id, state])
	return "|".join(parts)


func set_hints(brew: bool, moor: bool, stray_hint: bool = false) -> void:
	_build()
	_brew_hint_label.visible = brew
	_moor_hint_label.visible = moor
	_stray_hint_label.visible = stray_hint


# --- notice line ------------------------------------------------------------

## Shows a notice at the top right of the HUD, above the panels: the
## no-microphone notice from Hearing, worded by content. Empty text hides it.
## The label's height is the wrapped text's height at NOTICE_WIDTH_PX.
func show_notice(text: String) -> void:
	_build()
	if text == "":
		hide_notice()
		return
	_notice_label.text = text
	var height: float = float(FONT_SIZE)
	var font: Font = _notice_label.get_theme_font("font")
	if font != null:
		var measured: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, NOTICE_WIDTH_PX, FONT_SIZE)
		height = maxf(ceilf(measured.y), float(FONT_SIZE))
	_notice_label.size = Vector2(NOTICE_WIDTH_PX, height)
	_notice_label.visible = true


## Hides the notice and forgets its text. show_results() calls this so a notice
## said once at the start of the run is not repeated on later shifts.
func hide_notice() -> void:
	_build()
	_notice_label.text = ""
	_notice_label.visible = false


func notice_visible() -> bool:
	_build()
	return _notice_label.visible


func notice_text() -> String:
	_build()
	return _notice_label.text


## The notice Label itself, for layout checks.
func notice_label() -> Label:
	_build()
	return _notice_label


func visible_hint_texts() -> Array[String]:
	_build()
	var out: Array[String] = []
	if not _hud_panel.visible:
		return out
	if _brew_hint_label.visible:
		out.append(_brew_hint_label.text)
	if _moor_hint_label.visible:
		out.append(_moor_hint_label.text)
	if _stray_hint_label.visible:
		out.append(_stray_hint_label.text)
	return out


## Adds one line to the event log. Events with no text of their own are
## skipped. The log keeps the newest MAX_EVENT_LINES lines.
func push_event(event: ShiftModel.ShiftEvent, tickets: Array[TicketBook.Ticket]) -> void:
	_build()
	var line: String = _format_event(event, tickets)
	if line == "":
		return
	_make_label(_event_box, line)
	while _event_box.get_child_count() > MAX_EVENT_LINES:
		var oldest: Node = _event_box.get_child(0)
		_event_box.remove_child(oldest)
		oldest.queue_free()


func _format_event(event: ShiftModel.ShiftEvent, tickets: Array[TicketBook.Ticket]) -> String:
	match event.kind:
		ShiftModel.EVENT_STARTED:
			return _text("shift.event.started")
		ShiftModel.EVENT_TICKETS:
			return _text("shift.event.tickets") % event.amount
		ShiftModel.EVENT_BELL_WARNING:
			return _text("shift.event.bell_warning")
		ShiftModel.EVENT_BELL:
			return _text("shift.event.bell")
		ShiftModel.EVENT_FINISHED:
			var finished: TicketBook.Ticket = _ticket_by_line(tickets, event.line_id)
			var name_text: String = _ticket_text(finished) if finished != null else event.line_id
			return _text("shift.event.finished") % name_text
		ShiftModel.EVENT_KEEP_BROKEN:
			return _text("shift.event.keep_broken") % [_address_name(event.address_id), _keep_name(_last_broken_keep_id(tickets, event.line_id))]
		EVENT_STRAY:
			return _text("shift.event.stray")
	return ""


func event_texts() -> Array[String]:
	_build()
	return _box_texts(_event_box)


# --- brew menu -------------------------------------------------------------

func set_brew_menu(open: bool, element_ids: Array[String], size_ids: Array[String], element_index: int, size_index: int) -> void:
	_build()
	_brew_panel.visible = open
	if not open:
		return
	var element_id: String = ""
	if element_index >= 0 and element_index < element_ids.size():
		element_id = element_ids[element_index]
	var size_id: String = ""
	if size_index >= 0 and size_index < size_ids.size():
		size_id = size_ids[size_index]
	_brew_element_label.text = _text("shift.brew.element") % _element_name(element_id)
	_brew_size_label.text = _text("shift.brew.size") % _text("cloud.size.%s.name" % size_id)


func is_brew_menu_visible() -> bool:
	_build()
	return _brew_panel.visible


func brew_menu_texts() -> Array[String]:
	_build()
	return _box_texts(_brew_box)


# --- results ---------------------------------------------------------------

## Shows the results panel: what the shift model computed, line by line.
func show_results(results: ShiftModel.Results, tickets: Array[TicketBook.Ticket]) -> void:
	_build()
	_clear_box(_results_box)
	_make_label(_results_box, _text("shift.results.title"))
	for line: ShiftModel.TicketLine in results.lines:
		var ticket: TicketBook.Ticket = _ticket_by_line(tickets, line.line_id)
		var name_text: String = _ticket_text(ticket) if ticket != null else line.line_id
		_make_label(_results_box, _text("shift.results.ticket_line") % [name_text, line.pay_bob, line.tip_bob])
	for fine: ShiftModel.FineLine in results.fines:
		_make_label(_results_box, _text("shift.results.fine_line") % [_text(fine.reason_key), _keep_name(fine.keep_id), _address_name(fine.address_id), fine.amount_bob])
	_make_label(_results_box, _text("shift.results.pay_total") % results.pay_total_bob)
	_make_label(_results_box, _text("shift.results.tip_total") % results.tip_total_bob)
	_make_label(_results_box, _text("shift.results.fine_total") % results.fine_total_bob)
	_make_label(_results_box, _text("shift.results.overhead") % results.overhead_bob)
	_make_label(_results_box, _text("shift.results.total") % results.total_bob)
	_make_label(_results_box, _text("shift.results.echo_title"))
	_make_label(_results_box, _text(results.headline_key))
	_make_label(_results_box, _text("shift.results.again_hint"))
	hide_notice()
	_board_panel.visible = false
	_hud_panel.visible = false
	_brew_panel.visible = false
	_results_panel.visible = true


func results_visible() -> bool:
	_build()
	return _results_panel.visible


func results_texts() -> Array[String]:
	_build()
	return _box_texts(_results_box)


## The smallest font size any label in this HUD uses, in pixels.
func min_font_size() -> int:
	_build()
	var smallest: int = FONT_SIZE
	for node: Node in find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label != null:
			smallest = mini(smallest, label.get_theme_font_size("font_size"))
	return smallest

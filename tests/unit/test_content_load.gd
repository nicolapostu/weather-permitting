extends GutTest
## P1.1: the real content/ loads into typed definitions carrying the values in
## docs/DESIGN.md.

var _result: ContentLoadResult = null
var _content: Content = null


func before_all() -> void:
	_result = ContentLoader.load_all()
	_content = _result.content


func test_content_loads_without_errors() -> void:
	assert_eq(_result.errors.size(), 0, "load errors: %s" % [_result.messages()])
	assert_true(_result.is_ok())
	assert_not_null(_content)


func test_definitions_are_the_typed_classes() -> void:
	assert_true(_content.weather is WeatherDef)
	assert_true(_content.weather.mood is MoodDef)
	assert_true(_content.tickets is TicketDefs)
	assert_true(_content.tuning is TuningDef)
	for blend: BlendDef in _content.blends:
		assert_true(blend is BlendDef)
	for address: AddressDef in _content.addresses:
		assert_true(address is AddressDef)


func test_weather_elements_and_temper() -> void:
	var expected: Array[String] = ["drizzle", "breeze", "sun", "frost", "fog", "thunder"]
	var tempers: Array[float] = [1.0, 1.1, 0.7, 0.9, 0.6, 1.5]
	var elements: Array[ElementDef] = _content.weather.elements
	assert_eq(elements.size(), 6)
	for index: int in expected.size():
		assert_eq(elements[index].id, expected[index])
		assert_almost_eq(elements[index].temper, tempers[index], 0.0001)
		assert_eq(_content.text(elements[index].name_key), expected[index].capitalize())
	assert_null(_content.weather.element("snow"))


func test_mood_bands_and_going_off() -> void:
	var mood: MoodDef = _content.weather.mood
	assert_not_null(mood)
	if mood == null:
		return
	assert_eq(mood.min_value, 0)
	assert_eq(mood.max_value, 100)
	assert_eq(mood.bands.size(), 3)
	assert_eq(mood.bands[0].id, "calm")
	assert_eq(mood.bands[0].low, 0)
	assert_eq(mood.bands[0].high, 39)
	assert_eq(mood.bands[1].id, "uneasy")
	assert_eq(mood.bands[1].low, 40)
	assert_eq(mood.bands[1].high, 69)
	assert_eq(mood.bands[2].id, "upset")
	assert_eq(mood.bands[2].low, 70)
	assert_eq(mood.bands[2].high, 99)
	assert_eq(mood.band_for(39).id, "calm")
	assert_eq(mood.band_for(40).id, "uneasy")
	assert_eq(mood.band_for(69).id, "uneasy")
	assert_eq(mood.band_for(70).id, "upset")
	assert_eq(mood.band_for(99).id, "upset")
	assert_null(mood.band_for(100))
	assert_eq(mood.goes_off_at, 100)
	assert_almost_eq(mood.release_share, 0.4, 0.0001)
	assert_almost_eq(mood.release_s, 4.0, 0.0001)
	assert_eq(mood.thunder_strikes, 3)
	assert_eq(mood.after_goes_off, 30)


func test_blends_are_fifteen_pairs_nine_at_launch() -> void:
	assert_eq(_content.blends.size(), 15)
	var launch_count: int = 0
	var pair_keys: Dictionary[String, bool] = {}
	for blend: BlendDef in _content.blends:
		assert_eq(blend.elements.size(), 2)
		if blend.launch:
			launch_count += 1
		var first: String = blend.elements[0]
		var second: String = blend.elements[1]
		if second < first:
			var swap: String = first
			first = second
			second = swap
		var key: String = "%s|%s" % [first, second]
		assert_false(pair_keys.has(key), "pair repeated: %s" % key)
		pair_keys[key] = true
		assert_true(blend.has_element(blend.elements[0]))
		assert_ne(_content.text(blend.name_key), "")
		assert_ne(_content.text(blend.quirk_key), "")
	assert_eq(launch_count, 9)
	assert_eq(pair_keys.size(), 15)
	var squall: BlendDef = _content.blend("squall")
	assert_not_null(squall)
	if squall == null:
		return
	assert_eq(squall.elements[0], "drizzle")
	assert_eq(squall.elements[1], "breeze")
	assert_true(squall.launch)
	assert_eq(_content.text(squall.name_key), "Squall")
	assert_eq(_content.text(squall.quirk_key), "Sideways rain, gets through windows")
	var twister: BlendDef = _content.blend("twister")
	assert_false(twister.launch)
	assert_eq(_content.text(twister.name_key), "Twister")
	var thundersnow: BlendDef = _content.blend("thundersnow")
	assert_true(thundersnow.launch)
	assert_null(_content.blend("fogbow_extra"))


func test_ticket_templates_carry_the_design_thresholds() -> void:
	var templates: Array[TicketTemplateDef] = _content.tickets.templates
	assert_eq(templates.size(), 10)
	_assert_template("soak", "wet", 0.7, 5.0, 0, 0)
	_assert_template("dry", "dry", 0.9, 0.0, 0, 0)
	_assert_template("freeze", "ice", 0.7, 0.0, 0, 0)
	_assert_template("snow", "snow", 0.7, 0.0, 0, 0)
	_assert_template("fog_in", "fog", 0.7, 30.0, 0, 0)
	_assert_template("wind", "wind", 0.0, 30.0, 0, 0)
	_assert_template("strike", "strike", 0.0, 0.0, 1, 3)
	_assert_template("rainbow", "rainbow", 0.0, 20.0, 0, 0)
	_assert_template("live_delivery", "live", 0.0, 0.0, 0, 0)
	_assert_template("collection", "collection", 0.0, 0.0, 0, 0)
	var collection: TicketTemplateDef = _content.tickets.template("collection")
	assert_eq(collection.stray_solo, "m")
	assert_eq(collection.stray_coop, "l")
	assert_null(_content.tickets.template("volcano"))


func _assert_template(id: String, goal: String, share: float, hold_s: float, strikes_min: int, strikes_max: int) -> void:
	var template: TicketTemplateDef = _content.tickets.template(id)
	assert_not_null(template, "missing template %s" % id)
	if template == null:
		return
	assert_eq(template.goal, goal)
	assert_almost_eq(template.share, share, 0.0001)
	assert_almost_eq(template.hold_s, hold_s, 0.0001)
	assert_eq(template.strikes_min, strikes_min)
	assert_eq(template.strikes_max, strikes_max)
	assert_ne(_content.text(template.name_key), "")


func test_keeps_and_the_eleven_written_lines() -> void:
	assert_eq(_content.tickets.keeps.size(), 4)
	assert_eq(_content.tickets.keep("keep_dry").name_key, "keep.keep_dry.name")
	assert_eq(_content.text("keep.keep_quiet.name"), "keep quiet")
	assert_eq(_content.tickets.lines.size(), 11)
	var expected: Dictionary[String, String] = {
		"allotments_soak": "Beans are sulking. A good soak, please, and mind Mrs Pell.",
		"laundry_dry": "It was dry when I hung it out.",
		"pond_freeze": "Solid enough for the Major, please.",
		"school_snow": "Thirty children have asked for a snow day. So have I.",
		"bandstand_fog_in": "Enough fog that nobody sees who comes in late.",
		"windmill_wind": "No wind, no flour. No flour, no buns. You see how this affects you.",
		"st_swithins_strike": "The clock stopped at ten past four. One bolt. One.",
		"green_rainbow": "It's for the photographs.",
		"green_live_delivery": "She's six and wants a cloud. A nice one.",
		"harbour_steps_collection": "There's a wild one down here. It's eaten the bunting.",
		"laundry_keep_dry": "I am paying you to do nothing. Do it carefully.",
	}
	for line: TicketLineDef in _content.tickets.lines:
		assert_true(expected.has(line.id), "unexpected line %s" % line.id)
		if expected.has(line.id):
			assert_eq(_content.text(line.text_key), expected[line.id])
		assert_not_null(_content.address(line.address_id))
		assert_true((line.template_id == "") != (line.keep_id == ""), "line %s needs exactly one owner" % line.id)
	assert_eq(_line("allotments_soak").template_id, "soak")
	assert_eq(_line("allotments_soak").address_id, "allotments")
	assert_eq(_line("laundry_keep_dry").keep_id, "keep_dry")
	assert_eq(_line("laundry_keep_dry").template_id, "")
	assert_eq(_line("laundry_keep_dry").address_id, "laundry")


func _line(id: String) -> TicketLineDef:
	for line: TicketLineDef in _content.tickets.lines:
		if line.id == id:
			return line
	return null


func test_shift_clock_and_player_rules() -> void:
	var shift: TicketDefs.Shift = _content.tickets.shift
	assert_not_null(shift)
	if shift == null:
		return
	assert_almost_eq(shift.length_s, 720.0, 0.0001)
	assert_eq(shift.ticket_arrivals_s.size(), 2)
	assert_almost_eq(shift.ticket_arrivals_s[0], 180.0, 0.0001)
	assert_almost_eq(shift.ticket_arrivals_s[1], 360.0, 0.0001)
	assert_almost_eq(shift.closing_bell_s, 60.0, 0.0001)
	assert_almost_eq(shift.results_max_s, 75.0, 0.0001)
	assert_eq(shift.shifts_per_week, 4)
	assert_eq(shift.inspection_shift, 4)
	assert_eq(_content.tickets.players.size(), 4)
	_assert_player_rules(1, 3, 1.5, "m")
	_assert_player_rules(2, 5, 1.0, "l")
	_assert_player_rules(3, 7, 0.8, "l")
	_assert_player_rules(4, 8, 0.75, "l")
	assert_null(_content.tickets.rules_for(5))


func _assert_player_rules(players: int, tickets: int, pay_multiplier: float, largest_cloud: String) -> void:
	var rules: TicketDefs.PlayerRules = _content.tickets.rules_for(players)
	assert_not_null(rules, "missing row for %d players" % players)
	if rules == null:
		return
	assert_eq(rules.tickets, tickets)
	assert_almost_eq(rules.pay_multiplier, pay_multiplier, 0.0001)
	assert_eq(rules.largest_cloud, largest_cloud)


func test_addresses_stay_in_hill_order_and_mark_the_slice() -> void:
	var addresses: Array[AddressDef] = _content.addresses
	assert_eq(addresses.size(), 12)
	var ids: Array[String] = []
	var slice: Array[String] = []
	for address: AddressDef in addresses:
		ids.append(address.id)
		if address.slice:
			slice.append(address.id)
	assert_eq(", ".join(ids), "depot, windmill, glasshouse, school, allotments, st_swithins, laundry, bandstand, green, workshop, pond, harbour_steps")
	assert_eq(", ".join(slice), "depot, allotments, laundry, bandstand, pond")
	assert_eq(_content.text(_content.address("depot").name_key), "Merriweather's Depot")
	assert_eq(_content.text(_content.address("st_swithins").name_key), "St Swithin's")
	assert_eq(_content.text(_content.address("pond").name_key), "The Pond")
	assert_eq(_content.text(_content.address("pond").who_key), "Skating Club, ducks")
	assert_eq(_content.text(_content.address("laundry").wants_key), "Breeze, Sun, peace")
	assert_eq(_content.text(_content.address("laundry").goes_wrong_key), "anything wet, from anywhere uphill")
	assert_eq(_content.text(_content.address("glasshouse").goes_wrong_key), "hail, or a loud strike, breaks panes")
	assert_null(_content.address("moon"))


func test_upgrade_and_permit_prices_sum_to_the_design_11_total() -> void:
	assert_eq(_content.upgrades.size(), 6)
	_assert_prices("yard", 100, 500, 1800)
	_assert_prices("rope_rack", 150, 700, 2000)
	_assert_prices("gramophone", 200, 800, 2400)
	_assert_prices("still", 200, 900, 2600)
	_assert_prices("cold_store", 250, 1000, 3000)
	_assert_prices("barrow", 300, 1100, 3200)
	var total: int = 0
	for upgrade: UpgradeDef in _content.upgrades:
		for price: int in upgrade.prices:
			total += price
	assert_eq(_content.permits.size(), 6)
	_assert_permit("drizzle", "drizzle", 0, true)
	_assert_permit("breeze", "breeze", 0, true)
	_assert_permit("sun", "sun", 300, false)
	_assert_permit("frost", "frost", 700, false)
	_assert_permit("fog", "fog", 1300, false)
	_assert_permit("thunder", "thunder", 2200, false)
	for permit: PermitDef in _content.permits:
		total += permit.price
	assert_eq(total, 25700, "DESIGN 11: everything above costs 25,700 bob")
	assert_null(_content.permit("hail"))


func _assert_prices(id: String, level_one: int, level_two: int, level_three: int) -> void:
	var upgrade: UpgradeDef = _content.upgrade(id)
	assert_not_null(upgrade, "missing upgrade %s" % id)
	if upgrade == null:
		return
	assert_eq(upgrade.prices.size(), 3)
	assert_eq(upgrade.prices[0], level_one)
	assert_eq(upgrade.prices[1], level_two)
	assert_eq(upgrade.prices[2], level_three)
	assert_ne(_content.text(upgrade.name_key), "")
	assert_ne(_content.text(upgrade.does_key), "")


func _assert_permit(id: String, element: String, price: int, starts_owned: bool) -> void:
	var permit: PermitDef = _content.permit(id)
	assert_not_null(permit, "missing permit %s" % id)
	if permit == null:
		return
	assert_eq(permit.element_id, element)
	assert_eq(permit.price, price)
	assert_eq(permit.starts_owned, starts_owned)
	assert_ne(_content.text(permit.name_key), "")


func test_wearables_stay_empty_until_p7_9() -> void:
	assert_eq(_content.wearables.size(), 0)


func test_tuning_cloud_sizes() -> void:
	var tuning: TuningDef = _content.tuning
	assert_eq(tuning.cloud_sizes.size(), 3)
	_assert_cloud_size("s", 0.7, 120.0, 15.0, 6.0, 90.0, 18.0, 9.0, 20.0, 1.2)
	_assert_cloud_size("m", 1.1, 320.0, 25.0, 14.0, 200.0, 40.0, 20.0, 30.0, 1.8)
	_assert_cloud_size("l", 1.6, 820.0, 40.0, 30.0, 420.0, 90.0, 42.0, 40.0, 2.5)
	assert_null(tuning.cloud_size("xl"))


func _assert_cloud_size(id: String, radius: float, lift: float, rain: float, mass: float, spring: float, damping: float, drag: float, wet: float, drizzle_radius: float) -> void:
	var size: TuningDef.CloudSize = _content.tuning.cloud_size(id)
	assert_not_null(size, "missing cloud size %s" % id)
	if size == null:
		return
	assert_almost_eq(size.radius_m, radius, 0.0001)
	assert_almost_eq(size.lift_n, lift, 0.0001)
	assert_almost_eq(size.rain_s, rain, 0.0001)
	assert_almost_eq(size.mass_kg, mass, 0.0001)
	assert_almost_eq(size.spring_n_per_m, spring, 0.0001)
	assert_almost_eq(size.damping_ns_per_m, damping, 0.0001)
	assert_almost_eq(size.drag_ns_per_m, drag, 0.0001)
	assert_almost_eq(size.drizzle_wet_per_s, wet, 0.0001)
	assert_almost_eq(size.drizzle_radius_m, drizzle_radius, 0.0001)


func test_tuning_player_rope_and_umbrella() -> void:
	var tuning: TuningDef = _content.tuning
	assert_almost_eq(tuning.player.walk_mps, 4.0, 0.0001)
	assert_almost_eq(tuning.player.run_mps, 6.0, 0.0001)
	assert_almost_eq(tuning.player.mass_kg, 70.0, 0.0001)
	assert_almost_eq(tuning.rope.rest_m, 1.5, 0.0001)
	assert_almost_eq(tuning.rope.hand_height_m, 1.2, 0.0001)
	assert_almost_eq(tuning.rope.dropped_rise_m, 7.0, 0.0001)
	assert_almost_eq(tuning.umbrella.fall_speed_mps, 2.5, 0.0001)
	assert_almost_eq(tuning.umbrella.hook_reach_m, 5.0, 0.0001)


func test_tuning_mood_effects() -> void:
	var mood: TuningDef.Mood = _content.tuning.mood
	assert_almost_eq(mood.shout_in_m, 8.0, 0.0001)
	assert_almost_eq(mood.shout_fade_m, 14.0, 0.0001)
	assert_almost_eq(mood.shout_gain_per_db_s, 3.0, 0.0001)
	assert_almost_eq(mood.shout_gain_max_s, 45.0, 0.0001)
	assert_almost_eq(mood.soft_loss_s, 4.0, 0.0001)
	assert_almost_eq(mood.quiet_loss_s, 1.5, 0.0001)
	assert_almost_eq(mood.pat_loss_s, 10.0, 0.0001)
	assert_almost_eq(mood.hum_loss_s, 5.0, 0.0001)
	assert_almost_eq(mood.bump_gain_per_mps, 6.0, 0.0001)
	assert_almost_eq(mood.bump_free_mps, 1.5, 0.0001)
	assert_almost_eq(mood.lightning_in_m, 12.0, 0.0001)
	assert_almost_eq(mood.lightning_gain, 25.0, 0.0001)


func test_tuning_hearing() -> void:
	var hearing: TuningDef.HearingTuning = _content.tuning.hearing
	assert_almost_eq(hearing.interval_s, 0.05, 0.0001)
	assert_almost_eq(hearing.voiced_above_floor_db, 8.0, 0.0001)
	assert_almost_eq(hearing.noise_floor_start_db, -60.0, 0.0001)
	assert_almost_eq(hearing.noise_floor_steady_s, 1.0, 0.0001)
	assert_almost_eq(hearing.noise_floor_steady_range_db, 3.0, 0.0001)
	assert_almost_eq(hearing.noise_floor_memory_s, 120.0, 0.0001)
	assert_almost_eq(hearing.noise_floor_dropout_s, 0.5, 0.0001)
	assert_almost_eq(hearing.baseline_window_s, 20.0, 0.0001)
	assert_almost_eq(hearing.baseline_start_db, -26.0, 0.0001)
	assert_almost_eq(hearing.shout_db, 9.0, 0.0001)
	assert_almost_eq(hearing.soft_min_db, -12.0, 0.0001)
	assert_almost_eq(hearing.soft_max_db, -4.0, 0.0001)


func test_tuning_ground() -> void:
	var ground: TuningDef.Ground = _content.tuning.ground
	assert_eq(ground.wet_min, 0)
	assert_eq(ground.wet_max, 255)
	assert_eq(ground.temp_min, -100)
	assert_eq(ground.temp_max, 100)
	assert_eq(ground.snow_min, 0)
	assert_eq(ground.snow_max, 255)
	assert_eq(ground.damp_wet, 40)
	assert_eq(ground.soaked_wet, 100)
	assert_eq(ground.puddle_wet, 120)
	assert_eq(ground.ice_wet, 60)
	assert_eq(ground.ice_temp, -40)
	assert_eq(ground.snow_cover, 60)
	assert_eq(ground.dry_wet_below, 40)
	assert_eq(ground.dry_snow_below, 20)
	assert_almost_eq(ground.runoff_mps, 1.0, 0.0001)
	assert_almost_eq(ground.live_puddle_s, 3.0, 0.0001)
	assert_almost_eq(ground.live_puddle_sit_s, 2.0, 0.0001)
	assert_almost_eq(ground.stop_dry_m, 0.3, 0.0001)
	assert_almost_eq(ground.stop_ice_m, 3.0, 0.0001)


func test_tuning_town() -> void:
	var town: TuningDef.TownTuning = _content.tuning.town
	assert_eq(town.looks, 4, "DESIGN 9: each address has four looks")


func test_tuning_pay() -> void:
	var pay: TuningDef.Pay = _content.tuning.pay
	assert_eq(pay.base, 55)
	assert_eq(pay.per_permit_beyond, 22)
	assert_eq(pay.free_permits, 2)
	assert_almost_eq(pay.max_tip_share, 0.3, 0.0001)
	assert_almost_eq(pay.broken_keep_ticket_share, 0.5, 0.0001)
	assert_eq(pay.broken_keep_fine, 15)
	assert_almost_eq(pay.rainbow_tip_multiplier, 2.0, 0.0001)
	assert_almost_eq(pay.overhead_share, 0.1, 0.0001)


func test_imported_strings_answer_every_key() -> void:
	# An exported build ships the imported translation and not the CSV, so the
	# loader's other path must answer every key with the same text.
	var errors: Array[ContentError] = []
	var imported: Translation = ContentLoader._imported_strings("res://content/strings/en.csv", errors)
	assert_eq(errors.size(), 0, "import errors: %s" % [str(errors)])
	assert_not_null(imported)
	var wrong: Array[String] = []
	if imported != null:
		for key: String in _content.strings.keys():
			if imported.get_message(key) != _content.strings[key]:
				wrong.append(key)
	assert_eq(wrong.size(), 0, "keys the imported translation answers differently: %s" % str(wrong))
	assert_eq(_content.strings.size(), 204)


func test_content_loads_from_the_imported_strings() -> void:
	var exported: ContentLoadResult = ContentLoader.load_all(ContentLoader.CONTENT_DIR, false)
	assert_eq(exported.errors.size(), 0, "load errors: %s" % [exported.messages()])
	assert_eq(exported.content.strings.size(), 0)
	var wrong: Array[String] = []
	for key: String in _content.strings.keys():
		if not exported.content.has_text(key) or exported.content.text(key) != _content.text(key):
			wrong.append(key)
	assert_eq(wrong.size(), 0, "keys that differ without the CSV file: %s" % str(wrong))
	assert_false(exported.content.has_text("no.such.key"))


func test_strings_table() -> void:
	assert_eq(_content.strings.size(), 204)
	assert_eq(_content.text("permit.sun.name"), "Sun")
	assert_eq(_content.text("blend.ball_lightning.quirk"), "Follows the loudest player")
	assert_eq(_content.text("upgrade.cold_store.does"), "keeps 1, 2, 3 finished clouds for the next shift")
	assert_eq(_content.text("template.live_delivery.name"), "Live delivery")
	assert_eq(_content.text("shift.board.ready_hint"), "Stand at the gate and press Confirm to start the shift.")
	assert_eq(_content.text("shift.hud.clock"), "Time left %d:%02d")
	assert_eq(_content.text("shift.results.total"), "Total: %d bob")
	assert_eq(_content.text("shift.results.echo_title"), "The Mizzling Echo")
	assert_eq(_content.text("shift.event.stray"), "A stray thundercloud has come up from Harbour Steps.")
	assert_eq(_content.text("shift.hud.stray_hint"), "Bring the stray thundercloud to the Depot.")
	assert_eq(_content.text("no.such.key"), "")

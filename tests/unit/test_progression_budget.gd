extends GutTest
## P1.9: the progression budget (DESIGN 11). A simulated company starts with the
## permits marked starts_owned and no money, works shifts paying what a team of
## a given quality earns, and buys the cheapest thing it can afford: the next
## permit on inspection shifts, then upgrade levels, keeping back the next
## permit's price on the second and third shifts of a week. Every number comes
## from the real content files; only the DESIGN 11 figures it is held to live
## in this file.

const ORDINARY_QUALITY: float = 0.8
const WEAK_QUALITY: float = 0.65
const EXCELLENT_QUALITY: float = 0.95
const PLAYER_COUNTS: Array[int] = [1, 2, 3, 4]
const QUALITIES: Array[float] = [WEAK_QUALITY, ORDINARY_QUALITY, EXCELLENT_QUALITY]
## Under P1.7's tip rule an ordinary team uses half of a ticket's window, so it
## earns half of the maximum tip.
const ORDINARY_TIP_SPEED: float = 0.5
## A shift with its results takes 15 minutes (DESIGN 11).
const SHIFT_MINUTES: float = 15.0
## The second and third shifts of a week keep back the next permit's price.
const KEEP_BACK_DAYS: Array[int] = [2, 3]
const EARLY_SHIFTS: int = 8
## A run that cannot finish stops here instead of looping forever.
const MAX_SHIFTS: int = 10000

## DESIGN 11: everything costs 25,700 bob.
const TOTAL_PRICE: int = 25700
## DESIGN 11 and PLAN P1.9: 39 to 51 shifts at ordinary quality.
const ORDINARY_SHIFTS_MIN: int = 39
const ORDINARY_SHIFTS_MAX: int = 51
## DESIGN 11: 10 to 13 hours at ordinary quality.
const HOURS_MIN: int = 10
const HOURS_MAX: int = 13
## DESIGN 11: the first eight shifts bring seven to nine purchases.
const EARLY_PURCHASES_MIN: int = 7
const EARLY_PURCHASES_MAX: int = 9
## DESIGN 11: the longest dry spell at ordinary quality is six shifts.
const ORDINARY_LONGEST_WAIT: int = 6
## DESIGN 11 and PLAN P1.9: across weak to excellent teams, 30 to 70 shifts in
## the band, never more than 7 shifts between purchases, and 34 to 66 in
## practice.
const TEAM_SHIFTS_MIN: int = 30
const TEAM_SHIFTS_MAX: int = 70
const TEAM_LONGEST_WAIT_MAX: int = 7
const RANGE_MIN: int = 34
const RANGE_MAX: int = 66


## One simulated company's outcome.
class Run:
	extends RefCounted

	var players: int = 0
	var quality: float = 0.0
	var shifts: int = 0
	var hours: float = 0.0
	var purchases_in_first_eight: int = 0
	var longest_wait: int = 0


var _content: Content = null
var _runs: Array[Run] = []


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	for quality: float in QUALITIES:
		for players: int in PLAYER_COUNTS:
			var run: Run = _play(_content, players, quality)
			_runs.append(run)
			print("progression: " + _run_line(run))


func test_everything_costs_the_design_total() -> void:
	var total: int = 0
	for upgrade: UpgradeDef in _content.upgrades:
		for price: int in upgrade.prices:
			total += price
	for permit: PermitDef in _content.permits:
		total += permit.price
	print("progression: everything costs %d bob" % total)
	assert_eq(total, TOTAL_PRICE, "the sum of the prices in content")


func test_ordinary_quality_buys_everything_in_the_design_band() -> void:
	var ordinary: Array[Run] = _runs_at(ORDINARY_QUALITY)
	assert_eq(ordinary.size(), PLAYER_COUNTS.size(), "one ordinary run per player count")
	var longest: int = 0
	for run: Run in ordinary:
		assert_true(run.shifts >= ORDINARY_SHIFTS_MIN and run.shifts <= ORDINARY_SHIFTS_MAX,
			"%d player(s), quality %.2f: %d shifts within %d to %d" % [run.players, run.quality, run.shifts, ORDINARY_SHIFTS_MIN, ORDINARY_SHIFTS_MAX])
		# DESIGN 11 gives the ordinary band as 10 to 13 hours: 39 shifts is
		# 9.75 h, which rounds to 10, and 51 shifts is 12.75 h, which rounds to 13.
		assert_true(roundi(run.hours) >= HOURS_MIN and roundi(run.hours) <= HOURS_MAX,
			"%d player(s), quality %.2f: %.1f h rounds into %d to %d hours" % [run.players, run.quality, run.hours, HOURS_MIN, HOURS_MAX])
		assert_true(run.purchases_in_first_eight >= EARLY_PURCHASES_MIN and run.purchases_in_first_eight <= EARLY_PURCHASES_MAX,
			"%d player(s), quality %.2f: %d purchases in the first %d within %d to %d" % [run.players, run.quality, run.purchases_in_first_eight, EARLY_SHIFTS, EARLY_PURCHASES_MIN, EARLY_PURCHASES_MAX])
		longest = maxi(longest, run.longest_wait)
	assert_eq(longest, ORDINARY_LONGEST_WAIT, "longest dry spell at ordinary quality")


func test_weak_to_excellent_teams_stay_inside_the_plan_band() -> void:
	assert_eq(_runs.size(), QUALITIES.size() * PLAYER_COUNTS.size(), "one run per quality and player count")
	for run: Run in _runs:
		assert_true(run.shifts >= TEAM_SHIFTS_MIN and run.shifts <= TEAM_SHIFTS_MAX,
			"%d player(s), quality %.2f: %d shifts within %d to %d" % [run.players, run.quality, run.shifts, TEAM_SHIFTS_MIN, TEAM_SHIFTS_MAX])
		assert_true(run.longest_wait <= TEAM_LONGEST_WAIT_MAX,
			"%d player(s), quality %.2f: longest wait %d at most %d" % [run.players, run.quality, run.longest_wait, TEAM_LONGEST_WAIT_MAX])


func test_weak_to_excellent_range_is_34_to_66_shifts() -> void:
	assert_eq(_runs.size(), QUALITIES.size() * PLAYER_COUNTS.size(), "one run per quality and player count")
	if _runs.is_empty():
		return
	var fewest: int = _runs[0].shifts
	var most: int = _runs[0].shifts
	for run: Run in _runs:
		fewest = mini(fewest, run.shifts)
		most = maxi(most, run.shifts)
	assert_eq(fewest, RANGE_MIN, "fewest shifts across weak to excellent teams")
	assert_eq(most, RANGE_MAX, "most shifts across weak to excellent teams")


func test_a_price_change_leaves_the_band() -> void:
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert_eq(loaded.errors.size(), 0, "content load errors: %s" % [loaded.messages()])
	var doubled: Content = loaded.content
	for permit: PermitDef in doubled.permits:
		permit.price *= 2
	var left_band: int = 0
	for players: int in PLAYER_COUNTS:
		var run: Run = _play(doubled, players, ORDINARY_QUALITY)
		print("progression: permits doubled, " + _run_line(run))
		if run.shifts < ORDINARY_SHIFTS_MIN or run.shifts > ORDINARY_SHIFTS_MAX:
			left_band += 1
	assert_eq(left_band, PLAYER_COUNTS.size(), "every ordinary run leaves the %d to %d band when every permit price doubles" % [ORDINARY_SHIFTS_MIN, ORDINARY_SHIFTS_MAX])


## Simulates one company on content and returns what it took to own everything.
func _play(content: Content, players: int, quality: float) -> Run:
	var result: Run = Run.new()
	result.players = players
	result.quality = quality
	var company: Company = Company.new(content)
	var tickets_defs: TicketDefs = content.tickets
	var rules: TicketDefs.PlayerRules = tickets_defs.rules_for(players)
	assert(rules != null, "tickets.json has rules for %d players" % players)
	var pay: TuningDef.Pay = content.tuning.pay
	var shifts_per_week: int = tickets_defs.shift.shifts_per_week
	var inspection_shift: int = tickets_defs.shift.inspection_shift
	var tip_factor: float = 1.0 + pay.max_tip_share * ORDINARY_TIP_SPEED
	var bought_at: Array[int] = []
	var shift: int = 0
	while shift < MAX_SHIFTS and not _owns_everything(content, company):
		shift += 1
		var day: int = (shift - 1) % shifts_per_week + 1
		var permits_beyond_free: int = maxi(0, _owned_permits(content, company) - pay.free_permits)
		var base: int = pay.base + pay.per_permit_beyond * permits_beyond_free
		var pay_in: int = roundi(float(rules.tickets) * float(base) * quality * rules.pay_multiplier * tip_factor)
		company.pay_in(pay_in)
		if day == inspection_shift:
			var permit: PermitDef = _next_permit(content, company)
			if permit != null:
				var permit_purchase: Company.Purchase = company.buy_permit(permit.id)
				if permit_purchase.ok:
					bought_at.append(shift)
		var keep_back: int = 0
		if KEEP_BACK_DAYS.has(day):
			var next_permit: PermitDef = _next_permit(content, company)
			if next_permit != null:
				keep_back = next_permit.price
		while true:
			var upgrade_id: String = _cheapest_upgrade(content, company)
			if upgrade_id == "":
				break
			var price: int = company.next_upgrade_price(upgrade_id)
			if company.money - keep_back < price:
				break
			var upgrade_purchase: Company.Purchase = company.buy_upgrade(upgrade_id)
			if not upgrade_purchase.ok:
				break
			bought_at.append(shift)
	var last_purchase_shift: int = 0
	var longest_wait: int = 0
	var early_purchases: int = 0
	for purchase_shift: int in bought_at:
		longest_wait = maxi(longest_wait, purchase_shift - last_purchase_shift)
		last_purchase_shift = purchase_shift
		if purchase_shift <= EARLY_SHIFTS:
			early_purchases += 1
	result.shifts = shift
	result.hours = float(shift) * SHIFT_MINUTES / 60.0
	result.purchases_in_first_eight = early_purchases
	result.longest_wait = longest_wait
	return result


func _owns_everything(content: Content, company: Company) -> bool:
	for upgrade: UpgradeDef in content.upgrades:
		if company.next_upgrade_price(upgrade.id) >= 0:
			return false
	for permit: PermitDef in content.permits:
		if not company.owns_permit(permit.id):
			return false
	return true


func _owned_permits(content: Content, company: Company) -> int:
	var owned: int = 0
	for permit: PermitDef in content.permits:
		if company.owns_permit(permit.id):
			owned += 1
	return owned


## The cheapest permit not owned and not starts_owned; a tie goes to content order.
func _next_permit(content: Content, company: Company) -> PermitDef:
	var cheapest: PermitDef = null
	for permit: PermitDef in content.permits:
		if permit.starts_owned or company.owns_permit(permit.id):
			continue
		if cheapest == null or permit.price < cheapest.price:
			cheapest = permit
	return cheapest


## The id of the upgrade with the cheapest next level; a tie goes to content order.
func _cheapest_upgrade(content: Content, company: Company) -> String:
	var cheapest_id: String = ""
	var cheapest_price: int = 0
	for upgrade: UpgradeDef in content.upgrades:
		var price: int = company.next_upgrade_price(upgrade.id)
		if price < 0:
			continue
		if cheapest_id == "" or price < cheapest_price:
			cheapest_id = upgrade.id
			cheapest_price = price
	return cheapest_id


func _runs_at(quality: float) -> Array[Run]:
	var out: Array[Run] = []
	for run: Run in _runs:
		if is_equal_approx(run.quality, quality):
			out.append(run)
	return out


func _run_line(run: Run) -> String:
	var noun: String = "player" if run.players == 1 else "players"
	return "%d %s, quality %.2f: %d shifts (%.1f h), %d purchases in the first %d, longest wait %d" % [
		run.players, noun, run.quality, run.shifts, run.hours, run.purchases_in_first_eight, EARLY_SHIFTS, run.longest_wait
	]

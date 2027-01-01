extends GutTest
## P1.4: three scripted teams hauling Drizzle for 45 s. Over 2,000 seeded hauls
## each, careful sets the cloud off under 5% of the time, ordinary 5 to 30%,
## and chaotic over 70% (PLAN P1.4, DESIGN 4, ARCHITECTURE 6).

const HAULS: int = 2000
const BASE_SEED: int = 20270104
const CLOUD_SIZE: String = "m"
const CLOUD_ELEMENT: String = "drizzle"

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "load errors: %s" % [result.messages()])
	_content = result.content


func test_three_teams_hauling_drizzle_set_it_off_at_the_designed_rates() -> void:
	var careful: float = _goes_off_share("careful")
	var ordinary: float = _goes_off_share("ordinary")
	var chaotic: float = _goes_off_share("chaotic")
	var haul_s: float = _content.tuning.scripted_teams.haul_s
	print("P1.4 mood balance, %d seeded hauls of %.0f s, %s %s (spike gave 0%%, 12%%, 90%%): careful %.2f%%, ordinary %.2f%%, chaotic %.2f%%" % [HAULS, haul_s, CLOUD_SIZE.to_upper(), CLOUD_ELEMENT.capitalize(), careful * 100.0, ordinary * 100.0, chaotic * 100.0])
	assert_lt(careful, 0.05, "careful sets it off under 5%% of hauls (got %.2f%%)" % (careful * 100.0))
	assert_gte(ordinary, 0.05, "ordinary sets it off at least 5%% of hauls (got %.2f%%)" % (ordinary * 100.0))
	assert_lte(ordinary, 0.30, "ordinary sets it off at most 30%% of hauls (got %.2f%%)" % (ordinary * 100.0))
	assert_gt(chaotic, 0.70, "chaotic sets it off over 70%% of hauls (got %.2f%%)" % (chaotic * 100.0))


## The share of seeded 45 s hauls in which this scripted team, with a single
## voice hauling the cloud at rope length, sets an M Drizzle cloud off. The
## spike does not name a size, so M is used; Drizzle's temper is 1.0.
func _goes_off_share(team_id: String) -> float:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var distance_m: float = _content.tuning.rope.rest_m
	var voice: CloudModel.Voice = CloudModel.Voice.new()
	var bump: CloudModel.Event = CloudModel.Event.bump(0.0)
	var voices: Array[CloudModel.Voice] = [voice]
	var events: Array[CloudModel.Event] = [bump]
	var went_off_count: int = 0
	for haul: int in HAULS:
		rng.seed = BASE_SEED + haul
		var team: ScriptedTeam = ScriptedTeam.new(_content, team_id)
		var cloud: CloudModel = CloudModel.new(_content, CLOUD_SIZE, CLOUD_ELEMENT)
		var steps: int = team.steps_per_haul()
		var went_off: bool = false
		for index: int in steps:
			var sample: ScriptedTeam.Step = team.advance(rng)
			voices.clear()
			if sample.voiced:
				voice.relative_db = sample.level_db
				voice.distance_m = distance_m
				voices.append(voice)
			events.clear()
			if sample.bumped:
				bump.speed_mps = sample.bump_speed_mps
				events.append(bump)
			var result: CloudModel.StepResult = cloud.step(team.step_s, voices, events)
			if result.went_off:
				went_off = true
				break
		if went_off:
			went_off_count += 1
	return float(went_off_count) / float(HAULS)

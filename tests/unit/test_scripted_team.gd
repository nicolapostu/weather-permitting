extends GutTest
## P1.4: the scripted teams of ARCHITECTURE 6, read from
## content/tuning.json under scripted_teams and driven by a seeded generator.

const HAULS: int = 100
const BASE_SEED: int = 7001

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "load errors: %s" % [result.messages()])
	_content = result.content


func test_tuning_scripted_teams_match_architecture_6() -> void:
	var config: TuningDef.ScriptedTeams = _content.tuning.scripted_teams
	assert_not_null(config)
	if config == null:
		return
	assert_almost_eq(config.step_s, 0.1, 0.0001, "step")
	assert_almost_eq(config.haul_s, 45.0, 0.0001, "haul length")
	assert_almost_eq(config.talk_hold_s, 2.0, 0.0001, "talking state re-decided every 2 s on average")
	assert_almost_eq(config.level_spread_db, 5.0, 0.0001, "levels vary by 5 dB")
	assert_almost_eq(config.burst_spread_db, 3.0, 0.0001, "bursts vary by 3 dB")
	assert_almost_eq(config.yelp_s, 0.8, 0.0001, "a yelp is a short burst")
	assert_almost_eq(config.bump_min_mps, 1.0, 0.0001, "bumps start at 1 m/s")
	assert_almost_eq(config.bump_max_mps, 4.5, 0.0001, "bumps end at 4.5 m/s")
	assert_eq(config.teams.size(), 3)
	_assert_team(config, "careful", 0.25, -3.0, 200.0, 12.0, 0.8, 33.0, 0.1)
	_assert_team(config, "ordinary", 0.45, 0.0, 50.0, 15.0, 1.2, 18.0, 0.4)
	_assert_team(config, "chaotic", 0.7, 2.0, 20.0, 18.0, 1.6, 11.0, 0.7)
	assert_null(config.team("reckless"))


func _assert_team(config: TuningDef.ScriptedTeams, id: String, talk_share: float, usual_db: float, burst_every_s: float, burst_db: float, burst_s: float, bump_every_s: float, yelp_share: float) -> void:
	var team: TuningDef.TeamDef = config.team(id)
	assert_not_null(team, "missing team %s" % id)
	if team == null:
		return
	assert_almost_eq(team.talk_share, talk_share, 0.0001, "%s talk share" % id)
	assert_almost_eq(team.usual_db, usual_db, 0.0001, "%s usual level" % id)
	assert_almost_eq(team.burst_every_s, burst_every_s, 0.0001, "%s burst period" % id)
	assert_almost_eq(team.burst_db, burst_db, 0.0001, "%s burst level" % id)
	assert_almost_eq(team.burst_s, burst_s, 0.0001, "%s burst length" % id)
	assert_almost_eq(team.bump_every_s, bump_every_s, 0.0001, "%s bump period" % id)
	assert_almost_eq(team.yelp_share, yelp_share, 0.0001, "%s yelp share" % id)


func test_steps_per_haul_is_45_s_at_10_hz() -> void:
	var team: ScriptedTeam = ScriptedTeam.new(_content, "ordinary")
	assert_almost_eq(team.step_s, 0.1, 0.0001)
	assert_almost_eq(team.haul_s, 45.0, 0.0001)
	assert_eq(team.steps_per_haul(), 450)
	assert_eq(team.team_id, "ordinary")


func test_same_seed_gives_the_same_steps() -> void:
	for team_id: String in ["careful", "ordinary", "chaotic"]:
		var first: ScriptedTeam = ScriptedTeam.new(_content, team_id)
		var second: ScriptedTeam = ScriptedTeam.new(_content, team_id)
		var first_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		var second_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		first_rng.seed = BASE_SEED
		second_rng.seed = BASE_SEED
		var voiced_count: int = 0
		var bump_count: int = 0
		for index: int in 900:
			var a: ScriptedTeam.Step = first.advance(first_rng)
			var b: ScriptedTeam.Step = second.advance(second_rng)
			assert_eq(a.voiced, b.voiced, "%s step %d voiced" % [team_id, index])
			assert_eq(a.level_db, b.level_db, "%s step %d level" % [team_id, index])
			assert_eq(a.bursting, b.bursting, "%s step %d bursting" % [team_id, index])
			assert_eq(a.bumped, b.bumped, "%s step %d bumped" % [team_id, index])
			assert_eq(a.bump_speed_mps, b.bump_speed_mps, "%s step %d bump speed" % [team_id, index])
			if a.voiced:
				voiced_count += 1
			if a.bumped:
				bump_count += 1
		assert_gt(voiced_count, 0, "%s spoke at some point" % team_id)
		assert_gt(bump_count, 0, "%s bumped at some point" % team_id)


func test_teams_talk_burst_and_bump_at_the_table_rates() -> void:
	var config: TuningDef.ScriptedTeams = _content.tuning.scripted_teams
	for team_id: String in ["careful", "ordinary", "chaotic"]:
		var spec: TuningDef.TeamDef = config.team(team_id)
		var team: ScriptedTeam = ScriptedTeam.new(_content, team_id)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		var steps: int = team.steps_per_haul() * HAULS
		var total_s: float = float(steps) * team.step_s
		var voiced: int = 0
		var talking: int = 0
		var talking_sum: float = 0.0
		var talking_sq: float = 0.0
		var bursting: int = 0
		var burst_sum: float = 0.0
		var burst_sq: float = 0.0
		var bumps: int = 0
		for haul: int in HAULS:
			rng.seed = BASE_SEED + haul
			team.reset()
			for index: int in team.steps_per_haul():
				var sample: ScriptedTeam.Step = team.advance(rng)
				if sample.voiced:
					voiced += 1
				if sample.talking:
					talking += 1
					talking_sum += sample.level_db
					talking_sq += sample.level_db * sample.level_db
				if sample.bursting:
					bursting += 1
					burst_sum += sample.level_db
					burst_sq += sample.level_db * sample.level_db
				if sample.bumped:
					bumps += 1
					assert_gte(sample.bump_speed_mps, config.bump_min_mps, "%s bump speed low" % team_id)
					assert_lte(sample.bump_speed_mps, config.bump_max_mps, "%s bump speed high" % team_id)
		# How often it talks: voiced steps are usual talking plus bursts.
		var voiced_share: float = float(voiced) / float(steps)
		assert_almost_eq(voiced_share, spec.talk_share, 0.06, "%s voiced share %.3f" % [team_id, voiced_share])
		# Levels vary by 5 dB around the usual level.
		assert_gt(talking, 0, "%s talked at some point" % team_id)
		var talk_mean: float = talking_sum / float(talking)
		var talk_var: float = talking_sq / float(talking) - talk_mean * talk_mean
		var talk_sd: float = sqrt(maxf(0.0, talk_var))
		assert_almost_eq(talk_mean, spec.usual_db, 0.4, "%s usual level mean %.2f" % [team_id, talk_mean])
		assert_between(talk_sd, 4.0, 6.0, "%s usual level spread %.2f" % [team_id, talk_sd])
		# Burst levels vary by 3 dB around the burst level.
		assert_gt(bursting, 0, "%s had bursts" % team_id)
		var burst_mean: float = burst_sum / float(bursting)
		var burst_var: float = burst_sq / float(bursting) - burst_mean * burst_mean
		var burst_sd: float = sqrt(maxf(0.0, burst_var))
		assert_almost_eq(burst_mean, spec.burst_db, 0.8, "%s burst level mean %.2f" % [team_id, burst_mean])
		assert_between(burst_sd, 2.0, 4.0, "%s burst spread %.2f" % [team_id, burst_sd])
		# Bumps happen every bump_every_s seconds on average.
		var bump_rate: float = float(bumps) / total_s
		assert_almost_eq(bump_rate, 1.0 / spec.bump_every_s, 0.25 / spec.bump_every_s, "%s bumps per second %.4f" % [team_id, bump_rate])


func test_bursts_last_burst_s_and_yelps_last_yelp_s() -> void:
	var config: TuningDef.ScriptedTeams = _content.tuning.scripted_teams
	var yelp_steps: int = int(round(config.yelp_s / config.step_s))
	for team_id: String in ["careful", "ordinary", "chaotic"]:
		var spec: TuningDef.TeamDef = config.team(team_id)
		var burst_steps: int = int(round(spec.burst_s / config.step_s))
		var team: ScriptedTeam = ScriptedTeam.new(_content, team_id)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		var lengths: Array[int] = []
		for haul: int in HAULS:
			rng.seed = BASE_SEED + haul
			team.reset()
			var run: int = 0
			for index: int in team.steps_per_haul():
				var sample: ScriptedTeam.Step = team.advance(rng)
				if sample.bursting:
					run += 1
				elif run > 0:
					lengths.append(run)
					run = 0
			# A burst still running when the haul ends is cut short by the haul
			# ending, not by the team, so it is left out of the lengths.
		assert_gt(lengths.size(), 0, "%s had bursts" % team_id)
		var shortest: int = burst_steps
		for length: int in lengths:
			if length < shortest:
				shortest = length
		var has_natural: bool = false
		for length: int in lengths:
			if length == burst_steps:
				has_natural = true
		var has_yelp: bool = false
		for length: int in lengths:
			if length == yelp_steps:
				has_yelp = true
		assert_gte(shortest, mini(burst_steps, yelp_steps), "%s no burst shorter than its burst or yelp" % team_id)
		assert_true(has_natural, "%s has a full burst of %d steps" % [team_id, burst_steps])
		assert_true(has_yelp, "%s has a yelp of %d steps" % [team_id, yelp_steps])

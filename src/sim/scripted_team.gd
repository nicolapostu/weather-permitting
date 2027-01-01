class_name ScriptedTeam
extends RefCounted
## One scripted team from ARCHITECTURE 6: how often it talks, its usual level
## against the speaker's own baseline, sudden bursts, bumps and yelps. P1.4
## tunes mood with it; P1.10 and the bots of P3.7 reuse it. Every number lives
## in content/tuning.json under scripted_teams.

## What the team did during one step. The team reuses one instance, so read it
## before the next call.
class Step:
	extends RefCounted
	## True when the team made a sound this step: talking or bursting.
	var voiced: bool = false
	## Relative level in dB against the speaker's own baseline, when voiced.
	var level_db: float = 0.0
	## True when the sound is a sudden burst rather than usual talking.
	var bursting: bool = false
	## True when the sound came from the usual talking state.
	var talking: bool = false
	## True when a bump happened this step; bump_speed_mps is its impact speed.
	var bumped: bool = false
	var bump_speed_mps: float = 0.0


var team_id: String = ""
## Seconds one step covers.
var step_s: float = 0.0
## Length of a haul in seconds; steps_per_haul() matches it.
var haul_s: float = 0.0

var _config: TuningDef.ScriptedTeams = null
var _spec: TuningDef.TeamDef = null
var _talking: bool = false
var _burst_steps: int = 0
var _burst_length: int = 0
var _yelp_length: int = 0
var _step: Step = Step.new()


func _init(content: Content, p_team_id: String) -> void:
	var config: TuningDef.ScriptedTeams = content.tuning.scripted_teams
	assert(config != null, "tuning.json has no scripted_teams")
	var spec: TuningDef.TeamDef = null
	if config != null:
		spec = config.team(p_team_id)
	assert(spec != null, "unknown scripted team '%s'" % p_team_id)
	_config = config
	_spec = spec
	team_id = p_team_id
	step_s = config.step_s
	haul_s = config.haul_s
	_burst_length = maxi(1, int(round(spec.burst_s / step_s)))
	_yelp_length = maxi(0, int(round(config.yelp_s / step_s)))


## How many steps make one haul.
func steps_per_haul() -> int:
	return int(round(haul_s / step_s))


## Starts a fresh haul: nobody talking, no burst running.
func reset() -> void:
	_talking = false
	_burst_steps = 0


## Advances one step with the seeded generator and returns the team's behaviour
## for it. The Step is reused, so read it before the next call.
func advance(rng: RandomNumberGenerator) -> Step:
	_step.voiced = false
	_step.level_db = 0.0
	_step.bursting = false
	_step.talking = false
	_step.bumped = false
	_step.bump_speed_mps = 0.0
	if rng.randf() < step_s / _config.talk_hold_s:
		_talking = rng.randf() < _spec.talk_share
	if _burst_steps <= 0 and rng.randf() < step_s / _spec.burst_every_s:
		_burst_steps = _burst_length
	if _burst_steps > 0:
		_burst_steps -= 1
		_step.voiced = true
		_step.bursting = true
		_step.level_db = rng.randfn(_spec.burst_db, _config.burst_spread_db)
	elif _talking:
		_step.voiced = true
		_step.talking = true
		_step.level_db = rng.randfn(_spec.usual_db, _config.level_spread_db)
	if rng.randf() < step_s / _spec.bump_every_s:
		_step.bumped = true
		_step.bump_speed_mps = rng.randf_range(_config.bump_min_mps, _config.bump_max_mps)
		if rng.randf() < _spec.yelp_share and _burst_steps < _yelp_length:
			_burst_steps = _yelp_length
	return _step

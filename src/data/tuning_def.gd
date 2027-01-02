class_name TuningDef
extends RefCounted
## content/tuning.json: the numbers the sim reads from content. Values marked
## (tune) in DESIGN live here, along with the constants the sim takes from
## ARCHITECTURE 4, 5 and 6 and the player numbers from DESIGN 5.

class CloudSize:
	extends RefCounted
	## One cloud size: DESIGN 4 sizes, ARCHITECTURE 5 forces and ARCHITECTURE 4
	## drizzle output.

	var id: String = ""
	var radius_m: float = 0.0
	var lift_n: float = 0.0
	var rain_s: float = 0.0
	var mass_kg: float = 0.0
	var spring_n_per_m: float = 0.0
	var damping_ns_per_m: float = 0.0
	var drag_ns_per_m: float = 0.0
	var drizzle_wet_per_s: float = 0.0
	var drizzle_radius_m: float = 0.0


class Player:
	extends RefCounted
	## DESIGN 5: walk, run and body mass. Grip is how fast horizontal velocity
	## moves toward the wanted velocity, in m/s^2: dry ground, ice and in the air.

	var walk_mps: float = 0.0
	var run_mps: float = 0.0
	var jump_mps: float = 0.0
	var mass_kg: float = 0.0
	var grip_dry_mps2: float = 0.0
	var grip_ice_mps2: float = 0.0
	var grip_air_mps2: float = 0.0
	## How much of the wind's speed is added to the wanted velocity while the
	## umbrella is closed (P2.6).
	var wind_drift: float = 0.0


class RopeTuning:
	extends RefCounted
	## DESIGN 5 and ARCHITECTURE 5.

	var rest_m: float = 0.0
	var hand_height_m: float = 0.0
	var dropped_rise_m: float = 0.0
	## Fastest hand speed the rope's damping term trusts, in m/s. It is twice
	## the run speed (DESIGN 5: run 6 m/s): a position jump faster than this,
	## such as a respawn or a network correction, is capped to this speed.
	var max_hand_mps: float = 0.0


class UmbrellaTuning:
	extends RefCounted
	## DESIGN 5. Named UmbrellaTuning so the game's Umbrella node class can use
	## the plain name.

	var fall_speed_mps: float = 0.0
	var hook_reach_m: float = 0.0
	var length_m: float = 0.0
	## How much of the wind's speed pushes the body while the umbrella is open
	## (P2.6).
	var wind_drift: float = 0.0


class WeatherTuning:
	extends RefCounted
	## P2.6: Breeze and Thunder reach (tune). Named WeatherTuning so the game's
	## Weather node class can use the plain name.

	var breeze_range_m: float = 0.0
	var thunder_strike_every_s: float = 0.0
	var thunder_range_m: float = 0.0


class Mood:
	extends RefCounted
	## What changes mood, per second (DESIGN 4, tune). Losses are stored as
	## positive amounts per second; the sim subtracts them.

	var shout_in_m: float = 0.0
	var shout_fade_m: float = 0.0
	var shout_gain_per_db_s: float = 0.0
	var shout_gain_max_s: float = 0.0
	var soft_loss_s: float = 0.0
	var quiet_loss_s: float = 0.0
	var pat_loss_s: float = 0.0
	var hum_loss_s: float = 0.0
	var bump_gain_per_mps: float = 0.0
	var bump_free_mps: float = 0.0
	var lightning_in_m: float = 0.0
	var lightning_gain: float = 0.0
	## How near a hand must be to a cloud to pat or hum it: the gap from the
	## hand point to the cloud's surface, in metres (P2.7b).
	var hands_reach_m: float = 0.0


class HearingTuning:
	extends RefCounted
	## Loudness measurement (ARCHITECTURE 6).

	var interval_s: float = 0.0
	var input_start_timeout_s: float = 0.0
	var voiced_above_floor_db: float = 0.0
	var noise_floor_start_db: float = 0.0
	var noise_floor_steady_s: float = 0.0
	var noise_floor_steady_range_db: float = 0.0
	var noise_floor_memory_s: float = 0.0
	var noise_floor_dropout_s: float = 0.0
	var baseline_window_s: float = 0.0
	var baseline_start_db: float = 0.0
	var shout_db: float = 0.0
	var soft_min_db: float = 0.0
	var soft_max_db: float = 0.0


class Ground:
	extends RefCounted
	## Ground scale and state thresholds (ARCHITECTURE 4) and the ground rules
	## in DESIGN 6.

	var wet_min: int = 0
	var wet_max: int = 0
	var temp_min: int = 0
	var temp_max: int = 0
	var snow_min: int = 0
	var snow_max: int = 0
	var damp_wet: int = 0
	var soaked_wet: int = 0
	var puddle_wet: int = 0
	var ice_wet: int = 0
	var ice_temp: int = 0
	var snow_cover: int = 0
	var dry_wet_below: int = 0
	var dry_snow_below: int = 0
	var runoff_mps: float = 0.0
	## Grid steps per second: the rate a tick in seconds is converted at.
	var step_hz: int = 0
	var live_puddle_s: float = 0.0
	var live_puddle_sit_s: float = 0.0
	var stop_dry_m: float = 0.0
	var stop_ice_m: float = 0.0


class ReactionTuning:
	extends RefCounted
	## DESIGN 6 reactions (P1.3). Amounts are per grid step, at ground.step_hz;
	## the *_every_steps values are grid steps between the slow effects.

	var sun_warm_temp: int = 0
	var sun_melt_snow: int = 0
	var sun_steam_wet: int = 0
	var frost_snow: int = 0
	var frost_thicken_wet: int = 0
	var breeze_dry_wet: int = 0
	var breeze_dry_every_steps: int = 0
	var breeze_drift_snow: int = 0
	var fog_damp_wet: int = 0
	var fog_damp_every_steps: int = 0
	var fog_patch_radius_m: float = 0.0
	var fog_patch_density: int = 0
	var thunder_flood_max_cells: int = 0
	var thunder_crater_snow: int = 0


class TownTuning:
	extends RefCounted
	## The town that remembers (DESIGN 9): how many looks each address has,
	## from neglected to thriving. Named TownTuning because the global Town
	## (src/game/town.gd, P2.1) is the greybox hillside node.

	var looks: int = 0


class Pay:
	extends RefCounted
	## DESIGN 7 pay (tune) and the rainbow tip rule in DESIGN 6.

	var base: int = 0
	var per_permit_beyond: int = 0
	var free_permits: int = 0
	var max_tip_share: float = 0.0
	var broken_keep_ticket_share: float = 0.0
	var broken_keep_fine: int = 0
	var rainbow_tip_multiplier: float = 0.0
	## Share of pay + tips the Department's overhead is shown to be (DESIGN 7,
	## shown and never deducted: the company is paid the whole pay).
	var overhead_share: float = 0.0


class TeamDef:
	extends RefCounted
	## One row of the scripted team table (ARCHITECTURE 6): one team's share of
	## talking, usual level, sudden bursts, bumps and yelps.

	var id: String = ""
	var talk_share: float = 0.0
	var usual_db: float = 0.0
	var burst_every_s: float = 0.0
	var burst_db: float = 0.0
	var burst_s: float = 0.0
	var bump_every_s: float = 0.0
	var yelp_share: float = 0.0


class ScriptedTeams:
	extends RefCounted
	## The scripted teams of ARCHITECTURE 6 and the spreads around them: levels
	## vary around the usual level and in a burst, and bumps fall in a range.

	var step_s: float = 0.0
	var haul_s: float = 0.0
	var talk_hold_s: float = 0.0
	var level_spread_db: float = 0.0
	var burst_spread_db: float = 0.0
	var yelp_s: float = 0.0
	var bump_min_mps: float = 0.0
	var bump_max_mps: float = 0.0
	var teams: Array[TeamDef] = []


	func team(id: String) -> TeamDef:
		for team_def: TeamDef in teams:
			if team_def.id == id:
				return team_def
		return null


var cloud_sizes: Array[CloudSize] = []
var player: Player = null
var rope: RopeTuning = null
var umbrella: UmbrellaTuning = null
var weather: WeatherTuning = null
var mood: Mood = null
var hearing: HearingTuning = null
var ground: Ground = null
var reactions: ReactionTuning = null
var town: TownTuning = null
var pay: Pay = null
var scripted_teams: ScriptedTeams = null


func cloud_size(id: String) -> CloudSize:
	for size_def: CloudSize in cloud_sizes:
		if size_def.id == id:
			return size_def
	return null

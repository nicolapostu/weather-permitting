"""How often does a cloud go off during a 45 s haul? Numbers behind DESIGN 4.

Run: python3 spikes/balance/mood.py
The three teams are invented (ARCHITECTURE 6). Real ones replace them at Gates A and B.
"""
import random

SHOUT_DB, GAIN_PER_DB, GAIN_CAP = 9, 3.0, 45      # shouting, relative to your own voice
SOFT_DB, SOFT_CALM, QUIET_CALM = (-12, -4), 4.0, 1.5
BUMP_GAIN, BUMP_FREE = 6.0, 1.5                   # mood per m/s, and the speed that costs nothing
STEP, HAUL, RUNS = 0.1, 45.0, 4000

TEAMS = {  # talks, usual level dB, seconds between bursts, burst dB, burst s, seconds between bumps, yelps
    "careful": (0.25, -3, 200, 12, 0.8, 33, 0.1),
    "ordinary": (0.45, 0, 50, 15, 1.2, 18, 0.4),
    "chaotic": (0.70, 2, 20, 18, 1.6, 11, 0.7),
}


def goes_off(team, temper, rng):
    talks, usual, burst_every, burst_db, burst_len, bump_every, yelps = team
    mood, clock, burst, talking = 0.0, 0.0, 0.0, False
    while clock < HAUL:
        clock += STEP
        if rng.random() < STEP / 2.0:
            talking = rng.random() < talks
        if burst <= 0 and rng.random() < STEP / burst_every:
            burst = burst_len
        level = None
        if burst > 0:
            burst -= STEP
            level = rng.gauss(burst_db, 3)
        elif talking:
            level = rng.gauss(usual, 5)
        change = 0.0
        if level is None:
            change = -QUIET_CALM
        elif level > SHOUT_DB:
            change = min(GAIN_CAP, GAIN_PER_DB * (level - SHOUT_DB)) * temper
        elif SOFT_DB[0] < level < SOFT_DB[1]:
            change = -SOFT_CALM
        mood = max(0.0, mood + change * STEP)
        if rng.random() < STEP / bump_every:
            speed = rng.uniform(1.0, 4.5)
            if speed > BUMP_FREE:
                mood += BUMP_GAIN * speed * temper
            if rng.random() < yelps:
                burst = max(burst, 0.8)
        if mood >= 100:
            return True
    return False


if __name__ == "__main__":
    rng = random.Random(3)
    for element, temper in (("Drizzle", 1.0), ("Thunder", 1.5)):
        for name, team in TEAMS.items():
            share = sum(goes_off(team, temper, rng) for _ in range(RUNS)) / RUNS
            print(f"{element:8s} {name:9s} goes off in {share:6.1%} of hauls")

# Spikes

Small programs that answered one question each. Reference only: nothing in `src/` loads from here.

| Spike | Question | Answer |
|---|---|---|
| `ground_grid_bench.gd` | Can plain GDScript run the ground? | Yes: 0.6 ms a step in play, 3 to 4 ms at worst, five steps a second |
| `cloud_leash_probe.gd` | Is a cloud on a rope stable, and does size matter? | Yes, with up to 150 ms of delay each way. One person holds S and M; L carries them off |
| `net_probe.gd`, `tools/net_probe.sh` | Do separate processes stay in step? | Yes: four of them, 5 KB/s each, identical ground |
| `look/` | Can the look be made from code alone? | Yes: `docs/look-target.png` |
| `balance/mood.py` | Do careful and chaotic teams get different results? | 0%, 12% and 90% of hauls go wrong |
| `balance/progression.py` | How long until you own everything? | 39 to 51 shifts at ordinary quality |

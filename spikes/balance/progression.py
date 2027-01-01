"""How many shifts to buy everything? Numbers behind DESIGN 11.

Run: python3 spikes/balance/progression.py
"""
UPGRADES = {
    "Yard": (100, 500, 1800), "Rope rack": (150, 700, 2000), "Gramophone": (200, 800, 2400),
    "Still": (200, 900, 2600), "Cold store": (250, 1000, 3000), "Barrow": (300, 1100, 3200),
}
PERMITS = (300, 700, 1300, 2200)                       # Sun, Frost, Fog, Thunder
TICKETS = {1: 3, 2: 5, 3: 7, 4: 8}
PAY = {1: 1.5, 2: 1.0, 3: 0.8, 4: 0.75}
TIPS = 1.15


def play(players, quality):
    bob, shift, permits = 0.0, 0, 0
    owned = dict.fromkeys(UPGRADES, 0)
    bought_at = []
    while permits < len(PERMITS) or any(level < 3 for level in owned.values()):
        shift += 1
        day = (shift - 1) % 4 + 1                       # the fourth day is the inspection
        bob += TICKETS[players] * (55 + 22 * permits) * quality * PAY[players] * TIPS
        if day == 4 and permits < len(PERMITS) and bob >= PERMITS[permits]:
            bob -= PERMITS[permits]
            permits += 1
            bought_at.append(shift)
        keep_back = PERMITS[permits] if day in (2, 3) and permits < len(PERMITS) else 0
        while True:
            on_sale = sorted((UPGRADES[k][v], k) for k, v in owned.items() if v < 3)
            if not on_sale or bob - keep_back < on_sale[0][0]:
                break
            bob -= on_sale[0][0]
            owned[on_sale[0][1]] += 1
            bought_at.append(shift)
    gaps = [b - a for a, b in zip([0] + bought_at, bought_at)]
    return shift, sum(s <= 8 for s in bought_at), max(gaps)


if __name__ == "__main__":
    total = sum(map(sum, UPGRADES.values())) + sum(PERMITS)
    print(f"everything costs {total} bob")
    for quality in (0.65, 0.8, 0.95):
        for players in (1, 2, 3, 4):
            shifts, early, gap = play(players, quality)
            print(f"quality {quality:.2f}, {players}p: {shifts} shifts, {shifts / 4:.1f} h; "
                  f"{early} purchases in the first 8; longest wait {gap}")

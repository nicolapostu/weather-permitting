# Economy

Things players own, how they get them, and how that stays on the right side of the loot-box question. This is product design, not legal advice.

## 1. Five rules

They are enforced by tests in `tests/unit/test_itemdefs.gd` (`P7.3`). If a change breaks one, the change is wrong.

1. **Nothing random is ever sold.** No item that gives a random result has a price, can be traded or can be listed on the Market.
2. **There is no crate and no key.** A windfall is granted already resolved. The thing that falls from the sky and bursts open is an animation.
3. **Trading up is never a gamble.** Every recipe has exactly one known result.
4. **Nothing you can own changes how well you do.** Wearables have no stats, and no code in `src/sim` may read them.
5. **Odds are published** in the game, on the store page and in the repository, from the same file the drops are built from.

Why so strict: a crate that can be traded can be bought for money, and then it is a paid random item, whatever the game calls it. The same goes for buying ten commons on the Market to roll a random rare. Rules 1 to 3 close both doors.

## 2. What exists at launch

| How you get it | Umbrellas | Hats | Depot signs | Total | Trade and sell |
|---|---|---|---|---|---|
| Windfall, Yellow | 14 | 4 | 2 | 20 | yes |
| Windfall, Amber | 4 | 3 | 1 | 8 | yes |
| Windfall, Red | 1 | 1 | 0 | 2 | yes |
| Store, fixed price | 5 | 3 | 0 | 8 | no |
| Permit, one for each of six | 6 | 0 | 0 | 6 | no |
| **Total** | **30** | **11** | **3** | **44** | |

Rarity is a weather warning: Yellow, Amber, Red. An umbrella is one mesh with a 1024-pixel canopy texture, so most of this list is pattern work, and a new item is art plus one entry in `content/wearables.json`.

Store and permit items start out untradable on purpose. Turning trading on later pleases everyone; turning it off later angers the people who paid. It also keeps stolen cards from being turned into Market balance while the game is new.

Sample tags, in the house voice:

| Item | Warning | Tag |
|---|---|---|
| The Deckchair | Yellow | Blew off the pier in 1974. The deckchair is still looking for it. |
| Mrs Pell's Second-Best | Yellow | She has never said what happened to the best. |
| Linesman | Yellow | Raised once, at a picnic. Play has not resumed. |
| Bus Stop | Yellow | Waited forty minutes, then three came along. |
| The Understudy | Yellow | Plain black, and ready to go on at a moment's notice. |
| Someone's Wedding Hat | Yellow | Last seen leaving during the vows. |
| Forty Per Cent | Amber | Opens most days. |
| Estate Agent | Amber | Compact, characterful, some water damage. |
| Stained Glass | Amber | St Swithin's would like a word. |
| Crumb's Old Sign | Amber | Still smells of buns. |
| Technically a Gazebo | Red | Planning permission pending. |

## 3. Windfalls

| Setting (tune) | Value | Why |
|---|---|---|
| Playtime between grants | 45 minutes | about every third shift |
| Most per week | 8 | six hours of play; idling past that earns nothing. Steam's ceiling is 10 per window |
| Yellow, Amber, Red | 85%, 13.5%, 1.5% | each Yellow 4.25%, each Amber 1.69%, each Red 0.75% |

In the 12 hours it takes to finish the game once, that is about 16 windfalls: 13 or 14 Yellow, two Amber, and a one in five chance of a Red. Ten thousand such players would put about 2,400 Reds into the world.

**Steam decides, not us.** With no server of our own, the game may only *ask* for a drop; Steam tracks playtime and answers yes or no. The client cannot grant a chosen item, which is why an "earned key" does not work here. We ask once, at the results screen of a completed shift. No answer, no drop: the results screen must look finished without one.

## 4. Item definitions

`tools/itemdefs.gd` builds `build/itemdefs.json` from `content/wearables.json`. Never edit the output. You upload it on the Steamworks site.

| Ids | What |
|---|---|
| 1001 to 1999 | Yellow |
| 2001 to 2999 | Amber |
| 3001 to 3999 | Red |
| 4001 to 4999 | store |
| 5001 to 5999 | permit and achievement items |
| 9001, 9002, 9003 | one generator for each warning |
| 9100 | the windfall |

An id is forever. Retire an item by removing it from its generator, never by reusing its number.

```json
{ "appid": 0, "items": [
  { "itemdefid": 9100, "type": "playtimegenerator", "name": "Windfall",
    "bundle": "9001x850;9002x135;9003x15",
    "drop_interval": 45, "use_drop_window": true, "drop_window": 10080, "drop_max_per_window": 8,
    "tradable": false, "marketable": false },
  { "itemdefid": 9001, "type": "generator", "name": "Yellow warning",
    "bundle": "1001x1;1002x1;1003x1", "tradable": false, "marketable": false },
  { "itemdefid": 1001, "type": "item", "name": "The Deckchair", "display_type": "Umbrella",
    "description": "Blew off the pier in 1974. The deckchair is still looking for it.",
    "name_color": "d9a514", "tags": "warning:yellow;slot:umbrella;season:first",
    "icon_url": "https://YOUR-SITE/items/1001_s.png", "icon_url_large": "https://YOUR-SITE/items/1001_l.png",
    "tradable": true, "marketable": true },
  { "itemdefid": 2001, "type": "item", "name": "Forty Per Cent", "display_type": "Umbrella",
    "tags": "warning:amber;slot:umbrella;season:first",
    "exchange": "warning:yellow*8", "tradable": true, "marketable": true },
  { "itemdefid": 4001, "type": "item", "name": "The Nan", "display_type": "Umbrella",
    "price_category": "1;VLV200", "tradable": false, "marketable": false },
  { "itemdefid": 5003, "type": "item", "name": "Licensed: Sun", "display_type": "Umbrella",
    "promo": "ach:PERMIT_SUN", "tradable": false, "marketable": false }
] }
```

Generator lists are shortened here. Field names were checked against Valve's [schema page](https://partner.steamgames.com/doc/features/inventory/schema) on 1 January 2027; check the tag format on the Item Tags page before the first upload. Weights are relative: 850, 135 and 15 add to 1,000. `drop_window` is in minutes, so 10,080 is a week.

Icons are 200 by 200 and 2048 by 2048, on a public web address you control. They are rendered from the game's own meshes by the photo booth scene (`P7.2`), never drawn twice.

## 5. In the game

| Action | Steam call | Then |
|---|---|---|
| Open the wardrobe | `getAllItems` | cache; show the last known list if Steam is slow |
| Shift completed | `triggerItemDrop(9100)` | `inventory_result_ready`; zero items is a normal answer |
| Permit earned | unlock the achievement, then `addPromoItem(5001 to 5006)` | safe to repeat, grants once |
| Mend | `exchangeItems` with eight chosen Yellows and one Amber target | confirm first, showing exactly what will be used up |
| Buy | `requestPrices`, then `startPurchase` | Steam's own window takes the payment; wait for `inventory_full_update` |
| Show others | `serializeResult`, send the bytes; they use `deserializeResult` and `checkResultSteamID` | if it does not check out, show the plain black umbrella |

Call `destroyResult` on every handle. Never block the game on any of this: with Steam down, everyone simply wears what was cached.

## 6. Mending

Eight Yellows, any mix, become one Amber **the player picks**. Reds cannot be mended and only ever fall. This is the sink that gives spare Yellows a floor price and a reason to trade.

## 7. Store

Eight items, $1.99 for an umbrella and $2.99 for a hat, shown with real prices in the player's currency. No bundles that hide a price, no countdowns, no premium currency. Bob buys none of it.

## 8. Market

Items marked `marketable` can be listed by players. Steam takes its fee, and since 23 November 2026 the developer sets the game's own percentage, with an optional cap per sale. Start at **5%** with no cap. Steam's revenue share applies to what you collect.

**Not confirmed:** whether Valve holds back trading or Market access for items in a newly released game. I found no public rule either way. Ask in the Steam Inventory group before promising tradable items on the store page.

## 9. Testing it

| Stage | How |
|---|---|
| Development and CI | `SteamFake` keeps an inventory in a local file, honours the 45 minutes and the weekly cap against a fake clock, and rolls from the same table |
| First live test | your own App ID, item visibility Private: only accounts in your partner group see them. `generateItems` works for those accounts |
| Gate E | two real accounts: earn, mend, buy, refund, trade, list, sell |

## 10. Turn it on only when

- Gate D passed. Items do not fix a game people stop playing.
- All five rules have green tests, and the odds page matches the uploaded file.
- Each of: Steam offline, Steam slow, purchase cancelled, refund, item traded away while worn, full inventory.
- The store page says "In-App Purchases" and shows the odds link; the rating questionnaires mention random items earned by playing.

**What to expect from it.** Little, at first. The report's closest precedent earned about $4,050 in its best month from a peak of 194,000 players. The game's price is the business. Wearables pay for updates if it goes well.

# Design

The rules and numbers of the game. Numbers marked **(tune)** are starting values that survived a simulation, not a playtest. They live in `content/` and change there.

## 1. The game in one paragraph

Weather Permitting is a co-op delivery game for one to four players. The sky's permit has expired, so weather is now brewed at a depot and walked to the customer on a rope. Your cargo is a cloud. It is nervous, it is stronger than you, and it can hear you shouting. Every shift ends on time, and the depot, the town and the cloud you started with are all a little bigger when you come back.

**Three pillars.** When two ideas compete, the one that serves these wins.

1. **The cargo is alive.** The comedy comes from keeping something calm, not from fighting something.
2. **One mess causes the next.** Water runs downhill, puddles freeze, puddles conduct. Players should be able to explain every disaster afterwards.
3. **Every session finishes something.** Twelve minutes, a closing bell, a result that is saved.

## 2. World and voice

**What happened.** At nine o'clock on a Tuesday the sky's operating permit lapsed. Nobody at the Department of Overhead had posted the renewal. By five past, every cloud in the country had been impounded, and the sky has been the same blank grey-blue ever since, stamped PERMIT EXPIRED in red letters you can read from anywhere.

**What was missed.** One cloud was asleep in Nan Merriweather's shed in the hillside town of Little Mizzling. His name is Clement. Nan keeps him the way other people keep a sourdough starter: feed him, take a cutting, grow it on with a little sun or frost or thunder, and you have a working cloud. All the weather in the county is cut from Clement. He is a light sleeper who startles at loud noises, and so is every cloud cut from him. On a bad day Nan calls him Inclement.

**What you do.** Nan has handed you the depot, the ropes and a drawer of unpaid fines. Each kind of weather needs its own permit, and Inspector Vane will want to see it. Collect all six and you can file Form 1, the Application to Reinstate a Sky.

**What the wind took.** When the sky was switched off it was holding things: hats, umbrellas, washing, half a fence, a shop sign from Crumb's. Every so often something comes loose and lands on the depot lawn. That is a *windfall*, and it is finders keepers. Every wearable in the game is something somebody lost, and its tag says who.

**Why it keeps going.** A reinstated sky is licensed for one season. Then the form has to be filed again. That is the in-world reason for seasonal updates.

**Cast.** Nan Merriweather (retired, not really). Clement (cloud). Inspector Vane (always facing the wrong way). The Department of Overhead, known only through its forms; the cut it takes from your earnings is called overhead.

**Writing rules for every string**
- The town is serious about small things. Nobody knows they are funny and nobody winks at the player.
- A ticket line is 14 words or fewer. An item tag is one sentence, two at most.
- Forms are polite and unhelpful.
- No exclamation marks except from children. No pop-culture references, no memes, no jokes about the player being bad at the game.
- Currency is *bob*. It is never sold for money and never converts to anything.

## 3. The shift

| Stage | Length | What happens |
|---|---|---|
| Board | untimed | Everyone stands at the depot. Tickets are on the board. Ready up at the gate. |
| Shift | 12:00 | Brew, haul, deliver. New tickets appear at 3:00 and 6:00. |
| Closing bell | last 60 s | The church bell warns at 1:00. At 0:00 open tickets are scored as they stand. |
| Results | up to 75 s, skippable | Pay, fines with reasons, the front page of the *Mizzling Echo*, and a windfall if Steam grants one. |

**The Mizzling Echo** is a newspaper front page built from a screenshot taken at the shift's worst moment, with a headline assembled from what actually happened. Players can save it. It is the cheapest marketing the game has.

Four shifts make a **week**. The fourth is an **inspection** (section 9). A week is about an hour, which is meant to be one evening.

| Players | Tickets per shift | Pay multiplier | Largest cloud on tickets |
|---|---|---|---|
| 1 | 3 | 1.5 | M |
| 2 | 5 | 1.0 | L |
| 3 | 7 | 0.8 | L |
| 4 | 8 | 0.75 | L |

Difficulty follows player count only. There are no difficulty levels and no gear score. A shift cannot be failed, only badly paid.

## 4. Clouds

**Sizes (tune)**

| Size | Radius | Lift | One person can | Rain it holds |
|---|---|---|---|---|
| S | 0.7 m | 120 N | walk it and still jump | 15 s |
| M | 1.1 m | 320 N | walk it, half weightless | 25 s |
| L | 1.6 m | 820 N | be carried off by it; two people can hold it | 40 s |

**Elements.** Two are licensed from the start. Each permit is a new toy.

| Element | Permit | What it does to the ground | How it handles | Temper |
|---|---|---|---|---|
| Drizzle | from the start | wets, then floods | steady | 1.0 |
| Breeze | from the start | dries slowly, pushes people, laundry and other clouds | pulls sideways | 1.1 |
| Sun | week 1 | warms, dries, melts | floats high, calms clouds near it | 0.7 |
| Frost | week 2 | freezes puddles, lays snow | sinks low, makes the rope slippery | 0.9 |
| Fog | week 3 | hides things, including unlicensed clouds from Inspector Vane | spreads out, hard to steer | 0.6 |
| Thunder | week 4 or 5 | strikes the tallest thing nearby, electrifies puddles | strongest lift | 1.5 |

**Thunder arrives before its permit does.** A storm is the best thing in the game, so nobody should wait five hours for one. Stray thunderclouds wander into town from the first week. Bringing one home is a Collection ticket, it is unlicensed the whole way, and it is the first inspection. The permit lets you brew your own.

**Mood** runs from 0 to 100 and is shown on the cloud itself: colour, face and shake. A small ring appears on the HUD only for the cloud you are holding.

| Band | Mood | What you see |
|---|---|---|
| Calm | 0 to 39 | white, slow bob |
| Uneasy | 40 to 69 | grey, looking around |
| Upset | 70 to 99 | dark, frowning, rumbling, drops falling |
| Goes off | 100 | empties 40% of itself in 4 s onto whatever is below; thunder strikes three times. Then back to 30. |

| What changes mood (tune) | Effect |
|---|---|
| Normal talking | nothing. Talking is free. |
| Shouting within 8 m (fades to nothing at 14 m) | +3 per second for each decibel past *your own* shouting point, up to +45 per second |
| Talking softly to it | −4 per second |
| Quiet | −1.5 per second |
| Patting it (hold, within reach) | −10 per second |
| Humming (a button, no microphone needed) | −5 per second |
| Bumping into something | +6 for each m/s of impact above 1.5 m/s |
| Lightning within 12 m | +25 |
| Church bell, school playground, barking dog | like a shout, at marked places and times |

All gains are multiplied by the element's temper. In a simulation of 45-second hauls with these values, a careful team never set off a rain cloud, an ordinary one did 12% of the time and a chaotic one 90%.

**The microphone is never required.** Humming replaces soft talk, town noises replace shouting, and the host can switch off *Clouds listen to voices*. Loudness is measured on each player's own machine, so the hook works for groups who talk on Discord, and with voice chat off no audio leaves that machine.

## 5. Hands, rope and umbrella

**Player.** Third person, because the cargo floats above your head and because you should see your own umbrella. Walk 4 m/s, run 6 m/s (not while holding M or L), 70 kg. The camera pulls back and tilts up to keep a held cloud in frame.

**Rope.** Rest length 1.5 m, springy after that. Anyone can take a second rope on an M or L cloud. Ropes can be handed over, dropped, or **moored** to a bollard. Mooring is what makes solo play work. A dropped cloud rises to about 7 m and drifts with the wind until somebody hooks it.

**Umbrella.** Everyone always has one. It is the only tool, and the main thing people collect skins for: one mesh, a big round canvas, always in view.

| | Open | Closed |
|---|---|---|
| Use | keeps rain and hail off you, slows a fall to 2.5 m/s, nudges a cloud without upsetting it | hooks a rope up to 5 m away, presses buttons, pokes |
| Risk | wind takes hold of it | none, but you get wet |

Hats blow off in strong wind and can be picked up by anyone. They always return to their owner at the end of the shift.

## 6. The ground

The town is a 96 by 96 m hillside split into 1 m cells. Each cell holds wetness, temperature and snow. Players see it as darker ground, shine, ice and white. They never see a number.

- **Water runs downhill** at roughly 1 m per second once a cell is flooded. Order of addresses on the hill is therefore level design.
- **Ice** is slippery: stopping distance goes from about 0.3 m to at least 3 m.
- **Live puddle:** lightning that hits a puddle electrifies every connected puddle cell for 3 s and sits everyone standing in it on the floor for 2 s.

| On the ground | Drizzle | Breeze | Sun | Frost | Fog | Lightning |
|---|---|---|---|---|---|---|
| Dry | damp, then a puddle | nothing | warm | snow | damp, slowly | scorch mark |
| Puddle | deeper, runs downhill | dries slowly | steams into a small fog patch | ice | nothing | live for 3 s |
| Ice | wet ice, worse | nothing | puddle | thicker | nothing | cracks into a puddle |
| Snow | slush, then a puddle | drifts downwind | melts to a puddle | deeper | nothing | small crater |

Cloud on cloud: Drizzle beside Sun makes a **rainbow**, and every ticket under it pays double tips. Breeze pushes other clouds. Fog hides them.

## 7. Tickets

A ticket is an address, something to achieve there, sometimes something to avoid, and a price. Ground-state tickets are scored from the ground itself, so any method that works counts.

| Template | Done when | Example |
|---|---|---|
| Soak | 70% of the plot is wet, held 5 s | Mr Tansy, Allotments: "Beans are sulking. A good soak, please, and mind Mrs Pell." |
| Dry | 90% of the plot is dry | Mrs Pell, Laundry: "It was dry when I hung it out." |
| Freeze | 70% is ice | Skating Club, Pond: "Solid enough for the Major, please." |
| Snow | 70% has snow | Miss Flood, School: "Thirty children have asked for a snow day. So have I." |
| Fog in | 70% covered for 30 s | The Silver Band, Bandstand: "Enough fog that nobody sees who comes in late." |
| Wind | steady wind for 30 s | Crumb's Windmill: "No wind, no flour. No flour, no buns. You see how this affects you." |
| Strike | lightning hits the rod, 1 to 3 times | Mr Toll, St Swithin's: "The clock stopped at ten past four. One bolt. One." |
| Rainbow | a rainbow over the plot for 20 s | The Green: "It's for the photographs." |
| Live delivery | a calm cloud arrives with its rain still in it | The Green: "She's six and wants a cloud. A nice one." |
| Collection | a stray cloud is brought back to the depot. Strays are M for one player, L for more | Harbour Steps: "There's a wild one down here. It's eaten the bunting." |

**Keep conditions** ride on some tickets or stand alone: keep dry, keep quiet, no frost, no lightning. Mrs Pell, Laundry: "I am paying you to do nothing. Do it carefully."

**Pay (tune).** Base 55 bob plus 22 for each permit beyond the first two. Quality runs from 0 to 1 on how much of the goal was met and for how long. Tips add up to 30% for speed and good manners. A broken keep condition costs half that neighbour's ticket, or a 15 bob fine if they had none. The Department's overhead is shown, and already included in these figures.

## 8. Little Mizzling

Listed from the top of the hill to the bottom. Water visits them in this order. **Slice** marks the five in the vertical slice and the demo.

| Address | Who | Wants | Goes wrong when | |
|---|---|---|---|---|
| Merriweather's Depot | Nan, Clement | home | Clement wakes up | **Slice** |
| Crumb's Windmill | the Crumbs | Breeze | flour meets rain | |
| Hale's Glasshouse | Professor Hale | Sun, Fog | hail, or a loud strike, breaks panes | |
| The School | Miss Flood | Snow | playtime: the noise upsets clouds | |
| The Allotments | Mr Tansy | Drizzle | frost; and the runoff goes to Mrs Pell | **Slice** |
| St Swithin's | Mr Toll | Thunder | the bell rings on the half shift | |
| Pell's Laundry | Mrs Pell | Breeze, Sun, peace | anything wet, from anywhere uphill | **Slice** |
| The Bandstand | the Silver Band | Fog, rainbows | brass instruments and lightning | **Slice** |
| The Green | birthdays, fetes | live clouds, rainbows, wind for kites | children shout | |
| Watt's Workshop | Miss Watt | Thunder | nothing; she is delighted | |
| The Pond | Skating Club, ducks | Drizzle, Frost | thaws with people on it | **Slice** |
| Harbour Steps | Captain Ebb | Fog, collections | it is the bottom of the hill | |

## 9. What persists

**Your company** is yours on every machine. In someone else's game you work at their depot, and you still bank full pay and discoveries in your own company.

**Depot.** Six things to improve, three levels each. Every level changes how the depot looks.

| Upgrade | Does | Level 1 | 2 | 3 |
|---|---|---|---|---|
| Yard | room, paths, somewhere to hang signs | 100 | 500 | 1,800 |
| Rope rack | longer rope; a second and third rope to hand | 150 | 700 | 2,000 |
| Gramophone | calms clouds near the depot, then across the square | 200 | 800 | 2,400 |
| Still | brews faster; M then L clouds sooner | 200 | 900 | 2,600 |
| Cold store | keeps 1, 2, 3 finished clouds for the next shift | 250 | 1,000 | 3,000 |
| Barrow | wheels one S cloud, then M, then a pair | 300 | 1,100 | 3,200 |

**Permits and inspections.** The fourth shift of a week is an inspection: one large ticket with a twist, watched by Inspector Vane. The first is always a stray thundercloud, brought home quietly. Pass it and you may buy the next permit: Sun 300, Frost 700, Fog 1,300, Thunder 2,200. Fail and next week has another. Between inspections Vane walks a fixed loop. A cloud you have no permit for, or one going off in his sight, is a fine with a written reason. Rain on him and he has to hold his umbrella instead of his pen.

**Clement** grows with your company, from a puff in a jar to a cloud the size of a barn. He lives in the yard, he can be patted, and he is the progress bar.

**The Almanac** records every kind of weather you have brewed: 6 elements and 15 blends.

**The town** remembers. Each address has four looks, from neglected to thriving, and moves up when you have served it well. Gardens fill in, the pond gets ducks, the band gets a drummer.

**Form 1.** With six permits and nine Almanac blends you can file the form. One final shift follows with the sky switched back on: real weather, every cloud loose, the whole town out. Then the licence runs for one season and the stamp returns with a new date.

## 10. Blends

Two elements in the Still make a blend. Fifteen pairs, all real weather words. Nine at launch, six held back as the first updates.

| | Breeze | Sun | Frost | Fog | Thunder |
|---|---|---|---|---|---|
| **Drizzle** | Squall: sideways rain, gets through windows | Sun Shower: carries its own rainbow | Hail: bounces, breaks glass | Mizzle: soaks without puddles, so nothing runs downhill | Downpour: a plot in 5 s, a strike every 6 s |
| **Breeze** | | Thermal: an updraft that lifts people to the rooftops | *Northerly: freezes and shoves* | Haar: a fog bank that rolls downhill by itself | *Twister: picks up whatever is not nailed down* |
| **Sun** | | | Diamond Dust: settles every cloud within 10 m | *Fogbow: a rainbow that lasts all shift* | *Heat Lightning: strikes without a sound* |
| **Frost** | | | | *Rime: ice on everything, umbrellas included* | Thundersnow: snow cover and strikes |
| **Fog** | | | | | *Ball Lightning: follows the loudest player* |

*Italic* = after launch.

## 11. Progression budget

Everything above costs 25,700 bob. Simulated with these prices, a team of ordinary quality owns all of it in 39 to 51 shifts depending on player count, or 10 to 13 hours. The first eight shifts bring seven to nine purchases, and the longest dry spell is six shifts. Across weak to excellent teams the range is 34 to 66 shifts. `P1.9` turns this into a test so a price change cannot quietly break it.

The model behind those figures: a shift pays *tickets × (55 + 22 × permits beyond the first two) × quality × the player multiplier × 1.15 for tips*. Ordinary quality is 0.8, weak 0.65, excellent 0.95. The company always buys the cheapest thing it can afford, but in the second and third shifts of a week it keeps back the price of the next permit. Permits are bought on the fourth shift. A shift with its results takes 15 minutes.

## 12. Look and sound

`docs/look-target.png` is the reference, rendered in Godot from code-generated parts. Flat-shaded low-poly shapes, warm town, cool empty sky, one red stamp. Clouds are clusters of faceted balls with two dot eyes. People are raincoats with a head, boots and floating hands, animated in code. One palette texture, no photo textures, no outlines.

Sound carries the mood. Clouds hum when calm and grumble before they go off, so a player looking the other way still knows. Customers mumble rather than speak. Music is small, acoustic and leaves room for voices.

## 13. Interface and access

- Playable start to finish with a controller. Nothing needs a mouse.
- Text is at least 18 px at 1280 by 800, and can be scaled to 150%.
- Ground states and cloud moods must be readable in greyscale: shape and motion, not only colour.
- Remappable inputs, hold or toggle for every held action, camera shake off switch, separate volume for voices, subtitles for sounds that matter.
- The first shift teaches by ticket: one Soak, one Wind, one Keep dry. No tutorial window.

## 14. Scope

| | Demo | Launch |
|---|---|---|
| Addresses | 5 | 12 |
| Elements | Drizzle, Breeze, a stray Thunder, then Sun | 6 |
| Blends | 1 | 9 |
| Ticket templates | 6: Soak, Dry, Wind, Rainbow, Live delivery, Collection | 10 |
| Depot upgrades | level 1 of each | all 18 |
| Wearables | none | 44 (see ECONOMY.md) |
| Arc | week one and its inspection, then one shift with the new Sun permit: about 75 minutes | Form 1 |

**If you fall behind, cut in this order** and stop as soon as you are back on schedule: Workshop packs; blends beyond the first five; the last four addresses; Mending; Inspector Vane's patrol (keep the inspections); the store (drops alone can launch). **Never cut:** mood and voice, runoff, the closing bell, controller support, the performance gate.

**Not in this game:** PvP, public matchmaking, dedicated servers, accounts of our own, paid random items, daily streaks, expiring passes, generated levels, vehicles you drive.

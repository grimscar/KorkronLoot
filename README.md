# Kor'kron Loot

Soft reserve loot for the Kor'kron guild on WoW: Forever, for raids and 5-man dungeons. Type `/kl` to open it.

## TL;DR

### With the addon

1. **Get it:** in [WowUp](https://wowup.io), choose **Install from URL**, paste `https://github.com/grimscar/KorkronLoot`, click **Import**, then **Install**.
2. **Reserve:** when the run starts, or when you join late, a window pops up. Pick your 2 items, then click **Save**. Is one for your off spec? Click the button next to it, so it says **Off Spec**. Missed the window? Type `/kl sr`.
3. **Roll:** when you can roll on an item, a window pops up. Click **Main Spec** or **Off Spec** (or **Roll** if you reserved it). Greens are left to the game.

### Without the addon

1. **Reserve:** when the loot master posts "Soft reserves are open" in raid chat, whisper them `!sr` and shift-click the item in: `!sr [Item]`. Do it again for your second, or put both in one whisper. For your off spec, write `!sr os [Item]`. Joined late? The loot master's addon whispers you how.
2. **Check:** whisper the loot master `!sr` to see your reserves, or `!sr clear` to start over.
3. **Roll:** when raid chat calls a roll, do what it says: `/roll` for Main Spec, `/roll 99` for Off Spec.

**Master loot runs** (raid chat says "Master loot this run"): nobody reserves. Skip the reserve step and just roll.

## How our loot works

1. Once the group is formed, its **Master Looter** clicks **Start** and is the run's loot master. Every raider picks **2 soft reserves** (the loot master can set another number, 1 to 5). The loot master can give someone **extra reserves** (up to 2 more), even in the middle of a run.
2. When an item drops:
   - **One person reserved it:** it's theirs, no roll.
   - **Several people reserved it:** a **Main Spec** reserve beats an **Off Spec** one, without a roll. If more than one of them reserved it for Main Spec, only those roll. Off Spec reserves are next: for another copy, or when nobody reserved it for Main Spec. Putting two of your reserves on the same item gives **+10** on that roll (an item can be reserved twice at most).
   - **Nobody reserved it:** free roll. **Main Spec** (`/roll`) beats **Off Spec** (`/roll 99`).
   - **Nobody rolls:** it goes to the disenchanter.
3. Ties re-roll between the tied players. Once you win a reserved item, that reserve is used up.

**Greens** are left to the game: the loot master only handles blue and better items.

**Master loot runs** (for raids whose loot nobody knows yet): nobody reserves. The loot master asks for rolls on each item, **Main Spec** (`/roll`) or **Off Spec** (`/roll 99`), and gives it to the player they pick.

## For raiders

- When soft reserves open, a picker pops up. It also does when you join late, and when the loot master unlocks reserves and you haven't picked yet. You can also use `/kl sr` or right-click the minimap button.
- The picker lists this run's loot boss by boss (when the loot master has a loot table set), so you can just click what you want. You can also search by name, or **shift-click** an item into the search box from your bags, chat or AtlasLoot. Dragging an item onto a slot works too.
- When you can roll on something, a roll window appears with the right buttons. Typing `/roll` works just as well (`/roll 99` for Off Spec, on an item nobody reserved).
- Every reserve is for your Main Spec, unless you click the button next to it in the picker, so it says **Off Spec**. An item reserved twice is for one or the other, not both.
- Item tooltips show who reserved what, and for which spec.
- **No addon?** Whisper the loot master `!sr [item link]`, or `!sr os [item link]` for your off spec. Whisper `!sr` to see your reserves, or `!sr clear` to start over. No answer? The game hides whispers from addons during a boss fight, so whisper again once the loot master's fight is over.
- **Given an extra reserve?** The loot master's addon whispers you, and your picker opens with another slot. Even while reserves are locked you can fill your empty slots (in the picker or with `!sr [item]`), but the ones you already picked stay as they are.

## For the loot master

- Form the party or raid and set its loot method to **Master Looter**. Then the Master Looter opens Kor'kron Loot and clicks **Start**. Everyone in the group running the addon gets the reserve picker; people without it are told in chat to whisper you `!sr [item]`.
- **Only the Master Looter can start a run,** with soft reserves or without. Anyone else who tries is warned that they aren't the Master Looter. Raiders' addons follow the Master Looter's run and no other: whoever joins with a run of their own still open gets yours, and theirs closes.
  - Raiders on 1.9.2 or older aren't protected: if somebody in the raid has a run open in an old version, theirs can take them over. Your chat then says who it is, and what they should type.
- **If someone else becomes Master Looter during a run,** raiders keep the run they have, but people who join don't get it until you're Master Looter again. For the new Master Looter to take over, they type `/kl end` and click **Start**; everyone then picks their reserves again.
- **People who join late:** while reserves are open, they get the picker too. If yours can't find the addon on someone, it asks for it twice, then whispers them about half a minute after they join: whisper me `!sr` and shift-click your items in. If someone has the addon but it doesn't pick up your run, your chat says so instead, with what they should type. Each person gets it once per run. If reserves are locked when they join, it waits until you unlock them. Turning off **Post rolls and winners in party/raid chat** in Settings stops these whispers.
- **Lock** reserves once everyone has picked. **Post list** and **Who's missing** post to raid chat.
- **Extra reserves:** right-click a raider on the **Reserves** tab and choose **Give an extra reserve** (up to 2 each) or **Take back an extra reserve**. Raid chat is told, and whoever gets one is whispered and sees their picker open. It works while reserves are locked too: that raider can then fill their empty slots, never change the ones they picked. Extras last for the run; the next **Start** puts everyone back at the usual number. A reserve picked mid-run counts for corpses opened after it.
- Opening a corpse shows the **Loot** tab. Each drop already knows its rule, so you can:
  - click **Give** for single reserves;
  - click **SR roll** or **Start roll**, then **Give** to the winner;
  - use the **...** button to hand an item to anyone, disenchant it, or start a free roll instead. During a roll it also has **Enter a roll**, for rolls you read in chat that the addon couldn't (e.g. from someone without the addon).
- The **Rolls** list next to the items shows every roll on an item as it comes in, highest first, with Main Spec before Off Spec, and a **Give** button next to each player. Click an item to see its rolls.
- **Master loot runs:** set **Soft reserves** to **Off: master loot** in Settings before you click **Start**. Nobody reserves; click **Request rolls** next to an item, watch the Rolls list, then **Give** it to the player you pick. Turn soft reserves back on for runs with reserves.
- Choose the **disenchanter** at the bottom of the Loot tab.
- **Greens are left to the game.** At **Start** the addon sets the game's loot threshold to **Rare** (or whatever **Soft reserve rules for** says in Settings) if you lead the group. The game then hands out greens itself, and only blue and better come to you. If the threshold is ever wrong, the Loot tab says so, with a **Fix threshold** button.
  - **To have Kor'kron Loot run greens instead,** set **Greens below that** to **BoE roll, BoP disenchant** in Settings. Start then sets the threshold to Uncommon, so greens come to you:
    - When you open a corpse, BoP greens go to the disenchanter and BoE greens start a Need/Greed roll on their own. You can close the corpse and keep killing.
    - Green rolls run side by side, each numbered (#1, #2, ...).
    - Raiders with the addon click Need or Greed. Without it, they type the ranged roll from the announcement (#1: Need `/roll 101 200`, Greed `/roll 201 300`) or whisper you "need 1".
    - Reopen corpses later and every finished green is handed out automatically.
- **Roll all** at the bottom of the Loot tab rolls for everything left on the corpse, one item after another.
- The **Trades** tab lists every item that can still be traded, who holds it and how long is left. This works for raiders running the addon, and only if the game gives a trade window.
- When you click Start inside a dungeon or raid, its **loot table** is picked for you, if you have AtlasLoot installed. Raiders don't need AtlasLoot themselves. Use **Loot table** to choose another instance, for example when you start outside the entrance.
- **This Run** lists everything handed out. **End** closes the session. Don't forget it: until then, the addon treats anyone who joins your group as joining the run. A run you never end closes by itself after 12 hours, or when you join a group whose Master Looter has a run going.
- **Settings:** soft reserves on or off (master loot), how many reserves each raider gets (1 to 5), roll timers (type a number or use − / +, any time), double-reserve bonus, which quality uses soft reserves, what happens to greens, chat announcements, and **Build item search**. That button teaches the addon every classic and Forever item name; it takes a few minutes and only needs doing once.

## New Forever dungeons

AtlasLoot only partly knows the loot of Forever's new dungeons and raids. Kor'kron Loot fills the gaps itself: whenever someone running the addon loots a boss, it notes what dropped and shares that with the guild. After one kill by anyone in the guild, that boss's loot shows in everyone's reserve picker. Until then, raiders can shift-click an item into the picker once they've seen it (from chat or a guildmate's link).

## Guild Loot

Every item handed out goes into the guild loot ledger, which is kept permanently and shared with guildmates who run the addon. The **Guild Loot** tab has two views. Both can show the last 30 days, the last 90 days or all time, everything or just one rarity (only the epics, say), and search by player or item. The counts and the luck follow the period and the rarity.

**Items** shows who got what:
- items per player, split into soft reserve, main spec, off spec and disenchant;
- click a player to list their items.

**Rolls** shows who rolled on what, and how lucky they were:
- everyone's rolls by kind: **SR Need** and **SR OS** (on an item they had reserved for Main Spec, or for Off Spec), **MS** and **OS** (on an item nobody had reserved) and **Pass** (they could have rolled and didn't), then how often they rolled and won;
- click a raider, or **Everyone**, for the details: how often each kind won, and every item they rolled on, who got it and with what roll. Hover an item's row to see everyone's roll on it.
- **Roll luck** compares the rolls you won against other people with a fair share: with three people rolling, a third of a win each. **Drop luck** compares how often something you need drops with the average raider. Poor is red, good is green. It takes 5 rolls against others, or 10 drops, before it says.
- An item that was theirs by reserve without a roll is counted apart. Greens and cancelled rolls aren't counted.

The ledger syncs at login and when a run ends; **Sync** does it on demand.

## Consumables

The **Consumables** tab shows the potions, flasks, elixirs, Jujus, runes, food, scrolls, sharpening stones and oils, bandages, explosives, ammo and class reagents that guildmates running the addon carry, so the raid can check its supplies before the pull.
- **By player:** everyone who shares, with their bags and, separately, their bank as of their last visit, and how fresh each list is.
- **By item:** each consumable with the guild's total in bags and in banks, and who has the most; hover the names for everyone's counts.
- **Raid check:** everyone in your raid with their spec and how much of their spec's list they carry, the least ready first. Nobody has to set anything: the spec is the talent tree with the most points. Click a raider to see their list, item by item: in their bags (how many), only in their bank, or missing. Any one item of a line counts, for example Juju Power or Elixir of Greater Strength. Situational items (against Demons or Undead, Engineering only, fight by fight) are listed apart and never count as missing. Along the top, the raid's biggest gaps: how many raiders don't have each item in their bags. Outside a group, it checks your own list.
- Hover an item to see what it does and what it doesn't stack with. **Stacking rules** lists how flasks, elixirs, food, potions and the rest stack on Forever.
- **This raid only** shows just your party or raid. The search box finds a player or an item (or, on the raid check, a spec). **Refresh** asks guildmates who are online for their latest list.

Your own list and your spec are shared automatically. Open your bank once so it's included. Only consumables, ammo and class reagents are shared, never gear or materials. To stop, untick **Share my consumables with the guild** in Settings, and guildmates forget yours.

## Attendance

While a run is going in a raid group (soft reserves or master loot), the loot master's Kor'kron Loot records the raid's attendance: everyone in the raid, with the addon or without, how long they were there and which boss kills they were there for, plus the guild members who were online but not in the raid. It's shared with the guild like the loot ledger.
- **Does this run count?** At **Start** in a raid group (or when the group turns into a raid), the loot master is asked whether the run counts for raid attendance. Pick **Doesn't count** for extra runs, so they never count against anyone. Raiders see the answer on their window's top line.
- The **Attendance** tab opens on **Overall**: how many **Mount Hyjal**, **Onyxia's Lair** and **Barrow Deeps** raids each guild raider was part of, with a mark for every night they were there, and how many of the guild came each night. Hover a night or a raider for more.
  - **All raids** shows everything, **Counts** only the raids that count for attendance, and **Doesn't count** only the extra ones, with those nobody has decided on yet.
  - Someone was part of a raid if they were there for 10 minutes or a boss kill. A raid recorded by two people counts once. Raids with fewer than five guild members are left out, and so are runs left open for more than 12 hours.
- **Raid by raid** lists every run: who was in the raid, for how long and for how many bosses, and who was online but not in it. The run's loot master, and the Guild Master for any run, can switch it between **Counts** and **Doesn't count** at any time.
- With Kor'kron Roster installed, each player's raids show on their player card and on their **Raider Card**.

## If something doesn't work

Raiders: let an officer know. Officers and the Guild Master: type `/kl errors` and send a screenshot of what it shows. `/kl debug` turns on extra chat lines about what the addon sees when a corpse is opened and rolls happen. These two commands only work for Hearth-Caller and higher ranks.

Inside instances, Forever's client can hide `/roll` results from addons. When that happens, the loot master's addon rolls for anyone who clicks the roll window's buttons and posts the numbers in chat. For raiders without the addon, the loot master types their roll in with **... > Enter a roll**.

## Commands

`/kl` `/kl sr` `/kl start` `/kl lock` `/kl unlock` `/kl post` `/kl missing` `/kl end` `/kl de <name>` `/kl items` `/kl minimap` `/kl help`

Hearth-Caller and higher only: `/kl errors` `/kl errors clear` `/kl debug`

## Installing

Extract the zip into `World of Warcraft\_forever_\Interface\AddOns`, so you end up with an `AddOns\KorkronLoot` folder. Delete any old `KorkronLoot` folder first.

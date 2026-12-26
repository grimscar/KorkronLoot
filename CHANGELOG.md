# Changelog

## 1.11.0

- **New: who rolled on what, who won, and how lucky they were.** The **Guild Loot** tab has two views now: **Items**, as before, and **Rolls**.
  - **Everyone's rolls by kind:** **SR Need** and **SR OS** (on an item they had reserved for Main Spec, or for Off Spec), **MS** and **OS** (on an item nobody had reserved) and **Pass**, then how often each raider rolled and won.
  - **Click a raider** to see it in words ("Rolled 10 times and won 3 times"), with every item they rolled on, who got it and with what roll. It opens on you. **Everyone** adds the whole guild up.
  - **Roll luck** is how many rolls against other people you won, next to a fair share. **Drop luck** is how often something you need drops, next to the average raider. Poor is red, good is green; after only a few rolls or drops it doesn't say yet.
  - **Hover an item's row** to see everyone's roll on it.
  - The loot master's addon records the rolls and shares them with everyone in the guild who has this version. It starts late in the raid of December 22: before that, only the winning roll was kept.
- **New: only the epics, or any other rarity.** The new button next to the period on the **Guild Loot** tab shows all rarities, or just **Legendary**, **Epic**, **Rare** or **Uncommon** items. Both views follow it, with their counts and luck, so a pile of blues doesn't look like a lot of loot any more.
- **New: reserve for Main Spec or for Off Spec.** Every reserve is for your Main Spec, unless you click the button next to it in the reserve window or whisper `!sr os [item]`.
  - **Main Spec beats Off Spec, without a roll.** A tank who reserved a shield gets it, even if a DPS warrior reserved it for their off spec. If several people reserved it for Main Spec, only they roll.
  - **Off Spec reserves are next:** for another copy, when nobody reserved it for Main Spec, or when none of those people roll. They still come before everyone who didn't reserve it.
  - The **Reserves** tab, item tooltips and the list posted in chat show which reserves are for Off Spec. Raiders on an older version can only reserve for Main Spec.
- **New: raid attendance in charts.** The **Attendance** tab opens on **Overall** now:
  - **Who comes to what:** a bar for every raider, with how many **Mount Hyjal**, **Onyxia's Lair** and **Barrow Deeps** raids they were part of, and a mark for each night they were there.
  - **Every raid night** is a column, with how many of the guild came. Hover it for the bosses killed.
  - **Counts** shows only the raids that count for attendance, **Doesn't count** only the extra ones, and **All raids** both together.
  - Someone was part of a raid if they were there for 10 minutes or a boss kill. Raids with fewer than five guild members and runs left open for more than 12 hours are left out.
  - Every run is still there under **Raid by raid**, with a bar for how long everyone stayed.
- **Fixed: a loot window that opened twice forgot its rolls.** When the game opened a corpse's loot window again while it was still open, the item being rolled for lost its roll, and raid chat could name somebody else as the winner after it was handed out.
- **Fixed: boss kills missing on the Attendance tab.** In some parts of Mount Hyjal a kill counted for nobody, so raiders showed fewer bosses than they were there for. Runs recorded before this version keep their old numbers.
- **Fixed:** items on the **Guild Loot** tab could stay a number, like "[item 20725]", until you scrolled.

## 1.10.1

- **Fixed: buttons without a name.** After starting the game, the **Reserves** tab and the **Start** button could be blank when you opened the window.

## 1.10.0

- **Only the Master Looter can start a run now,** with soft reserves or without. Form the party or raid, set the loot method to **Master Looter**, then that person opens `/kl` and clicks **Start**. Anyone else gets a warning that they aren't the Master Looter, and before the loot method is set that's everyone. Starting a run on your own isn't possible any more either.
- **Fixed: someone else's run could take over the raid.** If a raider came with a run of their own still open, they never got the raid's run. If they were a raid assistant too, everyone else's addon jumped to their run and back whenever somebody joined or zoned in, and reserves ended up in the wrong run. Now everyone's addon follows the Master Looter's run and no other, and your own run closes when you join a group whose Master Looter has one.
  - **Everyone needs this update for it to work.** Raiders on 1.9.2 or older can still be taken over by somebody's old run. The loot master's chat then says whose it is, and what they should type.
  - **If someone else becomes Master Looter during a run,** raiders keep the run they have. People who join get it once the loot master is Master Looter again.
- **People who join late can reserve right away.** While reserves are open:
  - **With the addon,** the reserve window pops up when they join. If reserves are locked at that moment, it pops up when the loot master unlocks them.
  - **Without the addon,** the loot master's addon whispers them, about half a minute after they join, to whisper back `!sr` with their items shift-clicked in. Each person gets it once per run. Turning off **Post rolls and winners in party/raid chat** in Settings stops it.
- **An extra reserve tells the raider.** Whoever the loot master gives an extra reserve gets a whisper, and their reserve window opens with the new slot. If it was already open, it keeps what they had picked so far.
- **New in Settings: Reserves per raider.** The loot master can set how many soft reserves everyone gets, from 1 to 5 (2 as before). It counts from the next **Start**.
- **A run nobody ended closes by itself after 12 hours.** Before, your own forgotten run kept your addon from joining the next raid's reserves, and it kept recording attendance.
- **Fixed: coming back to the raid could cost you your reserves.** If you left the group and came back, the reserve window showed empty slots, and clicking **Save** then cleared what you had picked. Now it shows your reserves.
- **Fixed: joining during a boss fight.** The game holds back addon messages while the loot master is in a boss fight, and the addon lost them: whoever joined then never got the run. They now go out when the fight is over, and so do the addon's chat lines.
- **Fixed, in big raids:** while the addon was still catching a late joiner up, older information could arrive last. An extra reserve disappeared again, locked reserves showed as open, or the loot table switched back.

## 1.9.2

- **Greens are left to the game now.** The loot master only handles blue and better items. **Start** sets the game's loot threshold to **Rare** (whatever **Soft reserve rules for** says in Settings) when the loot master leads the group, so the game hands out greens itself. A loot master who doesn't lead is told to ask the leader.
- This update switches everyone's **Greens below that** setting to **Leave to the game** once. To have Kor'kron Loot roll greens again (Need/Greed on BoE greens, BoP greens to the disenchanter), switch it back to **BoE roll, BoP disenchant** in Settings. Start then sets the threshold to Uncommon, as before.
- The **Loot** tab tells you when the game's loot threshold doesn't match that setting, with a **Fix threshold** button for the group leader.

## 1.9.1

- **Raid check:** Elixir of the Grizzly now counts as a warrior's Strength elixir, alongside Juju Power and Elixir of Greater Strength. They don't stack with each other.

## 1.9.0

- **New: extra soft reserves.** The loot master can give a raider more than 2 reserves: right-click them on the **Reserves** tab and choose **Give an extra reserve** (up to 2 extra each), or **Take back an extra reserve**. Raid chat is told.
  - **Mid-run too, even with reserves locked:** that raider can fill their empty slots, in the picker (it grows a slot) or by whispering `!sr [item]`, but can't change or remove the reserves they already picked. Everyone else stays locked.
  - A reserve picked mid-run counts for corpses opened after it. Extras last for the run: the next **Start** puts everyone back at 2.
  - An item can be reserved twice at most, for the same **+10** as before.
  - The Reserves tab shows a raider's extras next to their name (**+1**), with a column for each reserve. The second copy of a doubled item says **(twice: +10)**.
  - Raiders still on 1.8.0 or older can use an extra by whispering `!sr [item]`, or the loot master picks it for them.
- **New on the Consumables tab: the Raid check.** Everyone in your raid with their spec and how much of their spec's raid consumables they carry, the least ready first.
  - **Nobody has to set anything.** Each player's Kor'kron Loot reads their spec from their talents (the tree with the most points) and shares it with their consumables.
  - **Each spec has its own list:** flask, elixirs, potions, runes, food and drink, weapon stones or oils, Blasted Lands buffs, explosives, and ammo or poisons where the spec uses them.
  - Click a raider to see their list: what's in their bags (and how many), what's only in their bank, and what's missing. Any one item of a line counts, for example Juju Power or Elixir of Greater Strength.
  - Situational items, such as potions against Demons or Undead, Engineering-only explosives and fight-by-fight protection potions, are listed apart and never count as missing.
  - Along the top: the raid's biggest gaps, with how many raiders don't have each item in their bags.
  - Outside a group, the Raid check shows your own list.
- **Hover any item** on the Consumables tab to see what it does and what it doesn't stack with. **Stacking rules** lists how flasks, elixirs, scrolls, food, potions, runes, explosives and weapon buffs stack on Forever.
- **More of what raiders carry counts now:** Jujus, Dark and Demonic Runes, the lesser mana and wizard oils, Stratholme Holy Water and Surgical Tourniquets (the game files them as quest items or trade goods), and all ammo. Sharpening stones, oils, explosives, Blasted Lands buffs and drinks show in their own groups instead of under Other consumables.
- **Fixed:** on the **Loot** tab with nothing looted, the list's scroll bar ran through the message in the middle of the window. It's back at the window's edge; the list makes room for the Rolls list only when there's loot.
- **Fixed: Start inside Mount Hyjal picked the wrong loot table.** The game calls the raid Hyjal Summit, so the reserve picker only offered the few items the guild had seen drop there. Start now picks Mount Hyjal's full loot table.
- **Item search finds Forever's newest gear,** including Mount Hyjal's and the Barrow Deeps'. If you built the item search before, click **Rebuild item search** in Settings once.

## 1.8.0

- **New: master loot runs, without soft reserves.** For raids where nobody knows the loot yet, the loot master can turn soft reserves off in **Settings** (**Soft reserves: Off: master loot**). **Start** then opens a master loot run:
  - Nobody reserves. The raid is told it's a master loot run, no reserve picker pops up, and `!sr` whispers get an answer saying so.
  - Opening a corpse brings up the **Loot** tab as before, and each item has a **Request rolls** button. Everyone gets the roll window: **Main Spec** (`/roll`) or **Off Spec** (`/roll 99`).
  - When the roll ends, the raid hears who rolled highest, and the loot master gives the item to the player they pick.
  - Attendance and Guild Loot work the same as on soft reserve runs.
  - The switch stays as you leave it. Turn soft reserves back on, and the next run has them again.
- **New on the Loot tab: a Rolls list.** Next to the items, the loot master sees every roll on an item as it comes in: each player in their class colour, Main Spec or Off Spec and their number, highest first, with a **Give** button next to each. Click an item to see its rolls; the list switches to whichever item starts rolling. It works on soft reserve runs too, and replaces the line of rolls at the bottom of the Loot tab.

## 1.7.0

- **New: raid attendance.** While soft reserves run in a raid group, the loot master's Kor'kron Loot notes who's in the raid (everyone, with the addon or without), for how long, and which boss kills they were there for. It also notes which guild members were online but not in the raid. The guild gets a copy while the run goes on, and guildmates who log in later catch up.
  - **Does this run count?** When the loot master clicks **Start** in a raid group (or the group turns into a raid), Kor'kron Loot asks whether the run counts for raid attendance. **Doesn't count** is for extra runs, so they never count against anyone. Raiders see the answer on their window's top line.
  - **New Attendance tab:** every recorded run, with who was in the raid, for how long and for how many bosses (guests marked), and who was online in the guild but not in the raid. The run's loot master, and the Guild Master for any run, can switch a run between **Counts** and **Doesn't count** there at any time.
  - Kor'kron Roster shows each player's raids on their player card and on the new Raider Card.
- **New Consumables tab: what everyone carries for raids.** See the potions, flasks, elixirs, food, scrolls, sharpening stones and oils, bandages, explosives and class reagents your guildmates carry, so the raid can check its supplies before the pull.
  - **By player** lists everyone who shares, with what's in their bags and, separately, in their bank (as of their last bank visit), and how fresh each list is.
  - **By item** shows each consumable with how many the guild has in bags and in banks, and who has the most. Hover the names to see everyone's counts.
  - **This raid only** narrows it to your party or raid, and the search box finds a player or an item.
  - **Refresh** asks guildmates who are online for their latest list (once every 2 minutes).
- **Your own consumables are shared with the guild automatically:** your bags, and your bank as of your last visit (open your bank once so it's included). Only consumables and class reagents are shared, never gear or materials. To stop, untick **Share my consumables with the guild** in Settings, and guildmates forget yours.
- Lists update when they change (at most every 2 minutes) and when someone logs in or opens the tab. Guildmates who are offline still show their last list, with how old it is.
- **Removed the Layers tab**, `/kl layers` and the **Move with my group automatically** setting. The addon no longer reads or shares which layer you're on.
- The window is a little wider to fit the new tabs.
- **Fixed: whispered Need/Greed was ignored** when nobody had clicked Start, or when someone other than the master looter had. Raiders without the addon can now whisper "need 1" / "greed 1" as the roll announcement says.
- **Fixed: Free roll could wipe an item's result.** Choosing **...** > **Free roll** while another item was rolling cleared this item's winner (a reserved item turned into a free roll) even though no roll started. Now it tells you to finish the running roll first and changes nothing. It also no longer starts a second roll on a green that is still rolling Need/Greed.
- **Fixed: roll windows stayed open after you left the group.** They now close when you leave.
- **Fixed:** items left on a closed corpse now say "(corpse closed)" on the Loot tab, and green roll countdowns there tick down instead of standing still.

## 1.6.2

- **Fixed: an item could go to the winner from an earlier run.** If a run ended with an item still on a closed corpse, the next run (without a `/reload`) could hand that item to the old winner when it dropped again, whatever the new reserves said. Each run now starts fresh: Start and End clear whatever was left on closed corpses.
- **Fixed: Enter a roll, Add 10 seconds and Cancel roll could change the wrong item.** If the roll you opened the **...** menu on had ended in the meantime (say, while you typed someone's roll in), they went to the next item's roll instead. Now they tell you that roll has ended and change nothing.
- **Fixed: Guild Loot didn't reach guildmates who were behind.** Someone new to the addon, or who had missed whole months of runs, got nothing at login or from **Sync** until another guildmate happened to log in. Now guildmates online who have those months send them. The same goes for the shared notes of what bosses drop.
- **Fixed: a green that couldn't be handed out wasn't tried again.** If its winner or the disenchanter was out of range while the corpse was open, reopening the corpse now hands it out.
- **Fixed: the loot master couldn't change their own reserves once reserves were locked.** Now they can, just as they can change everyone else's.
- **Two copies of one item: a reserve counts once.** If two drop and only one person reserved it, they get one and the other is a free roll. If two people reserved it, each gets one: whoever wins the first roll sits out the second.
- **Big reserve rolls reach everyone.** When about 14 or more people reserved the same item, nobody got a roll window. Now everyone who reserved it does. Raiders still on an older version may miss the window then, but they can `/roll`.
- **Award times stay right.** This Run and Guild Loot now show when each item was really handed out, also after a loading screen or if you joined the raid late.
- **Roll windows without Start.** When nobody has clicked Start, the master looter's rolls now pop up for everyone with the addon, your roll counts, and the master looter's own roll buttons work too. If someone other than the master looter started soft reserves, your Loot tab now says the master looter's rolls won't pop up.
- **A tie-break keeps your choice.** If you tie on Off Spec, the re-roll is Off Spec too: the roll window only offers that button, and a Main Spec roll doesn't count.

## 1.6.1

- **The guild's crest**, the Kor'kron Guard's tabard emblem on crimson, now sits in the title band of every window, the same in all the Kor'kron mods. After updating, restart the game once (not just `/reload`) so the new art loads.

## 1.6.0

- **Layers tab (`/kl layers`).** Forever splits each zone into layers, and you only see people on your own. The new tab shows who in your party or raid looks to be with you, who is on another layer, who the game is about to move, and who is in another zone or an instance.
  - Your addon works out your layer from the NPCs around you. If you show as Unknown, hover over or target any NPC.
  - The group leader gets a chat line naming anyone on another layer, and if it's you, you get one too.
- **Move with my group automatically** (Settings, off by default while we test it). When the game has a layer move waiting for you and you're in a group, it takes the move right away instead of waiting out the countdown. Never in combat or inside an instance. If the game blocks it, the setting turns itself off.
- The tab buttons are a little narrower to make room.
- **A new look, shared by all the Kor'kron mods:** iron frames with a blood-red title band, new lettering, darker buttons with the open tab and the main action in red, slim scroll bars and check boxes, and a round minimap button. Everything works as before. After updating, restart the game once (not just `/reload`) so the new art and lettering load.

## 1.5.3

- **Officer tools follow the guild's new ranks.** `/kl debug` and `/kl errors` now work for High Overlord, Warmaster, Blood Guard, Quartermaster and Hearth-Caller. For everyone else these commands still don't exist.

## 1.5.2

- **Fixed: long chat posts in big raids.** WoW cuts off chat messages over 255 characters, so "Still need soft reserves from: ..." and "Soft reserves:" lists in a full raid could lose names. Long posts and whispers are now split over several lines, never in the middle of an item link.
- **Fixed: the Guild Loot ledger could keep re-syncing.** A run that started late on the last evening of a month could be filed under different months by guildmates in different time zones, so their ledgers never agreed and kept asking each other for it. Runs are now filed by UTC month, the same for everyone.
- **Smoother in big raids:** less work behind the scenes when a lot happens at once.
  - Windows redraw a few times a second at most while reserves, rolls and item names pour in, instead of once for every message.
  - The Reserves, Loot and Trades tabs read the raid roster once per redraw instead of once per row.
  - The trade-timer check after looting skips items that can't have a trade timer (cloth, potions, BoE gear).
  - The Guild Loot search waits for a pause in your typing, and the ledger is only recounted for guildmates when it has changed.
- **Sturdier:** if one part of the addon runs into an error, the rest keeps working. The "something went wrong" notice now shows once instead of after every error (again after a `/reload` or `/kl errors clear`).

## 1.5.1

- **Officer tools:** `/kl debug` and `/kl errors` only work for the guild's in-game **Officer** rank and up (Guild Master included). Kor'kron titles don't count.
  - For everyone else these commands don't exist: they're left out of `/kl help` and answer as unknown.
  - Their "something went wrong" notice says to let an officer know.

## 1.5.0

- **Greens roll in the background.** Open a corpse, close it and keep killing:
  - BoP greens go to the disenchanter right away.
  - BoE greens start a Need/Greed roll by themselves (1 minute by default).
  - Several green rolls run at the same time, each with its own roll window.
  - Reopen the corpse later and every finished green is handed out automatically.
- **Telling green rolls apart:** each green gets a number (#1, #2, ...) and its own roll ranges, all 100 wide so they're equally fair. #1 is Need `/roll 101 200`, Greed `/roll 201 300`; #2 is Need `/roll 301 400`, Greed `/roll 401 500`. Raiders with the addon just click Need or Greed. Raiders without it can type the ranged `/roll` or whisper the loot master "need 1" / "greed 1".
- Blues still roll one at a time with plain `/roll`.
- **Roll timers in Settings:** type a number or use − / + for soft reserve/MS-OS rolls and for green Need/Greed rolls. Changes apply to the next roll. The double reserve bonus is typed in the same way. Settings now use two columns.
- Enter a roll works per item (type "57 greed" for a Greed roll).

## 1.4.0

- **Greens:** blue and better still use soft reserves. Greens below that now go through the master looter too:
  - **BoE greens:** a short Need/Greed roll (Need = /roll, Greed = /roll 99) with Need and Greed buttons in the roll window.
  - **BoP greens:** straight to the disenchanter.
  - Both are handed out automatically while the corpse is open (can be turned off in Settings).
- At Start, if you lead the group, the game's loot threshold is set to Uncommon so greens reach the master looter. The Loot tab warns, with a fix button, if it isn't.
- **Roll all:** rolls for everything left on a corpse, one item after another.
- **Trades tab:** every item that can still be traded, who has it and how long is left, read by each raider's addon from their own bags and shared with the group. BoE items handed out this run are listed too.
- Settings: "Soft reserve rules for", "Greens below that", "Need/Greed roll time" and "Hand out greens automatically". The window is a little bigger.

## 1.3.1

Fixes for the first raid test, where blue drops didn't show up in the Loot tab and rolls never finished.

- **Cause:** Forever's client hides some information from addons inside instances, such as `/roll` results in chat and the name of the corpse you're looting. Reading a hidden value stopped the addon's code without any visible error.
- The loot list no longer reads anything that can be hidden before it's built. A hidden boss name is filed under "Other".
- **Rolls when the game hides them:** the loot master's addon notices, and from then on the roll window's buttons roll through the loot master's addon. The numbers are posted in group chat.
- **Enter a roll:** the ... button during a roll lets the loot master type in a roll they read in chat, e.g. from someone without the addon. Type `57`, or `57 os` for Off Spec.
- **Problems are shown now.** If something goes wrong, chat says so once, and `/kl errors` lists the details to send to the author. `/kl debug` prints what the addon sees when a corpse opens.

## 1.3.0

- **Forever's new dungeons and raids** (Hall of Thanes, Ruins of Lordaeron, Mount Hyjal, ...) now show in the loot table list, and are recognised at Start by name.
  - Whatever AtlasLoot already knows about them is used.
  - Bosses whose loot nobody knows yet still appear, marked "loot not known yet".
- **The guild fills in loot tables by playing.** When anyone running the addon loots a boss in a dungeon or raid, the addon records what dropped (uncommon and better) under that boss. These notes are shared with the guild along with the loot ledger, and merged into every loot table. Unknown Forever loot fills in after one kill by any guildmate.
- Item search also covers the item numbers Forever uses for its new items.

## 1.2.0

- **Guild loot ledger.** Every item handed out is kept permanently and synced with guildmates over guild chat, so everyone ends up with every run, even ones they missed. Only the loot master who recorded an award can change it later. Runs from before the ledger are imported automatically.
- **Guild Loot tab:** a loot tracker.
  - Each player's item count, broken down into soft reserve, main spec, off spec and disenchant.
  - Click a player to see their items, with dates and where they dropped.
  - Filter by the last 30 days, the last 90 days or all time, and search by player or item.
  - Optionally count alts as their main, using Kor'kron Roster.
- **Loot tables per run.** At Start, the loot master's addon detects the instance and reads its loot table from AtlasLoot (if the loot master has it installed). The table is sent to the group, so the reserve picker lists that dungeon's or raid's loot boss by boss, for everyone, AtlasLoot or not.
  - The **Loot table** button lets the loot master pick a different instance.
  - Without AtlasLoot, it falls back to items seen dropping there before.
- The History tab is now called **This Run**. The window is a little wider to fit the new tab.

## 1.1.0

- Works in 5-man dungeons as well as raids. Party chat is used when you're not in a raid.
- Buttons and messages say Start/End and "run" instead of raid.
- If the game doesn't report which party member is master looter, the loot master who clicked Start gets the loot controls.
- The reserve picker no longer pops up for people joining after reserves are locked.

## 1.0.0

First version.

- Soft reserves: each raider gets 2. Reserving the same item twice gives +10 on its roll.
- Raiders pick reserves in-game (search, past drops in the zone, shift-click or drag), or by whispering `!sr [item]` to the loot master.
- The loot master can start, lock, unlock and end a raid, edit anyone's reserves, and post the list or who's missing to raid chat.
- Loot tab for the master looter. Each drop is sorted into one of three cases:
  - one reserver: theirs;
  - several reservers: a reserve roll;
  - nobody: Main Spec over Off Spec roll.
- Items nobody rolls on go to the disenchanter.
- Rolls are read from the game's /roll messages. Ties re-roll, and wrong ranges and second rolls are ignored.
- A roll window pops up for raiders who can roll.
- Items are handed out with master loot. Awards are recorded, announced and shared with raiders.
- Item tooltips show who soft reserved an item.
- Optional item-name search built from classic item IDs.

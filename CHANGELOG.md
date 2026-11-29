# Changelog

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

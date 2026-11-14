# Kor'kron Loot

Soft reserve loot for the Kor'kron guild on WoW: Forever, for raids and 5-man dungeons. Type `/kl` to open it.

## How our loot works

1. At the start of a run the loot master clicks **Start**. Every raider picks **2 soft reserves**.
2. When an item drops:
   - **One person reserved it:** it's theirs, no roll.
   - **Several people reserved it:** only they roll. Putting both of your reserves on the same item gives **+10** on that roll.
   - **Nobody reserved it:** free roll. **Main Spec** (`/roll`) beats **Off Spec** (`/roll 99`).
   - **Nobody rolls:** it goes to the disenchanter.
3. Ties re-roll between the tied players. Once you win a reserved item, that reserve is used up.

## For raiders

- When soft reserves open, a picker pops up. You can also use `/kl sr` or right-click the minimap button.
- The picker lists this run's loot boss by boss (when the loot master has a loot table set), so you can just click what you want. You can also search by name, or **shift-click** an item into the search box from your bags, chat or AtlasLoot. Dragging an item onto a slot works too.
- When you can roll on something, a roll window appears with the right buttons. Typing `/roll` works just as well.
- Item tooltips show who reserved what.
- **No addon?** Whisper the loot master `!sr [item link]`. Whisper `!sr` to see your reserves, or `!sr clear` to start over.

## For the loot master

- Set the loot method to **Master Looter** (party or raid), open Kor'kron Loot and click **Start**. Everyone in the group running the addon gets the reserve picker; people without it are told in chat to whisper you `!sr [item]`.
- In dungeons most drops are blue or green: under Settings, set **Items handled** to Uncommon to include greens.
- **Lock** reserves once everyone has picked. **Post list** and **Who's missing** post to raid chat.
- Opening a corpse shows the **Loot** tab. Each drop already knows its rule, so you can:
  - click **Give** for single reserves;
  - click **SR roll** or **Start roll**, then **Give** to the winner;
  - use the **...** button to hand an item to anyone, disenchant it, or start a free roll instead. During a roll it also has **Enter a roll**, for rolls you read in chat that the addon couldn't (e.g. from someone without the addon).
- Choose the **disenchanter** at the bottom of the Loot tab.
- **Greens:** blue and better use soft reserves; greens go to the master looter too.
  - When you open a corpse, BoP greens go to the disenchanter and BoE greens start a Need/Greed roll on their own. You can close the corpse and keep killing.
  - Green rolls run side by side, each numbered (#1, #2, ...).
  - Raiders with the addon click Need or Greed. Without it, they type the ranged roll from the announcement (#1: Need `/roll 101 200`, Greed `/roll 201 300`) or whisper you "need 1".
  - Reopen corpses later and every finished green is handed out automatically.
  - At Start the addon sets the game's loot threshold to Uncommon if you lead the group, so greens come to you.
- **Roll all** at the bottom of the Loot tab rolls for everything left on the corpse, one item after another.
- The **Trades** tab lists every item that can still be traded, who holds it and how long is left. This works for raiders running the addon, and only if the game gives a trade window.
- When you click Start inside a dungeon or raid, its **loot table** is picked for you, if you have AtlasLoot installed. Raiders don't need AtlasLoot themselves. Use **Loot table** to choose another instance, for example when you start outside the entrance.
- **This Run** lists everything handed out. **End** closes the session.
- **Settings:** roll timers (type a number or use − / +, any time), double-reserve bonus, which quality uses soft reserves, what happens to greens, chat announcements, and **Build item search**. That button teaches the addon every classic item name; it takes a couple of minutes and only needs doing once.

## New Forever dungeons

AtlasLoot only partly knows the loot of Forever's new dungeons and raids. Kor'kron Loot fills the gaps itself: whenever someone running the addon loots a boss, it notes what dropped and shares that with the guild. After one kill by anyone in the guild, that boss's loot shows in everyone's reserve picker. Until then, raiders can shift-click an item into the picker once they've seen it (from chat or a guildmate's link).

## Guild Loot

Every item handed out goes into the guild loot ledger, which is kept permanently and shared with guildmates who run the addon. The **Guild Loot** tab shows who got what:
- items per player, split into soft reserve, main spec, off spec and disenchant;
- click a player to list their items;
- filter by the last 30 days, the last 90 days or all time, and search by player or item.

The ledger syncs at login and when a run ends; **Sync** does it on demand.

## Layers

Forever splits each zone into layers, and you only see people on your own. The **Layers** tab (`/kl layers`) helps your party or raid end up together. It lists everyone in the group:

- **Looks together:** on the same layer as far as the addon can tell.
- **Other layer:** split off from the group.
- **Moving soon:** the game is about to move them.
- **Other zone** and **In an instance:** layers are per zone and don't apply inside dungeons and raids, so they aren't compared.
- **Unknown:** they don't have this version of the addon, or haven't seen an NPC yet. Your addon works out your layer from nearby NPCs, so hover over or target any NPC.

Everyone in your zone is compared with the group leader, or with you if the leader is somewhere else. The leader gets a chat line naming anyone on another layer, and if it's you, you get one too.

No addon can choose a layer: only the game can move you. If you've split off, accept the game's refresh prompt when it offers one. If it doesn't, leaving and rejoining the group may help.

**Move with my group automatically** (Settings, off by default while we test it) takes a move the game has waiting right away, instead of waiting out the countdown. It only does this while you're in a group, and never in combat or inside an instance. If the game blocks it, the setting turns itself off.

## If something doesn't work

Raiders: let an officer know. Officers and the Guild Master: type `/kl errors` and send a screenshot of what it shows. `/kl debug` turns on extra chat lines about what the addon sees when a corpse is opened and rolls happen. These two commands only work for Hearth-Caller and higher ranks.

Inside instances, Forever's client can hide `/roll` results from addons. When that happens, the loot master's addon rolls for anyone who clicks the roll window's buttons and posts the numbers in chat. For raiders without the addon, the loot master types their roll in with **... > Enter a roll**.

## Commands

`/kl` `/kl sr` `/kl start` `/kl lock` `/kl unlock` `/kl post` `/kl missing` `/kl end` `/kl de <name>` `/kl layers` `/kl items` `/kl minimap` `/kl help`

Hearth-Caller and higher only: `/kl errors` `/kl errors clear` `/kl debug`

## Installing

Extract the zip into `World of Warcraft\_classic_beta_\Interface\AddOns`, so you end up with an `AddOns\KorkronLoot` folder. Delete any old `KorkronLoot` folder first.

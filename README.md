# Forever BiS Wishlist

A best-in-slot wishlist addon for **World of Warcraft: Forever**.

Plan the gear you want for every slot, see at a glance where each piece comes from, and get an alert the moment one of your BiS items drops. It covers dungeons, raids, quests, vendors, crafting and the Auction House.

- **Interface:** 16001 (WoW Forever)
- **Language:** the interface is in English. Everything that comes from the game (items, slots, dungeons, bosses, quests, zones) shows in your client's language.

---

## Features

- **Character paperdoll.** Your 3D character with every equipment slot around it, laid out like the game's character window. Click a slot to see what you want there, and use "View my BiS" to try the whole set on.
- **Sets per character.** Create, rename, duplicate and delete as many sets as you like. In every slot the first item is your BiS and the rest are alternatives.
- **Journal.** Pick a dungeon or raid and see everything that drops there in one list, with the boss next to each item. Filter by the selected slot and add an item with one click.
- **Search the whole game.** Search any equippable item by name: dungeon loot, world drops, vendor items, quest rewards and crafted gear. The list comes from the game client's own item database.
- **Where it comes from.** Every item shows its source: dungeon or raid and boss, quest, vendor and zone, profession, or Auction House. Crafted items say whether they bind when picked up (you must craft it yourself) or when equipped (you can also buy it).
- **Enchants per slot.** Pick the best enchant for each slot and up to two alternatives, with the reagents each one needs, and mark it as applied once it is on your gear.
- **Consumables.** Build your list of flasks, elixirs, potions, food, drinks, weapon oils and stones for a raid or dungeon, set how many you want to bring, and see how many you already have in your bags and bank.
- **Progress.** How many BiS pieces you have and which are missing, grouped by where to get them: which dungeons to run and which bosses to kill.
- **Tooltips.** Items from your sets are marked in every tooltip, with the slot, the set, and whether you already have the item or where to get it.
- **Drop alert.** A popup and a sound when one of your BiS items shows up in a loot window or a roll.
- **Share sets.** Export a set as a single line of text and send it to a friend. They import it as a new set.
- **Owned items.** Your bags, equipped gear and bank (as of your last visit) are checked automatically.
- **Light on performance.** No per-frame work. Search runs on a pre-built index, and item data is only requested while the window is open.

## Installation

1. Download the latest release, or download this repository (*Code > Download ZIP*).
2. Copy the inner `ForeverBisWishlist` folder (the one with `ForeverBisWishlist.toc` inside) to `World of Warcraft\_forever_\Interface\AddOns\`.
3. Restart the game or type `/reload`.

The folder must be named exactly `ForeverBisWishlist`, and the `.toc` file must sit directly inside it.

## Usage

1. Open the window with the minimap button, from the minimap addon compartment, or with `/bis`.
2. Click a slot on the character.
3. Press **Find items** and pick what you want. You can also drag an item from your bags, Shift-click an item link, or type an item ID.
4. Track what you're missing in the **Progress** tab.

### Commands

| Command | What it does |
| --- | --- |
| `/bis` | Open or close the window (you can also bind a key in *Options > Keybindings > AddOns*) |
| `/bis test` | Show a test drop alert |
| `/bis scan` | Rescan bags and equipment |
| `/bis probe` | Report which data sources are available in your client |
| `/bis minimap` | Show or hide the minimap button |

Everything is also available as buttons in the **Options** tab.

### Sharing a set

- **More > Share this set...** shows one line of text. Copy it with Ctrl+C.
- **More > Import a shared set...** pastes it back and adds it as a new set. Your existing sets are not changed.

Item sources are shared by ID, so a friend playing in another language sees them in their own.

## Where the data comes from

**It works on its own, out of the box.** Every dungeon and raid comes with its bosses and their loot, including WoW Forever's own dungeons. Item sources are filled in from several places:

| Source | What it provides |
| --- | --- |
| **Bundled enchant data** | Every Enchanting recipe, sorted by slot, with its reagents. Also generated from NorgannonDB. |
| **Bundled dungeon data** | 41 dungeons and raids: their bosses, boss loot, trash drops and dungeon quest rewards, including all of WoW Forever's new dungeons. Generated from [NorgannonDB](https://github.com/zmarotrix/NorgannonDB) (GPL-3.0). See [NOTICE.md](NOTICE.md) for credits. |
| The game client | Every equippable item, with its slot, quality and binding. Recipe items tell which profession crafts what. |
| What you play | Boss loot you open, quest rewards you see, vendors you visit, your professions' recipes, and items from your sets that you see on the Auction House. All of it is stored by ID. |

### Works even better with

These are optional. If they are installed, the addon reads them live while they are loaded; nothing is copied from them.

| Addon | What it adds |
| --- | --- |
| **QuestieDB**, from [Questie](https://github.com/Questie/Questie) | Where *any* item comes from: which mob drops it and where, which vendor sells it, which quest rewards it. It also adds boss and NPC names in your language. |
| **ForeverDungeonJournal** | Extra loot and dungeon quests for WoW Forever's own dungeons. |

Some recent raids (such as Barrow Deeps and Hyjal Summit) have no published loot data yet. They fill in as you play: the first time you loot a boss there, the addon learns it.

Learned data can be exported and imported from the **Options** tab. To bundle a learned journal with the addon, paste the exported text into `Data/Preload.lua`. It is merged automatically on login.

## FAQ

**Why do some items show "Unknown source"?**
Nothing available on your client knows where that item comes from yet. Once you see it drop, buy it or get it from a quest, the addon learns its source.

**The first search takes a moment to show translated names.**
The game sends item names on demand. The first time, the addon requests them in the background while the window is open. After that the game caches them.

**I changed my game language. Do I lose anything?**
No. Sets and learned data are stored by ID, and names are looked up in your current language.

**Coming from the old version (folder `BisTome`)?**
Close the game. In `WTF\Account\<account>\SavedVariables`, copy `BisTome.lua` to `ForeverBisWishlist.lua`. Then delete the old `Interface\AddOns\BisTome` folder.

## Contributing

Issues and pull requests are welcome. When reporting a bug, please include the Lua error text (for example from BugSack) and your game language.

## License

Released under the [GNU General Public License v3.0](LICENSE). Bundled data and third-party credits are listed in [NOTICE.md](NOTICE.md).

World of Warcraft is a trademark of Blizzard Entertainment. This project is not affiliated with or endorsed by Blizzard Entertainment.

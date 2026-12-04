# Notice

Forever BiS Wishlist is free software under the **GNU General Public License v3.0** (see `LICENSE`).

## Bundled data

`ForeverBisWishlist/Data/Instances.lua` (dungeons and raids, their bosses, boss loot and dungeon quest rewards) and
`ForeverBisWishlist/Data/Enchants.lua` (Enchanting recipes per equipment slot and their reagents) are generated from
**[NorgannonDB](https://github.com/zmarotrix/NorgannonDB)** 1.9 (GPL-3.0), compiled by Maro.

`ForeverBisWishlist/Data/ItemEnchants.lua` (items that enchant a slot: arcanums, shoulder signets, armor kits, scopes...) takes
its item IDs and names from **[QuestieDB / Questie](https://github.com/Questie/Questie)** (GPL-3.0); the slot of each item is
derived from its name.

`ForeverBisWishlist/Data/VendorCosts.lua` holds the prices of the Pix Xizzix vendor, read in game with the vendor window open.

NorgannonDB credits the following sources, and those credits are reproduced here:

| Source | What | License |
| --- | --- | --- |
| [QuestieDB / Questie](https://github.com/Questie/Questie) | quests, NPCs, objects, items and their corrections | GPL-3.0 |
| [pfQuest](https://github.com/shagu/pfQuest) by Shagu | data that fills QuestieDB's gaps (drop chances, extra objectives, locales) | MIT, Copyright (c) 2017-2021 Eric Mauser (Shagu) |
| DungeonJournal by Exehn (ForeverDungeonJournal 1.7.4) | WoW Forever's own instances (bosses, loot, quests, level ranges) and the loot of the classic dungeons | used with the author's permission, on condition of this credit |
| [cmangos classic-db](https://github.com/cmangos/classic-db) | recipe data | GPL-3.0 |
| NorgannonDB Collector contributors | sightings and corrections recorded in game | contributed under the Collector's terms |

### pfQuest (MIT License)

Copyright (c) 2017-2021 Eric Mauser (Shagu)

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files
(the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify,
merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE
FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Optional integrations (read at runtime, nothing copied)

If they are installed, the addon reads them live while they are loaded. Apart from the item list above, no data from them is copied into this project.

- **QuestieDB** (part of [Questie](https://github.com/Questie/Questie), GPL-3.0): item sources (which NPC drops an item, which vendor
  sells it, which quest rewards it) and NPC/quest names in the player's language, through its public `LibQuestieDB` API.
- **ForeverDungeonJournal** by Exehn: its dungeons, bosses, loot and dungeon quests are shown in the Journal when it is installed.

World of Warcraft is a trademark of Blizzard Entertainment. This project is not affiliated with or endorsed by Blizzard Entertainment.

# Gen1Recomp mods

Three small mods for [Gen1Recomp](https://github.com/bryanthaboi/gen1recomp) that close gaps in the Thor's mod set. Gen1WildQOL already does these jobs in the other generations.

| Mod | Games | What it does |
|---|---|---|
| `gen2_reusable_tms` | Gold, Silver, Crystal | a TM is kept when it is used, the way an HM is |
| `gen3_auto_continue` | Ruby, Sapphire, Emerald | starts at the title; A or START loads the save, SELECT opens the full menu |
| `gen3_all_catchable` | Ruby, Sapphire, Emerald | all 386 Pokémon can be got in one save, without trading |

With no save, a damaged save or a dead game clock, `gen3_auto_continue` opens the normal menu, so the game can show its own message.

How `gen3_all_catchable` works:

- **Wild Pokémon:** 81 to 98 missing Pokémon per game take over spare slots in the wild tables, where the same Pokémon was listed twice. Nothing that was there before disappears. The full list with map and chance is in [placements.lua](gen3_all_catchable/placements.lua).
- **Legendaries:** 21 of them appear in the wild (1 % each) after the Hall of Fame, until they are caught. A legendary that was knocked out can be found again this way.
- **Trade evolutions** happen at the next level-up. The ones that need an item still need it held; an Everstone stops them. Porygon2, Huntail and Gorebyss are also in the wild, because their items can't all be got in one save.
- **National Pokédex:** Ruby and Sapphire open it with the first caught Pokémon from outside Hoenn. Emerald opens it after the Hall of Fame, as always.

Install: copy a folder into the app's `mods/` folder and switch it on in the app's Mods page. Both patch the app's own code; they were written for 0.4.20.

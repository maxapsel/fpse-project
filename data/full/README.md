# Full Pokélab catalog

The web app loads these CSVs offline. They use the same format as the [starter catalog](../starter/README.md) and retain its species, movesets, and item definitions. The 14 trainer presets include Red and Blue from the starter plus custom teams for the eight Gym Leaders and the Elite Four. Edit `EXTRA_TRAINERS` in the generator to change those teams and item bags.

The remaining species use English names, default-form split base stats with the starter's level-50 adjustments, and Gen I typings. Their movesets draw from Red/Blue learnsets and use the effects supported by Pokélab. The generator favors damaging moves, type variety, and moves that match the user's types. Some moves use simplified effects. Six species with fewer than four supported learnset moves get original Practice moves to fill the empty slots. [PokéAPI source tables](https://github.com/PokeAPI/pokeapi/tree/master/data/v2/csv)

The four added items use existing mechanics: more HP recovery, full HP recovery, full PP recovery for one move, and revival at full HP.

To regenerate the CSVs, run the following from the project root with a local copy of PokéAPI's CSV directory.

```sh
python3 data/build_full_catalog.py /path/to/pokeapi/data/v2/csv
```

# Starter catalog

Go through each header for the column order; the numeric species IDs are national Pokédex numbers and the other IDs are lowercase strings. There are empty fields which mean absent. Trainer parties and bags are Pokélab presets.

Species use original typings and split physical/special stats. The starter uses level 50, zero IVs and EVs, and neutral nature. At that level HP is base HP + 60 and the other battle stats are base stat + 5. 

Reference tables: [PokéAPI stats](https://github.com/PokeAPI/pokeapi/blob/master/data/v2/csv/pokemon_stats.csv) and [moves](https://github.com/PokeAPI/pokeapi/blob/master/data/v2/csv/moves.csv). Movesets and effects are curated for Pokélab.

Move accuracy and effect chance are probabilities from zero to one. Accuracy is checked before an effect's chance. Status moves have no power. Each starter move has zero or one secondary effect. For items, amount is used for HP/PP recovery, ailment for cures, and numerator/denominator for revival. The CSV token poison corresponds to Types.Poisoned.

Each species must have four distinct move IDs in slots 1–4. Each trainer has six distinct species and six items, with repeated items allowed.

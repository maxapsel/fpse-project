"""Build the full catalog from a local copy of PokéAPI's data/v2/csv files."""

import argparse
import csv
import shutil
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent
STARTER = ROOT / "starter"
FULL = ROOT / "full"
ENGLISH = "9"
RED_BLUE = "1"
SPECIES_IDS = range(1, 152)
UNSUPPORTED_TYPES = {"dark", "steel", "fairy"}

# Simple single-target moves suitable for the current battle engine.
DAMAGE_MOVES = set("""
    pound scratch cut vine-whip wing-attack gust bite peck drill-peck
    horn-attack tackle body-slam take-down double-edge slam strength
    razor-leaf ember flamethrower fire-blast water-gun bubble bubble-beam
    surf hydro-pump ice-beam blizzard thunder-shock thunderbolt thunder
    quick-attack acid poison-sting sludge confusion psybeam psychic
    rock-throw rock-slide earthquake dig mega-punch mega-kick low-kick
    karate-chop submission leech-life lick dragon-rage swift headbutt
    egg-bomb stomp tri-attack aurora-beam comet-punch pin-missile fury-attack
    fury-swipes double-kick crabhammer solar-beam sky-attack fly
""".split())
# Omit moves whose fixed damage, variable power, or multi-turn behavior is
# central to their purpose.
DAMAGE_MOVES -= {"dragon-rage", "low-kick", "dig", "solar-beam", "sky-attack", "fly"}
DAMAGE_MOVES -= {"comet-punch", "pin-missile", "fury-attack", "fury-swipes", "double-kick"}
STATUS_MOVES = {
    "sleep-powder": "sleep", "hypnosis": "sleep", "sing": "sleep",
    "spore": "sleep", "poison-powder": "poison", "stun-spore": "paralysis",
    "thunder-wave": "paralysis",
}
FALLBACK_MOVES = (
    ("practice-jab", "Practice Jab", "35", "1", "35", "0"),
    ("practice-swipe", "Practice Swipe", "50", "1", "25", "0"),
    ("practice-charge", "Practice Charge", "75", "0.85", "15", "0"),
    ("practice-dash", "Practice Dash", "30", "1", "25", "1"),
)
EXTRA_ITEMS = (
    ("hyper-potion", "Hyper Potion", "restore_hp", "120", "", "", ""),
    ("max-potion", "Max Potion", "restore_hp", "999", "", "", ""),
    ("max-ether", "Max Ether", "restore_pp", "999", "", "", ""),
    ("max-revive", "Max Revive", "revive", "", "", "1", "1"),
)


def read(directory, name):
    with (directory / f"{name}.csv").open(encoding="utf-8", newline="") as file:
        reader = csv.DictReader(file)
        return reader.fieldnames, list(reader)


def write(name, fields, rows):
    with (FULL / f"{name}.csv").open("w", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def build(source):
    species_fields, starter_species = read(STARTER, "species")
    move_fields, starter_moves = read(STARTER, "moves")
    slot_fields, starter_slots = read(STARTER, "species_moves")
    item_fields, starter_items = read(STARTER, "items")
    species = {int(row["species_id"]): row for row in starter_species}
    moves = {row["move_id"]: row for row in starter_moves}
    slots = defaultdict(list)
    for row in starter_slots:
        slots[int(row["species_id"])].append(row)

    pokemon_ids = {
        row["species_id"]: row["id"] for row in read(source, "pokemon")[1]
        if row["is_default"] == "1"
    }
    species_names = {
        row["pokemon_species_id"]: row["name"]
        for row in read(source, "pokemon_species_names")[1]
        if row["local_language_id"] == ENGLISH
    }
    stats = defaultdict(dict)
    for row in read(source, "pokemon_stats")[1]:
        stats[row["pokemon_id"]][row["stat_id"]] = int(row["base_stat"])
    types = {row["id"]: row["identifier"] for row in read(source, "types")[1]}
    typings = defaultdict(list)
    for row in read(source, "pokemon_types")[1]:
        typings[row["pokemon_id"]].append((int(row["slot"]), types[row["type_id"]]))
    move_names = {
        row["move_id"]: row["name"] for row in read(source, "move_names")[1]
        if row["local_language_id"] == ENGLISH
    }
    move_ids = {}
    for row in read(source, "moves")[1]:
        move_id = row["identifier"]
        if move_id not in moves:
            ailment = STATUS_MOVES.get(move_id, "")
            if move_id not in DAMAGE_MOVES and not ailment:
                continue
            if not ailment and not row["power"]:
                continue
            kind = "status" if ailment else {"2": "physical", "3": "special"}[row["damage_class_id"]]
            moves[move_id] = dict(
                move_id=move_id, name=move_names[row["id"]],
                element="normal" if move_id in {"bite", "gust"} else types[row["type_id"]],
                kind=kind, power=row["power"],
                accuracy=str(int(row["accuracy"]) / 100) if row["accuracy"] else "",
                max_pp=row["pp"], priority=row["priority"],
                effect="inflict" if ailment else "", target="foe" if ailment else "",
                ailment=ailment, chance="1" if ailment else "",
            )
        move_ids[row["id"]] = move_id
    for move_id, name, power, accuracy, pp, priority in FALLBACK_MOVES:
        moves[move_id] = dict(move_id=move_id, name=name, element="normal",
                              kind="physical", power=power, accuracy=accuracy,
                              max_pp=pp, priority=priority)

    learnsets = defaultdict(set)
    for row in read(source, "pokemon_moves")[1]:
        if row["version_group_id"] == RED_BLUE and row["move_id"] in move_ids:
            learnsets[row["pokemon_id"]].add(move_ids[row["move_id"]])

    for number in SPECIES_IDS:
        if number in species:
            continue
        species_id = str(number)
        pokemon_id = pokemon_ids[species_id]
        elements = [name for _, name in sorted(typings[pokemon_id])
                    if name not in UNSUPPORTED_TYPES] or ["normal"]
        pokemon = dict(species_id=species_id, name=species_names[species_id],
                       type1=elements[0], type2=elements[1] if len(elements) > 1 else "")
        for field, stat_id in zip(species_fields[4:], ("1", "2", "3", "4", "5", "6"), strict=True):
            pokemon[field] = stats[pokemon_id][stat_id] + (60 if field == "hp" else 5)
        species[number] = pokemon

        choices = sorted(learnsets[pokemon_id])
        selected = []
        used_elements = set()
        while choices and len(selected) < 4:
            def rank(move_id):
                move = moves[move_id]
                element = move["element"]
                return (move["kind"] != "status",
                        element not in used_elements,
                        element in elements,
                        int(move["power"] or 0) * float(move["accuracy"] or 1))

            chosen = max(choices, key=rank)
            selected.append(chosen)
            used_elements.add(moves[chosen]["element"])
            choices.remove(chosen)
        selected.extend(move[0] for move in FALLBACK_MOVES[:4 - len(selected)])
        slots[number] = [dict(species_id=species_id, slot=slot, move_id=move)
                         for slot, move in enumerate(selected, 1)]

    FULL.mkdir(exist_ok=True)
    used = {row["move_id"] for group in slots.values() for row in group}
    write("species", species_fields, (species[number] for number in SPECIES_IDS))
    write("moves", move_fields, (row for key, row in moves.items() if key in used))
    write("species_moves", slot_fields,
          (row for number in SPECIES_IDS for row in slots[number]))
    write("items", item_fields,
          starter_items + [dict(zip(item_fields, row, strict=True)) for row in EXTRA_ITEMS])
    shutil.copyfile(STARTER / "trainers.csv", FULL / "trainers.csv")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="PokéAPI data/v2/csv directory")
    build(parser.parse_args().source)

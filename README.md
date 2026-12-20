# Pokélab

**Max Apsel and Kadin Khalloufi** 

Pokélab is a six-on-six Pokémon battle simulator written in OCaml. Pick a trainer
and let the optimizer build a team to face them, or bring your own six and ask
it to build your opponent. The same battle engine resolves the turns you play
and the turns the AI considers.

[Install](#install) · [Run](#run) · [Replay the demo](#replay-the-blue-battle) · [Architecture](#architecture) · [Functional programming](#functional-programming) · [Algorithms](#algorithms) · [Tests](#tests) · [Checkpoint changes](#changes-since-the-code-checkpoint)

![The opening turn on Hard. Omastar faces Blue's Arcanine with Surf available.](docs/battle.png)

## Features

- **Team building.** Search 151 species by name, number, type or move. Give each
  side six distinct Pokémon and six single-use items from 14 kinds. Each Pokémon
  has four fixed moves. Pick one of 14 preset trainers or build a custom opponent.
- **Team recommendations.** The side chosen second can use the optimizer. Choose
  a candidate pool, compare up to three teams and inspect the score breakdown.
- **Battles.** Attack, switch or use an item. The engine resolves priority, speed,
  accuracy, type matchups, six status conditions and forced replacements. Each
  move has limited uses (PP). A Pokémon out of PP can still attack with Struggle.
- **Save and resume.** A save includes both teams, the turn log and the random
  generator state. Replaying the same actions after loading gives the same results.

| Difficulty | How the opponent plays | Type guide | Move effectiveness labels |
|---|---|:---:|:---:|
| Easy | Picks a random legal move or forced replacement | Yes | Yes |
| Medium | Uses expectimax to look one round ahead | Yes | No |
| Hard | Weights likely threats and searches up to four rounds ahead | No | No |

The [type guide](web/public/type-guide.js) compares one move type with one
defending type. On Easy, move labels account for both types of a dual-type
opponent. All three difficulties use the same battle rules and team optimizer.

## Install

Use **opam** with an active **OCaml 5.5.0 or newer** switch. From the repository
root, install the dependencies and build the project.

```sh
opam install . --deps-only --working-dir
dune build
```

The [package file](pokelab.opam), generated from [dune-project](dune-project),
includes the game, test and coverage dependencies. The repository includes
the catalog and artwork, so you can play offline after installation.

<details>
<summary>System packages and optional tools</summary>

Dream needs OpenSSL and pkg-config. If opam reports missing system packages,
install them for your platform, then repeat the install command.

| Platform | Command |
|---|---|
| macOS with Homebrew | `brew install openssl pkg-config` |
| Ubuntu | `sudo apt install libssl-dev pkg-config` |

- **Node.js 22.7 or newer** runs the web tests. There is no npm install or frontend build.
- **Python 3** is only needed to [regenerate the full catalog](data/full/README.md).

</details>

## Run

```sh
dune exec web/main.exe
```

Open [Pokélab at 127.0.0.1:8080](http://127.0.0.1:8080). Keep the server running
while you play. Press `Ctrl+C` in the terminal to stop it.

### Replay the Blue battle

1. Select **Hard** and **Opponent first**. Choose **Blue**, then **Confirm opponent**.
2. Select **Optimize my team** with all 151 species. Open **View team score**
   on the first recommendation. It scores **122.79** and leads with **Omastar**.
3. Choose **Use team & start battle** and use **Surf**. Blue switches Arcanine
   out before the attack. Gengar takes the hit and survives with **29 HP**.
4. Choose **Save & exit**, then **Load game**. Check Gengar's HP, Surf's PP and
   the turn log. Use Surf again. Gengar is faster and can knock out Omastar
   with Thunderbolt.

The [full-catalog test](test/game_test.ml#L273-L327) plays this opening, saves to
a temporary directory and compares the next turn from the original and reloaded
games. Run it on its own without starting the server.

```sh
dune exec test/game_test.exe -- -only-test 'game:9:demo against Blue'
```

OUnit2 reports one selected case and 24 skipped cases. For a comparison, repeat
the opening on **Medium**. Blue keeps Arcanine in and uses Body Slam.

<details>
<summary>Terminal game and server settings</summary>

```sh
dune exec demo/easy-mode/main.exe
```

The [terminal game](demo/easy-mode/main.ml) plays against Easy using the
[eight-species starter catalog](data/starter/README.md). Enter the number of
a legal move, switch or item each turn.

The web server accepts these environment variables.

| Variable | Default | Purpose |
|---|---|---|
| `POKELAB_DATA` | `data/full` | Directory containing the five [catalog CSVs](data/starter/README.md) |
| `POKELAB_SAVES` | `web/saves` | Directory for the single save file, `latest.json` |
| `PORT` | `8080` | HTTP port on the loopback interface |

</details>

## Architecture

The [browser](web/public/) displays legal actions supplied by the
[Dream server](web/main.ml). The server checks the submitted action, runs the
OCaml game and returns the new state as JSON. Yojson handles serialization.
Lwt handles asynchronous requests and save-file I/O.

![Selected module dependencies. The browser calls Dream, Game coordinates Battle, Ai and Rng, and the optimizer shares the battle engine. Ai uses the independent Search library.](docs/architecture.svg)

| Dune library | Responsibility |
|---|---|
| [`pokelab`](src/) | Load and validate the catalog, build teams, resolve battles, choose actions and save games |
| [`search`](src/search/search.mli) | Choose an action for any model that supplies legal actions, weighted outcomes and an evaluation function |
| [`utils`](src/utils/fraction.mli) | Represent non-negative fractions in lowest terms and scale integer HP values |

### How a turn works

When you click **Surf**, [`Game.submit`](src/game.ml#L82-L98) receives your
choice. Blue's AI sees only the state **before** the turn. It has to decide
whether to switch without knowing which move you picked.

Given a pair of actions, [`Battle.round_outcomes`](src/battle.ml#L604-L654)
returns possible next states, their probabilities and the events for each.
Two callers use that same function.

- **During search**, [`Ai.Battle_model`](src/ai.ml#L301-L329) tries possible
  player replies and weights each outcome by the probability of that reply.
- **During play**, [`Rng.sample`](src/rng.ml#L22-L47) draws one outcome for the
  two chosen actions. [`Game.advance`](src/game.ml#L60-L80) records its events.

## Functional programming

| Concept | Where it matters in Pokélab |
|---|---|
| Variants and records | [`Types.status`](src/types.mli#L29-L50) lets a move specify sleep before its duration is known. A [battle condition](src/battle.mli#L4-L6) carries the remaining turns. |
| Abstract types | [`Team.create`](src/team.mli) validates a selection before it becomes a `Team.t`. A repeated species error identifies both slots. |
| Generative functors | [`Team_slots.Make`](src/team_slots.ml#L20-L74) gives rosters, bags and moves distinct slot types. A roster slot passed to `Team.Bag.set` fails to type-check. |
| Immutable updates | [`Team.Bag.set`](src/team_slots.ml#L46-L49) copies the array before updating it. Using a potion in one search branch leaves it available in the others. |
| Higher-order functions | [`List.concat_map`](src/optimizer.ml#L280-L299) expands each partial roster into its possible extensions. A fold selects the [best legal action](src/search/search.ml#L91-L114). |
| State monad | [`Rng.bind`](src/rng.ml#L1-L21) passes the updated generator to the next computation. Sampling draws from a copy so an earlier state can be replayed. |
| Explicit errors | [`Setup`](src/setup.mli) and [`Game`](src/game.mli) return typed errors for invalid transitions. [`Save.read_latest`](src/save.mli#L36-L39) distinguishes an empty slot from an unreadable save. |
| Asynchronous I/O | [`Save`](src/save.ml#L30-L72) uses Lwt to write and close a temporary file before renaming it into place. |
| Property-based testing | [QCheck](test/properties_test.ml#L316-L339) generates game trees and compares the search with a reference implementation at the same depth. |

### One implementation for three kinds of slots

At the checkpoint, using an item meant matching on six bag slots and updating
one of six record fields. A copy-paste error could consume the wrong item.
Now [the battle engine](src/battle.ml#L524) updates the slot it receives.

```ocaml
Team.Bag.set team.bag ~slot:bag_slot (Used item)
```

![One generative functor creates three distinct slot types. Rosters and bags have six slots each, and move sets have four.](docs/slots.svg)

## Algorithms

### Picking a team with beam search

There are **14,888,600,755** possible six-species rosters from 151 species.
The [optimizer](src/optimizer.ml#L259-L308) adds one species at a time and
merges duplicates by sorting the species IDs. The web app keeps the best **20**
partial rosters at sizes one through five. At size six it ranks every complete
roster reached by that search. Pruning keeps the search small but can discard
the best eventual team.

The score combines offensive and defensive coverage, shared weaknesses, speed,
role diversity and item utility. The [bag builder](src/optimizer.ml#L51-L76)
discounts duplicate items. The [lead selection](src/optimizer.ml#L240-L257)
compares each member with the opposing lead. Use the points to compare teams
against the same opponent.

The [optimizer](src/optimizer.ml#L217-L238) prefers alternatives that change
at least two members from each earlier pick. It fills any remaining places
by score. With seven eligible species, any two teams must share five members.
With six, there's only one possible team. [Follow the search against Blue](presentation.md#1-building-a-team).

### Picking a move with expectimax

[`Search.Make`](src/search/search.mli) takes a module that implements this
interface. Each outcome pairs a possible next state with its probability.

```ocaml
module type MODEL = sig
  type state
  type action
  val legal_actions : state -> action list
  val evaluate : state -> value
  val outcomes : state -> action:action -> state outcome list
end
```

At a decision node the solver keeps the best action. At a chance node it takes
the probability-weighted average of the possible outcomes. At the depth limit
it uses the model's evaluation of the position.

The same functor runs the [battle AI](src/ai.ml#L331-L372) and a
[dice game](test/search_test.ml#L15-L46). In the dice game the solver can take
one guaranteed point or gamble on three points or zero with equal probability.
It picks the gamble because **1.5** is greater than **1**.

![Illustrative expectimax example. Medium chooses A with 5 over 4. With another round and different reply weights, Hard chooses B with 6 over 4.](docs/expectimax-example.svg)

In the example, Hard can choose a different follow-up after each reply to B.
The better follow-ups score 7 and 3, so B scores **0.75 × 7 + 0.25 × 3 = 6**.

In a battle, [the player model](src/ai.ml#L257-L277) assigns 90% of the
probability to moves and 10% to switches and items when both groups are
available. Medium weights moves equally. Hard gives more weight to threatening
moves and includes remaining items and the active matchup in its evaluation.

[Iterative deepening](src/search/search.ml#L126-L162) searches one step at a
time. Hard aims for **100,000 state visits** across passes. The first pass always
finishes, even if it exceeds the budget. The solver skips a deeper pass if it
predicts it won't fit, and keeps the last complete answer if a pass runs out of
budget. In the [opening against Blue](presentation.md#3-how-blue-chooses),
Hard completes two rounds. Looking that far ahead makes Gengar's next attack
worth the immediate damage from Surf.

## Tests

```sh
dune test
dune build web/main.exe
node --test web/test.mjs
```

The OCaml suite runs **303 tests in 15 suites** with OUnit2 and QCheck.
The six [web tests](web/test.mjs) cover team editing, artwork, the optimizer,
difficulty settings, legal actions and save continuity. They start their own
local servers with temporary save directories.

![303 OCaml tests, six web tests and 95.3% library coverage. Search, Fraction, Setup and Types reached 100%.](docs/coverage.svg)

<details>
<summary>What the 15 OCaml suites check</summary>

| Suites | Tests | Focus |
|---|---:|---|
| [Battle core](test/battle_core_test.ml) | 58 | Damage, priority, accuracy, legal actions, replacements, endings and probabilities |
| [Items](test/battle_items_test.ml) and [status](test/battle_status_test.ml) | 6 + 6 | Item targets, cures, residual damage and speed modifiers |
| [Catalog](test/catalog_test.ml) | 49 | CSV validation, error locations and type effectiveness |
| [Teams](test/team_test.ml) and [slots](test/team_slots_test.ml) | 6 + 10 | Valid rosters, slot bounds and independent updates |
| [Randomness](test/rng_test.ml) | 16 | Sampling, repeatability and the three monad laws |
| [Search](test/search_test.ml) | 18 | Dice game, tie-breaking, depth limits, budgets and errors |
| [AI](test/ai_test.ml) | 29 | Evaluation, legal choices and difficulty strategies |
| [Fractions](test/fraction_test.ml) | 32 | Construction, arithmetic and reduction |
| [Optimizer](test/optimizer_test.ml) | 12 | Candidate pools, distinct alternatives and lead selection |
| [Setup](test/setup_test.ml) and [game](test/game_test.ml) | 13 + 25 | Both selection orders, full games, the Blue demo and turn history |
| [Saves](test/save_test.ml) | 18 | Disk round trips, corrupted data and I/O failures |
| [Properties](test/properties_test.ml) | 5 | Generated cases for the invariants below |

</details>

<details>
<summary>Five QCheck properties and their generated cases</summary>

| Cases | Property |
|---:|---|
| 200 | [Random legal battles](test/properties_test.ml#L170-L192) preserve valid states and terminate. |
| 40 | [Reloaded Easy and Medium games](test/properties_test.ml#L212-L254) match the original after five more steps with the same choices. |
| 500 | [Search](test/properties_test.ml#L316-L339) agrees with reference expectimax at the completed depth and respects the budget with the first-pass exception. |
| 100 | [Recommendations](test/properties_test.ml#L367-L403) contain one to three distinct rosters of six eligible species each. |
| 1,000 | [Fraction arithmetic](test/properties_test.ml#L419-L432) preserves lowest terms for sums and products. |

</details>

### Coverage

```sh
dune test --force --instrument-with bisect_ppx_ng
bisect-ppx-report summary --per-file --coverage-path _build/default/test/_bisect
bisect-ppx-report html --coverage-path _build/default/test/_bisect
```

Open `_coverage/index.html`. Bisect recorded **1,649 of 1,730 points (95.32%)**
across the 13 OCaml library modules. The web executable and JavaScript are
tested separately. Generate both reports before running a plain `dune test`
again, since that can replace the coverage data.

## Changes since the code checkpoint

| Checkpoint feedback | Final implementation | Where to verify it |
|---|---|---|
| Keep team-specific types together | [`Team`](src/team.mli) exposes `Roster` and `Bag` and owns validated team selections. | [Team tests](test/team_test.ml) |
| Remove repeated six-way updates | [`Battle.use_item`](src/battle.ml#L504-L526) now consumes an item with one `Team.Bag.set` call. | [All six bag slots tested independently](test/team_slots_test.ml#L80-L113) |
| Build all modules and declare dependencies | [`src/dune`](src/dune) uses `(modules :standard)`. The [web executable](web/dune) links Dream and Lwt. | [Package dependencies](dune-project) |
| Simplify the search result | [`Search.decision`](src/search/search.mli#L29-L39) returns a float score and integer depth and node count. | [Search tests](test/search_test.ml) |
| Remove the unused search key | [`Search.MODEL`](src/search/search.mli#L41-L56) requires only state, actions and the three operations the solver uses. | [Independent dice model](test/search_test.ml#L15-L46) |
| Shorten `numerator` and `denominator` | [`Utils.Fraction`](src/utils/fraction.mli#L13-L27) uses `num` and `den` for both argument labels and accessors. | [Fraction tests](test/fraction_test.ml#L21-L33) |
| Explain type immunities in the terminal | The [terminal log](demo/easy-mode/main.ml#L117-L140) prints “It had no effect.” for an immune target. | Try a Normal attack against Gengar. |

## Known limitations

- The [battle rules](Design.md#6-battle-rules-and-simplifications) omit critical
  hits, random damage variation, abilities, held items, weather and evolution.
  Six species use simplified Practice moves to fill their move sets.
- The player model can misjudge a human opponent. The optimizer can miss a
  stronger roster when it prunes the search.
- The server keeps one save. Saving again replaces it, and refreshing the page
  loses unsaved turns. An unfinished battle ends in a draw after 200 rounds.
- [`Utils.Fraction`](src/utils/fraction.mli) uses machine integers. Its documented
  exactness bound is 2³⁰ for numerators and denominators. In-game HP fractions
  stay below that limit.

## Data and art

We generated the [full catalog](data/full/README.md) from [PokéAPI CSV tables](https://github.com/PokeAPI/pokeapi/tree/master/data/v2/csv)
with [`build_full_catalog.py`](data/build_full_catalog.py). The browser layout
comes from our Figma mockup. [Pokémon portraits and trainer sprites](web/public/art/README.md)
come from PokéAPI and Pokémon Showdown. [Item art](web/public/art/items/README.md)
includes PokéAPI icons and a custom Wake Tonic.

[Original design proposal](Design.md) · [Presentation and worked examples](presentation.md)

## AI usage

Max and Kadin were the primary contributors to Pokélab. We led the design and
wrote and integrated most of the project, reviewing and testing the work
throughout. Claude Code helped us write and refine tests, including the QCheck
properties, and work on parts of the search's iterative deepening and node
budget, Hard AI, optimizer, terminal demo, packaging and later refactors. Codex
helped us build parts of the catalog generator, browser features and artwork
integration, and also assisted with testing, code review, debugging, README
editing and the presentation diagrams. We reviewed, adapted and tested
AI-assisted work before including it. The final technical decisions and
responsibility for the project were ours.

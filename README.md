# Pokélab

Pokélab is a Pokémon battle simulator written in OCaml by Max Apsel and Kadin
Khalloufi. You build a team of six Pokémon and six items, then battle an AI
opponent whose difficulty comes from its algorithm:

| Difficulty | How it plays |
|---|---|
| Easy | Picks a random legal move. |
| Medium | Expectimax one round ahead. |
| Hard | Expectimax with iterative deepening under a node budget, up to four rounds ahead. |

A team optimizer recommends rosters against a chosen opponent, games can be
saved and resumed, and everything runs in a browser UI served by Dream. The
original proposal is in [Design.md](./Design.md). For a guided walkthrough with
diagrams, the one we follow at the demo, see
[presentation.md](./presentation.md).

![A battle on Hard: Omastar against Blue's Arcanine.](docs/battle.png)

## Features

- **151 Pokémon** with Gen I types, four moves each, 14 items and 14 preset
  trainers (the Gym Leaders, the Elite Four, Red and Blue).
- **A full battle engine:** power, accuracy, priority, same-type bonus, type
  effectiveness with immunities, Struggle, burn, freeze, paralysis, poison,
  sleep and drowsiness, items (HP, PP, revives, cures), switching, forced
  replacements, wins, draws and a 200-round limit.
- **Exact probabilities:** a round returns every possible result with its
  probability, which is what the AI searches over.
- **Three AI difficulties** built on one reusable expectimax library.
- **Team optimizer:** a beam search that recommends three different teams and a
  bag of items against the opponent, with a score breakdown for each.
- **Save and load:** one save that restores the battle, its history and the
  random state, so a loaded game plays on exactly as it would have.
- **Browser UI:** team building with search, filters and sorting, the
  optimizer, battles with a turn log, and saves.

## Install

Requirements: OCaml 5.5 and opam. Install the OCaml dependencies (including the
test libraries) from the repository root:

```sh
opam install . --deps-only --working-dir
```

The dependencies are listed in [pokelab.opam](./pokelab.opam): `dune`,
`yojson`, `dream` and `lwt`, plus `ounit2`, `qcheck-core`, `qcheck-ounit` and
`bisect_ppx_ng` for the tests.

System packages: Dream needs OpenSSL and pkg-config. If opam reports them
missing, install them with your system package manager (for example
`brew install openssl pkg-config` on macOS or
`sudo apt install libssl-dev pkg-config` on Ubuntu) and rerun the command above.

Other tools outside opam, both optional:

- **Node.js 22.7 or newer** runs the web integration tests. No npm install is
  needed.
- **Python 3** is only needed to regenerate the full catalog from PokéAPI's
  CSVs (see [data/full/README.md](./data/full/README.md)). The generated CSVs are
  checked in, so building and playing don't need it.

## Run

```sh
dune build                          # build everything
dune exec web/main.exe              # the browser UI at http://127.0.0.1:8080
dune exec demo/easy-mode/main.exe   # a terminal battle against Easy AI
```

In the browser:

1. Pick a difficulty and which side builds its team first.
2. Build your team: click a slot to change a Pokémon or item, or **Browse all
   151 Pokémon** to search by name, number, type or move, filter by type and
   sort by any stat.
3. Pick the opponent: a preset trainer, a team built by hand, or the
   optimizer's recommendation for whichever side builds second.
4. Battle: choose a move, switch or item each round and read what happened in
   the log.
5. **Save & exit** keeps the battle. **Load game** resumes it later.

To reproduce the demo exactly, follow the steps in
[presentation.md](./presentation.md#2-live-demo).

The terminal demo uses the small [starter catalog](./data/starter/README.md)
(8 species) and lists your legal moves, switches and items by number each
round.

| Environment variable | Default |
|---|---|
| `POKELAB_DATA` | `data/full` (any directory with the five CSVs in the [starter format](./data/starter/README.md)) |
| `POKELAB_SAVES` | `web/saves` (stores `latest.json`) |
| `PORT` | `8080`, on the loopback interface only |

## How the code is organised

Three dune libraries and two executables:

| Folder | What it is |
|---|---|
| `src/search/` | Library `search`: a depth-limited expectimax over any game. Knows nothing about Pokémon. |
| `src/utils/` | Library `utils`: `Utils.Fraction`, exact non-negative fractions. |
| `src/` | Library `pokelab`: the game. |
| `web/` | The Dream server and the JavaScript UI in `web/public/` (no frontend build). |
| `demo/easy-mode/` | The terminal battle. |
| `test/` | 15 OUnit2 suites, one executable each. |
| `data/` | The starter and full catalogs as CSV. |

Libraries we use:

| Library | What for |
|---|---|
| Dream | The web server: JSON API routes and the static UI files |
| Lwt | Asynchronous file I/O for saves, and Dream's request handlers |
| Yojson | Saves and the browser API |
| OUnit2, QCheck | Unit tests and randomized property tests |
| bisect_ppx_ng | Test coverage |

The `pokelab` modules, from the bottom up:

```
Team_slots   fixed-size slot collections (roster 6, bag 6, moves 4)
Types        shared IDs, elements, stats, HP/PP, statuses, sides
Catalog      loads and checks the CSVs, type chart
Team         a valid roster of six distinct species and a bag of six items
Rng          randomness as a state monad
Battle       the immutable battle engine and its exact round outcomes
Ai           Easy, Medium and Hard (uses the search library)
Optimizer    beam-search team recommendations
Setup        the team-building steps before a battle
Game         a running game: battle, AI turns, history, random state
Save         reading and writing the save file (Lwt)
```

A few design choices worth pointing out:

- **Immutable state everywhere.** `Battle.t` and `Game.t` are values. The AI
  explores futures by computing new battles, never by undoing moves.
- **Randomness is a state monad** (`Rng`). A random computation is an
  `'a Rng.t` built with `let*`, and `Rng.run` supplies the state once at the
  top. That makes every game reproducible from its seed, which saves rely on.
- **Slots can't be mixed up.** `Team_slots.Make (Size) ()` is a generative
  functor, so the roster, bag and move slots are three different abstract types,
  created only through a range-checked `of_int`. No code outside that module
  mentions 6 or 4.
- **A small public battle interface.** Game code uses `legal_actions`,
  `round_outcomes` and `replace`. The engine's individual steps are only
  reachable as `Battle.For_testing`, so the tests can check each rule on its
  own.
- **Errors are values.** Loading, team building, battle actions, the search and
  saves all return `result` types with specific error variants.

## The search library and the AI

`Search.Make` is a functor over any game described as a `Search.MODEL`:

```ocaml
module type MODEL = sig
  type state
  type action
  val legal_actions : state -> action list
  val evaluate : state -> value
  val outcomes : state -> action:action -> state outcome list  (* probabilities sum to 1 *)
end
```

This is the standard expectimax tree for a game with chance, the same as a
Markov decision process. A state is a **decision node** whose edges are its
legal actions. Taking an action leads to a **chance node** whose edges are
`outcomes`, each with its probability. The search computes the best action's
expected value: the maximum over actions of the probability-weighted average
over outcomes, down to a depth limit, where `evaluate` scores the leaves.

A battle is really a simultaneous-move game: both sides choose at once. We
model the human player's choice as part of the chance node, a probability
distribution over their actions, which turns the battle into an MDP that
expectimax solves.

`best_action` deepens one step at a time (iterative deepening) and stops when
the next depth would not fit in the node budget, predicting each search's
size from how fast the last one grew. The one-step search always finishes, so
there is always an answer. To show the library is independent of Pokémon,
[test/search_test.ml](./test/search_test.ml) runs it on a dice game.

How the difficulties use it ([src/ai.mli](./src/ai.mli)):

- **Easy:** a random legal move or replacement.
- **Medium:** one round deep. It expects the player to attack: 90% of the weight
  goes to the player's moves and 10% to their other actions.
- **Hard:** as deep as a budget of 100,000 visited states allows, up to four
  rounds (about 0.2 seconds a turn). It expects the player's strongest attacks,
  weighted by how much of its HP each threatens, and adds item and matchup terms
  to the evaluation. In play it finishes off weakened Pokémon and switches out
  of bad matchups.

In our runs of 100 games each, Medium beat Easy 88 to 12 and Hard beat Medium
62 to 38. A strong human can still beat Hard.

The **team optimizer** ([src/optimizer.mli](./src/optimizer.mli)) scores a team
against the opponent on six factors (offensive coverage, defensive coverage,
shared weaknesses, speed, role diversity and item utility) and builds teams one
member at a time, keeping the best 20 partial teams at each step (a beam
search). It returns three teams that each differ from the others by at least
two members, and leads with the member that matches up best against the
opponent's lead.

## Tests

```sh
dune test                    # 303 OUnit2 and QCheck tests in 15 suites
dune build web/main.exe
node --test web/test.mjs     # 6 web integration tests (starts its own servers)
```

| Suite | Tests | What it checks |
|---|---|---|
| `battle_core_test` | 58 | Damage, action order, move effects, accuracy, illegal actions, replacements, endings, round outcomes summing to 1 |
| `battle_items_test`, `battle_status_test` | 6 + 6 | Item rules, statuses, speed modifiers |
| `catalog_test` | 49 | The starter data, the type chart and 21 kinds of bad CSV, each with its exact error |
| `team_test`, `team_slots_test` | 6 + 10 | Team validation; slot bounds for rosters, bags and move sets |
| `rng_test` | 16 | Sampling, repeatability and the three monad laws |
| `search_test` | 18 | The search on a dice game: values, ties, depth, budget, errors |
| `ai_test` | 29 | The evaluation and each difficulty's choices |
| `fraction_test` | 32 | Construction, arithmetic and lowest terms |
| `optimizer_test` | 12 | Distinct alternatives, small and exact pools, the lead |
| `setup_test`, `game_test` | 13 + 25 | Team-building steps; full games, history and legal choices; the demo against Blue on the full catalog |
| `save_test` | 18 | Round trips, broken saves and disk errors |
| `properties_test` | 5 | QCheck properties, below |

[test/properties_test.ml](./test/properties_test.ml) states each property as an
`INVARIANT` comment and checks it on hundreds of random cases:

- Battles between random teams with random legal play stay valid and always end.
- A game saved at any point loads back and plays on exactly like the original.
- For random game trees, the search stays within its budget and gives exactly
  the same answer as a plain reference expectimax.
- Recommended teams are valid: one to three different teams of six species from
  the pool.
- Fraction sums and products are always in lowest terms.

### Coverage

```sh
rm -rf _build/default/test/_bisect
dune test --force --instrument-with bisect_ppx_ng
bisect-ppx-report summary --per-file --coverage-path _build/default/test/_bisect
bisect-ppx-report html --coverage-path _build/default/test/_bisect   # writes _coverage/index.html
```

Run the report right after the instrumented run: a plain `dune test` clears
the coverage data.

| File | Coverage |
|---|---|
| `src/search/search.ml` | 100% |
| `src/utils/fraction.ml` | 100% |
| `src/setup.ml` | 100% |
| `src/types.ml` | 100% |
| `src/team.ml` | 97.8% |
| `src/save.ml` | 97.6% |
| `src/optimizer.ml` | 96.6% |
| `src/ai.ml` | 95.8% |
| `src/battle.ml` | 95.3% |
| `src/game.ml` | 95.2% |
| `src/team_slots.ml` | 94.7% |
| `src/rng.ml` | 93.3% |
| `src/catalog.ml` | 90.8% |
| **Total** | **95.3%** |

The web server (`web/*.ml`) is an executable, so the Node tests cover it
instead of bisect.

## Changes since the code checkpoint

- Team-related types moved out of `Types` into `Team.Roster` and `Team.Bag`.
- The hard-coded six team and bag slots (and four move slots) became one
  `Team_slots.Make` functor over an array, so an `item5` typo is impossible.
- `src/dune` uses `(modules :standard)`, so every module is built and covered.
- The search's result is a plain record (`expanded_nodes : int`), and the unused
  `key` was removed from `MODEL`.
- Added: the Hard AI, the QCheck properties, `Game.legal_actions`, save and
  load in JSON, and the opam file.
- The terminal demo prints "It had no effect." when a move hits an immune type
  (for example a Normal move against Gengar, a Ghost type).

## Known limitations

- The rules are simplified (see [Design.md](./Design.md), section 6): no
  critical hits, random damage, abilities, held items, weather or evolution,
  and some moves have simplified effects. Six species with fewer than four
  supported moves get placeholder "Practice" moves.
- The AI treats the player as a probability distribution, not as an opponent
  playing their best, so it can be exploited.
- There is one save slot, and a new save replaces it. Refreshing the page loses
  unsaved turns.
- `Utils.Fraction` is exact only while numerators and denominators stay below
  2^30, which the game's HP fractions always do.
- The terminal demo plays only against Easy, with the starter catalog.

## Data and art

- **Data.** The full catalog is generated from the
  [PokéAPI CSV tables](https://github.com/PokeAPI/pokeapi/tree/master/data/v2/csv)
  by [data/build_full_catalog.py](./data/build_full_catalog.py). See
  [data/full/README.md](./data/full/README.md) for how it was built.
- **Art.** The browser layout is based on our Figma mockup.
  [Pokémon portraits and trainer sprites](./web/public/art/README.md) come from
  the PokéAPI and Pokémon Showdown repositories.
  [Item art](./web/public/art/items/README.md) includes PokéAPI icons and a
  custom Wake Tonic.

## AI usage

Max and Kadin were the primary contributors to Pokélab. We led the design and
wrote and integrated most of the project, reviewing and testing the work
throughout. Claude Code helped us write and refine tests, including the QCheck
properties, and work on parts of the search's iterative deepening and node
budget, Hard AI, optimizer, terminal demo, packaging and later refactors. Codex
helped us build parts of the catalog generator, browser features and artwork
integration, and also assisted with testing, code review, debugging, and the
presentation diagrams. We reviewed, adapted and tested AI-assisted work before
including it; the final technical decisions and responsibility for the project
were ours.

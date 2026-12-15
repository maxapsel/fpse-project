# Pokélab

Pokélab is a Pokémon battle simulator written in OCaml by Max Apsel and Kadin
Khalloufi. You build a team of six Pokémon and six items and battle an AI
opponent whose difficulty is tied to its algorithm: random moves (Easy), a
one-round expectimax search (Medium) and a deeper bounded search (Hard). A team
optimizer and a browser interface are planned. The full plan is in [Design.md](./Design.md).

This README is our code checkpoint progress report.

## Play in the browser

From the repository root with the OCaml dependencies below installed, run

```sh
dune exec web/main.exe
```

Open [Pokélab](http://127.0.0.1:8080). The JavaScript interface in
[`web/public/`](./web/public) needs no npm install or frontend build. A separate
Dream executable in [`web/`](./web) connects it to the existing Pokélab library.

- Choose which side goes first. Click a Pokémon to replace it or swap slots,
  or choose **Browse all 151 Pokémon** to edit several slots at once. Use
  **Apply team** to keep the changes or **Cancel** to discard them.
  Slot 01 leads the team. Click any item to change it.
- Search by name, Pokédex number (such as `#025`), type, or move. Filter by
  either of a Pokémon’s types and sort by name, number, or any of its six stats.
- Choose a preset trainer or build the opponent by hand. The optimizer can
  rank teams for whichever side goes second. **Use only these**, **Add**, and
  **Remove** apply to every match across all pages. Select at least six
  candidates and use **View team score** to see the evaluation and item bag.
- **Save & exit** writes one local save on the server. **Load game** resumes
  it, including turn history and random state. A new save replaces the last
  one. Unsaved turns are lost when you refresh the page.

The web app loads the [full catalog](./data/full/README.md) by default. The interface uses the artwork
from the supplied Figma design and type emblems for Pokémon without portraits.
To use another catalog, set `POKELAB_DATA` to a directory containing the five
CSVs in the [starter format](./data/starter/README.md) and restart the server.
Use separate save directories for incompatible catalogs.

| Environment variable | Default |
|---|---|
| `POKELAB_DATA` | `data/full` |
| `POKELAB_SAVES` | `web/saves` (stores `latest.json`) |
| `PORT` | `8080` on the loopback interface |

The optional web integration tests use Node.js 22.7+ and start temporary servers
with separate save directories for the full and starter catalogs.

```sh
dune build web/main.exe
node --test web/test.mjs
```

## Building, running and testing

Requirements: OCaml 5 with the course's opam packages (`dune`, `ounit2`,
`yojson`, `dream`, `lwt`, and `bisect_ppx_ng` for coverage). Nothing else is needed.

```sh
dune build                                  # build everything
dune test                                   # run all test suites
dune exec demo/easy-mode/main.exe           # play a battle against Easy AI in the terminal
dune exec demo/dream/main.exe               # Dream "hello world" (http://localhost:8080)
```

The terminal demo shows each round's state, lists your legal actions (moves,
switches and items, by number) and prints what happened.

### Coverage

```sh
dune test --force --instrument-with bisect_ppx_ng
bisect-ppx-report summary --per-file --coverage-path _build/default/test/_bisect
bisect-ppx-report html --coverage-path _build/default/test/_bisect  
```

Current coverage is 93% of the project (201 tests in 9 suites). Most of the
uncovered code is functions that are declared but not written yet (will be higher with final project).

| File | Coverage |
|---|---|
| `src/search/search.ml` | 100% |
| `src/utils/fraction.ml` | 100% |
| `src/types.ml` | 100% |
| `src/battle.ml` | 98% |
| `src/rng.ml` | 90% |
| `src/ai.ml` | 89% |
| `src/catalog.ml` | 85% |
| `src/team.ml` | 77% |

## Where the code is

| Folder | What it is |
|---|---|
| `src/search/` | Library: `search`, a depth-limited expectimax over any game. |
| `src/utils/` | Library: `utils`, with `Utils.Fraction`, exact non-negative fractions. |
| `src/` | Game library: `pokelab`, with the catalog, teams, battle engine, randomness and AI. |
| `demo/easy-mode/` | Terminal battle against Easy AI. |
| `demo/dream/` | Dream setup check from the proposal. |
| `test/` | OUnit2 test suites, one executable per suite. |
| `data/starter/` | Starter game data as CSV: 8 species, 15 moves, 10 items, 2 trainers. |
| `data/full/` | Web catalog with 151 species, four moves per species, 14 items, and the existing two trainer presets. |

### The search library

Search.Make is a functor: give it any game as a Search.MODEL (states, legal
actions, an evaluation, and each action's outcomes with probabilities) and its
best_action picks the move with the highest expected value up to max_depth
steps ahead (default 2). The AI uses it for battles (src/ai.ml), and
test/search_test.ml runs it on a dice game to show it works without Pokémon.

## Progress

### What is working

- Catalog (`catalog.ml`): loads species, moves, move sets and items from
  CSV and reports precise errors, such as a bad header, a wrong field with its
  row and column, an unknown move, or a missing or repeated move slot. It also
  has the type effectiveness chart, including dual types and immunities.
- Teams (`team.ml`): validates a roster of six distinct species and a bag
  of six items.
- Battle engine (`battle.ml`): a complete, immutable battle.
  - Moves with power, accuracy, priority, same-type bonus and type
    effectiveness, and Struggle when a Pokémon is out of PP.
  - Action order: switches, then items, then moves by priority and speed, with
    speed ties split 50/50.
  - Status effects: burn, freeze, paralysis, poison, sleep (1 to 3 turns) and
    drowsiness, with their skip chances, speed changes and end-of-round damage.
  - Items: HP potions, PP restores, revives and status cures.
  - Switching, forced replacements after a faint, wins, draws and a 200-round
    limit.
  - `round_outcomes` returns every possible result of a round with its exact
    probability, which is what the search needs.
- Randomness (`rng.ml`): a state monad (see below).
- AI (`ai.ml`):
  - Easy picks a random legal move or replacement.
  - Medium runs the search one round deep. It treats the player's choice
    as a chance event (90% of the weight on attacks) and judges forced
    replacements by the round after.
- Terminal demo: a full battle against Easy AI.
- Team optimizer (`optimizer.ml`) recommends teams against a selected opponent.
- Game setup and session management (`setup.ml`, `game.ml`).
- Saving and loading battles (`save.ml`).
- Dream web server (`web/main.ml`) serves the browser interface and
  handles API requests for team recommendations, battles and saves.

### Not done yet (Done by Presentation)

- Hard AI: deeper search with a node budget (`max_nodes` is accepted but
  not used yet).
- Trainers: `trainers.csv` is not loaded yet, and `Catalog.trainer`,
  `all_trainers` and `Team.of_trainer` are unimplemented.
- Other catalog functions: `all_species`, `all_moves` and
  `search_species`.
- Saving and loading: the JSON functions (`Team.to_json`/`of_json`,
  `Battle.to_json`/`of_json`, `Rng.encode`/`decode`).
- Full Gen 1 data: the starter data has 8 species.
- `.opam` file: for the final submission.
- UI: based on figma presentation

## Feedback from proposal

1. Possible reuse? (`Battle.condition` previously repeated
   `Types.ailment`). Now they come from one parametrized type,
   `type 'sleep status = Burn | Freeze | Paralysis | Poisoned | Sleep of 'sleep | Drowsiness`.
   The catalog uses `ailment = unit status` (sleep has no length yet), and a
   battle uses `condition = sleep_turns status option` (`None` is healthy and
   sleep carries its turns left).
2. Added `Utils` library with `Fraction`: `src/utils/` has an abstract
   `Utils.Fraction.t`, always in lowest terms, built with
   `make : numerator:int -> denominator:int -> t option`, with `plus`, `times`,
   `compare` and `scale` (an integer times a fraction, rounded down, without
   overflow). This replaced the old `hp_fraction` record in the catalog and the
   overflow trick in the battle.
3. `Rng` is now a state monad:  A random computation is an `'a Rng.t`,
   combined with `return`, `bind`, `map` and `let*`/`let+`, so no code passes
   the random state around by hand. `Rng.run` supplies it once, at the top. A
   draw never changes the state it is given, so computations are repeatable.
   The tests check the three monad laws.
4. A default for the search limits: `best_action` takes
   optional `?max_depth` and `?max_nodes` with defaults (`Search.default_max_depth`
   and `Search.default_max_nodes`). We also moved `Search` into its own library
   with `module type S` and its own outcome type, and replaced its mutable node
   counter with a count passed through the recursion.

## Tests

`test/` has 9 OUnit2 suites:

- `battle_items_test` and `battle_status_test`: item and status rules.
- `battle_core_test`: HP fractions, team slots, Struggle, action order, move
  effects, accuracy, illegal actions, replacements, endings and the round limit.
  It also checks that every pair of legal actions gives outcome probabilities
  that sum to 1.
- `catalog_test`: the starter data, type effectiveness, and 21 kinds of invalid
  CSV, each with its exact error.
- `team_test`: valid teams and each team error.
- `rng_test`: sampling rules, repeatability and the monad laws.
- `search_test`: the search on a dice game.
- `ai_test`: evaluation, Easy and Medium.
- `fraction_test`: construction, arithmetic, laws over many pairs, and
  overflow-safe scaling.

Tests are generated from tables of cases. Shared helpers are in `test/fixtures.ml`.

## AI usage

Max used Codex and Kadin used Claude, mainly to explain concepts and
break down which test cases were missing. AI was also used to write 
the terminal demo (`demo/easy-mode/`), including its main game loop. 
We reviewed and tested every change.

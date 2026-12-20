# Pokélab

**Kadin Khalloufi and Max Apsel** · Functional Programming in Software Engineering · Johns Hopkins University

[Team building](#1-building-a-team) · [Live demo](#2-live-demo) · [Battle AI](#3-how-blue-chooses) · [Code](#4-code-walkthrough) · [Tests](#5-build-tests-and-coverage) · [Q&A](#questions-and-credits) · [Setup](README.md#run)

## 1. Building a team

Pokélab is a six-on-six battle simulator written in OCaml. You pick a team, bring six single-use items and face a trainer in the browser. Each Pokémon has four moves.

![The game includes 151 Pokémon, 14 preset trainers and 14 items. Each side brings six Pokémon and six items.](docs/catalog.png)

We use the same battle rules to answer two questions. **Which six should I bring?** A beam search builds a team. **What should I do this turn?** Expectimax compares the outcomes of attacking, switching and using items.

### Would you keep the ninth-best trio?

There are **14,888,600,755** ways to pick six distinct species from 151. Against Blue, our [optimizer](src/optimizer.ml#L259-L308) adds one member at a time, merges duplicate rosters and keeps the **20 highest-scoring partial teams** at each size. Follow the blue line.

![A real run against Blue. One path to the top team ranks 1st, 4th, 9th, 5th, 2nd and 1st as it grows. The final recommendations rank 1st, 7th and 10th.](docs/beam-search.png)

Mewtwo, Machamp and Omastar ranked **ninth** together. After adding Zapdos, Snorlax and Pikachu, that roster finished **first**. Keeping several possibilities lets a weaker start pay off later. A limited beam can still miss the best team.

<details>
<summary><strong>Where did 2,810 pairs come from?</strong></summary>

Each of the 20 retained species can pair with 150 others. That gives 3,000 expansions. We see each pair drawn from the top 20 twice, once in each order. Sorting the IDs and removing those 190 duplicates leaves **2,810 distinct pairs** to score.

</details>

<details>
<summary><strong>Why did the optimizer recommend teams 1, 7 and 10?</strong></summary>

At six members we ranked all **2,878** complete teams reached in this run. We [prefer alternatives](src/optimizer.ml) that change at least two members relative to each earlier pick. If the pool is too small, we fill the remaining places by score. With exactly six eligible species there is only one roster.

| Recommendation | Score rank | Points | Roster or changes from the first team |
|---|---:|---:|---|
| Best matchup | 1 | 122.79 | Omastar, Pikachu, Machamp, Snorlax, Zapdos, Mewtwo |
| Alternative 1 | 7 | 122.24 | Magneton and Hitmonlee replace Machamp and Zapdos |
| Alternative 2 | 10 | 122.14 | Alakazam and Gengar replace Pikachu and Mewtwo |

The score combines offensive and defensive coverage, repeated weaknesses, speed, role diversity and item utility. The [bag builder](src/optimizer.ml#L51-L76) favors useful cures and discounts duplicate items. Scores are matchup points. They do not represent win probabilities.

The chart shows one way to assemble the team. The optimizer picks the lead separately by comparing each member with Blue’s opener. Omastar leads against Arcanine.

</details>

---

## 2. Live demo

[Open Pokélab](http://127.0.0.1:8080) · [Run instructions](README.md#run)

1. Select **Hard** and **Opponent first**. Choose **Blue**, then **Confirm opponent**.
2. Select **Optimize my team** with all 151 species. Open **View team score** on the first team. Its score should be **122.79**.
3. Choose **Use team & start battle**. Pause before picking a move.

### You’re Blue. Would you switch out Arcanine?

Omastar can knock out Arcanine with Surf. You have to choose before you know what the player will do.

![Turn one on Hard. Omastar faces Blue’s Arcanine. The player can use Surf, Double-Edge, Ice Beam or Submission.](docs/battle.png)

**Try Surf.** Read the battle log in order. Who took the hit? Choose **Save & exit**, then **Load game**. Check the HP, remaining move uses and log. Try Surf again and choose a replacement if Omastar faints.

<details>
<summary><strong>Other demo paths and edge cases</strong></summary>

- Repeat the opening on **Medium**. Blue uses Body Slam, which can paralyze Omastar.
- Choose **My team first** to build a team manually. Search by type or move, change an item, then optimize the opponent.
- Remove candidates and press **Find teams** to rerun the optimizer against the same opponent. With fewer than six candidates the button is disabled.
- A Normal attack such as Strength does no damage to Gengar because Ghost is immune to Normal. The log explains the result.
- A Pokémon with no move uses left can attack with Struggle. A healing item cannot target a full-health Pokémon.
- Refreshing discards unsaved turns. **Load game** resumes the last save.
- Run `dune exec demo/easy-mode/main.exe` to play against Easy in the terminal with the eight-species starter catalog.

</details>

---

## 3. How Blue chooses

### Why send out Gengar when Blastoise takes less damage?

We ran **Hard** from the same opening twice, changing only the search depth. The top row shows what happens if Omastar uses Surf. The scores below average over **all** modeled player choices. Higher is better for Blue.

![Blastoise keeps 106 of 139 HP and wins the one-round comparison, −0.155 to −0.447. Gengar keeps 29 of 120 HP, threatens Thunderbolt and wins the two-round comparison, +0.408 to +0.221.](docs/blue-switch.png)

Blastoise looks better after one round. Gengar survives with **29 HP** and can knock out Omastar with **Thunderbolt** if it stays in. Looking ahead one more round changes Blue’s choice.

| Difficulty | How Blue decides | First action |
|---|---|---|
| Easy | Picks a legal attack uniformly at random | Varies |
| Medium | Searches one round and weights player attacks equally | Body Slam |
| Hard | Weights replies by threat and searches up to four rounds | Switch to Gengar |

<details>
<summary><strong>Why did Hard stop at two rounds?</strong></summary>

[Iterative deepening](src/search/search.ml#L126-L162) keeps the last complete answer. The first pass visits 147 states. The next visits 23,590 more, for **23,737 total**. At that growth rate the next pass would need about 3.8 million visits, well beyond the remaining budget.

Hard targets 100,000 visits. The first pass always finishes, even with a smaller budget. Later passes can be skipped or abandoned. A required replacement at the root adds one search step because replacing a fainted Pokémon takes no round.

</details>

### How do you score a move you haven’t played?

- **Decision node.** Blue controls the choice, so keep the highest score.
- **Chance node.** Player replies, accuracy and speed ties have probabilities, so take the weighted average.
- **Leaf.** At the depth limit, [score the position](src/ai.ml#L23-L55) from Blue’s perspective.

![Illustrative expectimax tree. Medium picks A with 5 over 4. Hard picks B with 6 over 4 after evaluating C and D. Blue nodes choose and orange nodes average.](docs/expectimax-example.svg)

**Read B on Hard from right to left.** On the 75% branch, D scores 7 and beats C’s 5. On the other branch, C wins with 3. That gives B **0.75 × 7 + 0.25 × 3 = 6**, beating A’s 4. These example numbers illustrate both a deeper search and different reply weights.

<details>
<summary><strong>How does Blue predict the player and evaluate a position?</strong></summary>

When both attacks and other actions are possible, the [battle model](src/ai.ml#L240-L329) gives attacks 90% of the weight and splits the remaining 10% over switches and items. Hard favors attacks that threaten more of the active opponent’s remaining HP. In this opening it assigns about **52%** to Surf.

The basic score sums each side’s remaining HP fractions, adds a bonus for survivors and subtracts status penalties. Blue’s score is its total minus the player’s. Hard also considers unused items and the active matchup. A win outweighs any ordinary material advantage.

</details>

<details>
<summary><strong>Is expectimax the same as a Markov decision process?</strong></summary>

An MDP describes a decision problem. Expectimax is the algorithm we use to search possible futures.

The two players choose simultaneously. Once we fix a model for how the player chooses from the current state, each AI action induces a probability distribution over successor states. That lets us plan from Blue’s perspective as an MDP. A human can exploit mistakes in our model.

</details>

---

## 4. Code walkthrough

### Can Blue see your move?

[Game.submit](src/game.ml#L82-L98) receives your action, but calls `choose game` using only the pre-turn state. Only after Blue commits does the game pair the two actions.

![Search and live play both call Battle.round_outcomes. Search averages weighted outcomes. Live play samples one and records the events.](docs/turn.svg)

| Open in the code | What to look for |
|---|---|
| [Ai.Battle_model](src/ai.ml#L301-L329) | Multiply the probability of a player reply by the probability of each resulting battle outcome. |
| [Battle.round_outcomes](src/battle.ml#L604-L654) | Resolve action order and return every possible new battle with its events and probability. |
| [Rng.sample](src/rng.ml#L22-L47) | Draw one result from a copy of the generator. Exploring hypothetical turns leaves the live game untouched. |

### Could the same search play a dice game?

[Search.MODEL](src/search/search.mli#L41-L56) is the entire contract a game supplies.

```ocaml
module type MODEL = sig
  type state
  type action
  val legal_actions : state -> action list
  val evaluate : state -> value
  val outcomes : state -> action:action -> state outcome list
end
```

[Search.Make](src/search/search.ml#L53-L89) turns the model into a solver. The two mutually recursive functions match the tree. `state_value` takes the maximum and `action_value` computes the weighted sum.

```ocaml
module Dice_search = Search.Make (Dice)
module Medium_search = Search.Make (Battle_model (Medium_strategy))
```

In the [dice test](test/search_test.ml#L15-L46), would you take a guaranteed point or gamble on 3 or 0 with equal probability? The same solver chooses the gamble because **1.5 beats 1**.

### Can the compiler catch a bag mix-up?

**At the checkpoint** we repeated the same update six times. Would the compiler catch a typo if the last line updated `item5`?

```ocaml
match bag_slot with
| Types.BagSlot1 -> { team.bag with item1 = entry }
| Types.BagSlot2 -> { team.bag with item2 = entry }
| Types.BagSlot3 -> { team.bag with item3 = entry }
| Types.BagSlot4 -> { team.bag with item4 = entry }
| Types.BagSlot5 -> { team.bag with item5 = entry }
| Types.BagSlot6 -> { team.bag with item6 = entry }
```

Both fields have the same type, so that typo would compile. Today the [same operation](src/battle.ml#L524) takes one line.

```ocaml
Team.Bag.set team.bag ~slot:bag_slot (Used item)
```

![Team_slots.Make creates independent abstract slot types for a six-member roster, a six-item bag and four moves.](docs/slots.svg)

[Team_slots.Make](src/team_slots.ml#L20-L74) is a **generative functor**. Each call creates a fresh abstract slot type. Passing a roster slot to `Team.Bag.set` fails at compile time. Copying the array before updating it keeps the original available to other search branches.

<details>
<summary><strong>Module map, Dune libraries and external dependencies</strong></summary>

![The Dream server calls Setup, Game and Save. The game uses the battle engine and AI, which relies on the independent search library.](docs/architecture.svg)

Dune builds [pokelab](src/dune) for the game, [search](src/search/dune) for generic expectimax and [utils](src/utils/dune) for exact fractions.

| Library | Role |
|---|---|
| Dream | [HTTP routes and static files](web/main.ml) |
| Lwt | Asynchronous request handling and file I/O |
| Yojson | Browser API and saved game data |
| OUnit2 and QCheck | Unit tests and randomized properties |
| bisect_ppx_ng | OCaml coverage instrumentation |

</details>

<details>
<summary><strong>State, saves and errors</strong></summary>

- `Battle.t` and `Game.t` are immutable. The search builds new positions without undoing moves.
- [Rng](src/rng.ml) represents a random computation as `state -> 'a * state`. Its `bind` passes the updated generator to the next computation.
- [Save](src/save.ml) writes JSON to a temporary file and renames it into place. A save includes the battle, history and current generator state.
- [Game](src/game.mli) exposes legal actions and replacements. The [web layer](web/game_json.ml) checks submitted commands against them. Loading, team building, search and saves return specific error variants through `result`.
- [Battle.For_testing](src/battle.mli) exposes individual rules to the tests. Normal play uses the public battle operations.

</details>

---

## 5. Build, tests and coverage

```sh
dune build
dune test --force
node --test web/test.mjs
```

![303 OCaml tests in 15 suites, 6 web integration tests and 95.3% coverage across 13 OCaml library modules. Search, Fraction, Setup and Types reached 100%.](docs/coverage.svg)

**Does a loaded game play out the same way?** In [40 generated cases](test/properties_test.ml#L228-L254) on Easy and Medium, we serialize a game, reload it and play the same next five steps from both copies. QCheck compares the results, including their histories and random states.

<details>
<summary><strong>Generate the coverage report</strong></summary>

```sh
dune test --force --instrument-with bisect_ppx_ng
bisect-ppx-report summary --per-file --coverage-path _build/default/test/_bisect
bisect-ppx-report html --coverage-path _build/default/test/_bisect
```

Open `_coverage/index.html`. Bisect recorded **1,649 of 1,730** instrumentation points across the OCaml libraries. The six Node tests cover the web app separately.

</details>

<details>
<summary><strong>Five QCheck properties</strong></summary>

| Cases | Property |
|---:|---|
| 200 | Random legal battles preserve valid states and terminate. |
| 40 | Save and reload preserve the continuation under the same actions. |
| 500 | Search agrees with [reference expectimax](test/properties_test.ml#L288-L339) at the completed depth and respects the budget with the first-pass exception. |
| 100 | Each recommended roster contains six distinct eligible species. |
| 1,000 | Fraction sums and products stay in lowest terms for the generated inputs. |

</details>

<details>
<summary><strong>All 15 OCaml suites</strong></summary>

| Suite | Tests | What it checks |
|---|---|---|
| `battle_core_test` | 58 | Damage, action order, move effects, accuracy, illegal actions, replacements, endings, round outcomes summing to 1 |
| `battle_items_test`, `battle_status_test` | 6 + 6 | Item rules, statuses, speed modifiers |
| `catalog_test` | 49 | The starter data, the type chart and 21 kinds of bad CSV, each with its exact error |
| `team_test`, `team_slots_test` | 6 + 10 | Team validation, slot bounds for rosters, bags and move sets |
| `rng_test` | 16 | Sampling, repeatability and the three monad laws |
| `search_test` | 18 | Dice game values, ties, depth, budget and errors |
| `ai_test` | 29 | The evaluation and each difficulty's choices |
| `fraction_test` | 32 | Construction, arithmetic and lowest terms |
| `optimizer_test` | 12 | Distinct alternatives, small and exact pools, the lead |
| `setup_test`, `game_test` | 13 + 25 | Team-building steps, full games, history and legal choices, the demo against Blue on the full catalog |
| `save_test` | 18 | Round trips, broken saves and disk errors |
| `properties_test` | 5 | The QCheck properties above |

</details>

---

## Questions and credits

<details>
<summary><strong>What else changed after the checkpoint?</strong></summary>

| Checkpoint comment | What we changed |
|---|---|
| Team types lived in `Types` | They moved to `Team.Roster` and `Team.Bag`. |
| Six slots hard-coded, `item5` typo risk | One `Team_slots.Make` functor over an array, also used for the four move slots |
| `src/dune` didn't build every module | `(modules :standard)`, so Dune builds every module |
| Wrapper types in the search result, an unused `key` | `decision` is a plain record and `key` is gone. |
| Long `numerator`/`denominator` names | `num` and `den` |
| Gengar took no damage from Strength in the terminal demo | Correct, since Ghost is immune to Normal. The terminal demo now says so. |

We then applied the same ideas to code the comments didn't mention:

| Change | Why |
|---|---|
| `Battle`'s interface shrank from 46 to 34 functions. 12 internal helpers are hidden, and the steps the tests check one by one live in `Battle.For_testing`. | A smaller public interface, and any non-test use of an internal step stands out. |
| Stats are plain `int`s and optimizer scores are plain `float`s, not one-constructor wrappers. | The same reasoning as the search-result comment: no unwrapping just to read a number. |
| `Game.legal_actions` and `Game.legal_replacements` | The web layer no longer rebuilds a `Battle` from JSON just to ask what is legal. |
| The core library depends on `lwt.unix`, not Dream. | Only the web executable needs a web framework. |
| Item descriptions are generated from the catalog on the server. | The JavaScript no longer hard-codes item rules. |
| No partial pattern match in the search, and the remaining lookups document why they can't fail. | Fewer ways to crash, and the reasoning is written down. |
| Interfaces state their edge cases: `Utils.Fraction` is exact below 2³⁰, `Team_slots.Make` rejects a size below 1, and `NodeBudget 1` still gives a one-step answer. | Limits are documented, and tested where possible, instead of left to be discovered. |
| `pokelab.opam` is generated from `dune-project`, and `dune fmt` is clean. | One install command and a consistent style. |

* We also added the Hard AI, the QCheck properties, saves in JSON and the browser UI's art.

</details>

<details>
<summary><strong>Scope and limitations</strong></summary>

* **Rules.** [The design proposal](Design.md) describes the simplified mechanics, including accuracy, priority, speed ties, type immunities, six status conditions, Struggle and a 200-round limit. There are no critical hits, random damage rolls, abilities, held items, weather or evolution. Six species use custom Practice moves to fill gaps in their movesets.
* **Limits.** The AI estimates player behaviour and can be outplayed. There is one save slot, and a refresh loses unsaved turns. [Utils.Fraction](src/utils/fraction.mli) is exact while numerators and denominators stay below 2³⁰.

</details>

<details>
<summary><strong>Data and artwork credits</strong></summary>

* **Data.** [The catalog generator](data/build_full_catalog.py) uses the [PokéAPI CSV tables](https://github.com/PokeAPI/pokeapi/tree/master/data/v2/csv). See the [full catalog notes](data/full/README.md).
* **Artwork.** The layout is based on our Figma mockup. [Pokémon portraits and trainer sprites](web/public/art/README.md) come from the PokéAPI and Pokémon Showdown repositories. [Item art](web/public/art/items/README.md) includes PokéAPI icons and a custom Wake Tonic.

</details>

<details>
<summary><strong>AI usage</strong></summary>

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

</details>

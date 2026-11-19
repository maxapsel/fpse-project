# Pokélab Design Proposal by Max Apsel and Kadin Khalloufi

## 1. Project Overview

Pokélab is a browser-based Pokémon battle simulator with a team optimizer component built in OCaml. Users select a difficulty, assemble teams of six Pokémon and six items, and battle an AI opponent using battle rules that are slightly simplified from the actual game. Opponents can use preset trainer teams or custom teams as well. After the first team is selected, the optimizer can recommend three teams for the second side, with explanations based on offensive coverage, defensive weaknesses, and team composition. Users can also save and resume battles.

The project’s main algorithmic components are the opponent’s move selection and the team optimizer. AI difficulty ranges from random legal actions (Easy) to greedy evaluation (Medium) and bounded game-tree search (Hard). We will implement a reusable search library through an OCaml functor, separating the search algorithm from Pokémon-specific rules so it can support other games or decision problems. All components of the program: the battle rules, AI decisions, optimization, persistence, etc. will run in OCaml. The browser will display the game and collect user input.

## 2. Mock Use

[Figma Mock-Up Design](https://www.figma.com/design/OAAqZYNOS4J3CD5cQNKrt3/Untitled?node-id=0-1&t=6uvv4pDog89MdJEj-1https://www.figma.com/design/OAAqZYNOS4J3CD5cQNKrt3/Untitled?node-id=0-1&t=6uvv4pDog89MdJEj-1)

Write up: Users begin on the setup page, where they select a difficulty and choose whether to build their own team or the opponent’s team first. Each team consists of six Pokémon and six items. Opponents can be selected from preset trainers or assembled manually. Once the first team is confirmed, users can build the second team manually or use the optimizer, which recommends three teams with accompanying items and explanations of their strengths against the first team. For example, a user could choose Hard difficulty, select a preset trainer as their opponent, and use the optimizer to help assemble their own team before entering battle.

In the battle arena, users can view both active Pokémon, their HP and status conditions, their available moves, and a battle log. Each round, the user chooses to attack, switch Pokémon, or use an item, while the AI selects its own action according to the chosen difficulty. The application resolves the actions and updates the battle display. When a Pokémon faints, its team must send out an available replacement; the battle ends when one team has no Pokémon remaining. Users can save their progress and later resume the battle through the setup page’s Load game option.

## 3. Libraries and Demonstrated Use

We plan to use OCaml’s standard library for the battle mechanics, game-search algorithms, and team optimizer.

The non-standard libraries we are using are `Yojson`, `lwt`, and `Dream`. `Dream` will serve the browser interface and handle requests to the OCaml backend. `lwt` will support asynchronous web requests and file operations. `Yojson` will serialize saved games into JSON and parse them when loading a game. OUnit2 will provide tests for the battle rules, AI, optimizer, and persistence.

The demonstration of `Dream` being functional is found in [this file](./demo/dream/main.ml).

Running this test with `dune exec demo/dream/main.exe` yields:

![Dream screenshot](./demo/dream/dream_success.png)

## 4. MLI Files

- [Common identifiers and types](./src/types.mli)
- [Pokémon, moves, items, trainers, and type matchups](./src/catalog.mli)
- [Explicit random state for tests and loading game state](./src/rng.mli)
- [Validated starting teams](./src/team.mli)
- [Battle state and rules](./src/battle.mli)
- [Reusable expectimax library for opponent move optimization](./src/search.mli)
- [Difficulty policies and battle search adapter](./src/ai.mli)
- [Team and item selection recommendations](./src/optimizer.mli)
- [Game set-up flow](./src/setup.mli)
- [Playable session](./src/game.mli)
- [Persistent saved games](./src/save.mli)
- [Browser and API integration](./src/server.mli)

## 5. Implementation Plan

We will implement the project in the following stages, adding OUnit2 tests as each component is developed. Max will primarily lead battle mechanics and AI, while Kadin will primarily lead data preparation, the browser interface and server, persistence, and team optimization. We will review each other's work and share integration and testing responsibilities.

| Target date | Work and completion criteria | Proposed lead |
| --- | --- | --- |
| Nov. 20 | Implement catalog parsing, team validation, fixed movesets, trainer presets, and explicit random state. Validate the data format using a small representative dataset and add OUnit2 tests for valid and invalid inputs. | Max: domain modules; Kadin: data |
| Nov. 24 | Implement basic battle rounds: damage, type effectiveness, accuracy, PP, speed ordering, switching, fainting, and victory detection. Test individual rules and complete round resolution. | Max |
| Nov. 27 | Add all six status effects, healing, revival and PP items, forced replacements, and battle events. Test interactions between these features and the basic battle rules. | Max; Kadin reviews |
| Nov. 30 | Deliver an initial playable browser flow: new game, both team-selection orders, manual teams, trainer opponents, Easy AI, and the battle display. Implement JSON save/load, including restoration of random state, and test a saved battle's continuation. | Kadin: browser/server/persistence; Max: Easy AI and integration |
| Dec. 3 | Implement and test the reusable search functor, a second small example independent of Pokémon, the battle evaluation function, and Medium AI. Begin the Hard AI adapter and bounded search using the same library. | Max |
| Dec. 6 | Implement candidate-pool selection, beam-search recommendations, accompanying six-item bags, score explanations, and both optimization screens. Test pool restrictions, distinct team members, recommendation ordering, and invalid inputs. Continue expanding the validated dataset. | Kadin |
| Dec. 8 | Complete Hard AI integration, search limits, caching, and battle controls. Test AI legality and search-budget behavior. Finish data coverage for all 151 species and validate references to moves, items, and trainer teams. | Max: AI; Kadin: data and interface |
| Dec. 9 | Submit the code checkpoint. Ensure `dune build` and `dune test` pass, produce a coverage report, and document completed and incomplete features in the README. Clearly identify the reusable search library and its independent example. | Both |
| Dec. 12 | Run full integration checks across every setup path and complete battles at each difficulty. Test malformed requests, invalid saves, forced replacements, and optimizer edge cases. Measure AI and optimizer response times and adjust search limits as needed. | Both |
| Dec. 15 | Fix remaining defects, improve interface feedback, finalize installation and run instructions and opam dependencies, and verify the project builds and runs on both computers. Rehearse the demonstration and code walkthrough, including tests and coverage. | Both |
| Dec. 16 | Reach final readiness with a reproducible demonstration and final submission materials. Demonstrate the project on the selected course demo date; Dec. 16 is our readiness target, with the actual demo date to be confirmed. | Both |

## 6. Battle Rules and Simplifications

Pokélab uses the original 151 Pokémon species with a simplified set of battle rules. Each side has six distinct Pokémon and six consumable items; the same species may appear on opposing teams, and repeated item types are allowed. Each species has fixed battle statistics and four predefined moves with limited PP (power points). We will use one fixed ruleset throughout the application. The numerical choices identified below as proposed defaults may be refined during implementation.

### Setup and available actions

Users choose the difficulty and which team to assemble first. The opponent can use a preset trainer team or a custom team. Optimization is available only for the team selected second, using the first team as its fixed opponent. Users can restrict the candidate Pokémon and select from up to three recommended teams with accompanying items and explanations.

Battles have one active Pokémon per side. Each round, both sides select one action: use a move, switch to an unfainted teammate, or use an available item. The AI chooses using the battle state before the round and cannot inspect the player's submitted action. Easy chooses randomly among legal actions, Medium uses a greedy one-turn evaluation, and Hard uses bounded game-tree search. Difficulty changes the AI's decisions, not the battle rules.

### Round resolution and damage

Voluntary switches go first, followed by item uses, then moves last. Within the switch and item categories, actions are ordered by the acting Pokémon's effective speed (a stat they have). Moves are ordered by move priority and then effective speed. Equal speed ties within the same priority are resolved randomly (coin flip). An attack targets the opposing Pokémon that is active when the attack executes.

Moves use their listed accuracy and consume PP when executed, including when they miss. Damage depends on move power (how much dmg it creates), the appropriate physical or special attack and defense statistics, same type attack bonus, type effectiveness (ex: when a water type is battling a fire type), and applicable condition modifiers (status such as drowiness). Dual-type effectiveness multiplies the two type factors (when it goes against the two types its effective to). Our proposed default is to use level 50 when calculating damage, with no critical hits or random damage variation; this can change as we implement further. A Pokémon with no remaining PP can use Struggle, a fallback attack that does not require PP.

A fainted Pokémon cannot execute its queued move. After moves and end-of-round condition damage resolve, any side with a fainted active Pokémon must select an unfainted replacement. Forced replacements do not consume a round. A side loses when all six of its Pokémon have fainted. If both teams are eliminated in the same round, the battle is a draw. We also think there should a 200-round limit, after which an unfinished battle is a draw.

### Status conditions

A Pokémon can have at most one major status condition at a time. Burn and poison damage occur once at the end of each round for active, unfainted Pokémon. Both sides' residual damage is resolved before checking the outcome. Benched Pokémon retain their conditions, but take no residual damage and their condition timers pause.

| Condition | Effect |
| --- | --- |
| Burn | Loses one-sixteenth of maximum HP each round, rounded down with a minimum of one HP. |
| Poison | Loses one-eighth of maximum HP each round, rounded down with a minimum of one HP. |
| Freeze | Cannot execute a move while frozen. Before each move attempt, it has a proposed 20% chance to thaw and act normally. |
| Paralysis | Effective speed is reduced by 25%, and each move attempt has a 25% chance of being skipped. |
| Sleep | Skips its next one to three move attempts, with the duration chosen uniformly. Switching and item use do not reduce the remaining duration. |
| Drowsiness | Receives 1.33 times normal move damage. Its proposed effective speed is 75% of normal. |

Conditions do not prevent switching or item use. An attempt to apply a new major condition to an already affected Pokémon leaves its current condition unchanged.

### Items, saving, and excluded mechanics

Items can restore HP, cure a specified condition, revive a fainted Pokémon, or restore PP to a selected move. Each condition has an appropriate cure, including a dedicated drowsiness cure. HP recovery cannot exceed maximum HP or revive a fainted Pokémon; revival requires a revival item. PP recovery cannot exceed the move's maximum PP. Items with no applicable effect are rejected without being consumed, and successfully used items are removed from the available bag.

Users can save and resume a battle. Saves preserve both teams, active Pokémon, HP, PP, conditions and sleep counters, remaining items, difficulty, round number, battle phase, history, and random-generator state. Loading restores the existing battle directly and validates its contents against the fixed game rules and catalog.

We exclude evolution, abilities, held items, weather, terrain, breeding, and multiplayer. The browser presents the battle and collects input; the OCaml backend determines legal actions and resolves all game rules.

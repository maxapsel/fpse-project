# Pokélab Design Proposal

## 1. Project Overview

Pokélab is a browser-based Pokémon battle simulator with a team optimizer component built in OCaml. Users select a difficulty, assemble teams of six Pokémon and six items, and battle an AI opponent using battle rules that are slightly simplified from the actual game. Opponents can use preset trainer teams or custom teams as well. After the first team is selected, the optimizer can recommend three teams for the second side, with explanations based on offensive coverage, defensive weaknesses, and team composition. Users can also save and resume battles.

The project’s main algorithmic components are the opponent’s move selection and the team optimizer. AI difficulty ranges from random legal actions (Easy) to greedy evaluation (Medium) and bounded game-tree search (Hard). We will implement a reusable search library through an OCaml functor, separating the search algorithm from Pokémon-specific rules so it can support other games or decision problems. All components of the program: the battle rules, AI decisions, optimization, persistence, etc. will run in OCaml. The browser will display the game and collect user input.

## 2. Mock Use

[Figma Mock-Up Design](https://www.figma.com/design/OAAqZYNOS4J3CD5cQNKrt3/Untitled?node-id=0-1&t=HMMfa8oRlj9pGIIO-1)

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

## 6. Additional Information

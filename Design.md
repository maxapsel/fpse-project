# Pokélab Design Proposal

## 1. Project Overview

## 2. Mock Use

[Figma Mock-Up Design](https://www.figma.com/design/OAAqZYNOS4J3CD5cQNKrt3/Untitled?node-id=0-1&t=HMMfa8oRlj9pGIIO-1)

## 3. Libraries and Demonstrated Use

The non-standard libraries we are using are `Yojson`, `lwt`, and `Dream`.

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

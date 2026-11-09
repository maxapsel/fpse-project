# Pokemon Battle Simulator

## Game Flow

1. New game or Load game (skips to step 4)

2. Choose difficulty

3. Select whether to choose your Pokemon or your opponent first (select six items as well)

    > If opponent -> choose trainer or custom opponent, then choose your own six (can optimize)

    > If self -> choose your six Pokemon, then select opponent trainer or custom opponent (can optimize)

    (Optimizer allows user to select subset to optimize on)

4. Battle

## Game Objects

- Pokemon (six per team)
    > All of Gen 1
- Items (six per team)
    > HP Recovery

    > Status Healing (5 types of status healing items)

    > Fainting & PP Healers

## Battle Complexities

- Status effects (applied on each opponent's turn until healed)
    > Burn: deals 1/16 of max HP

    > Freeze: prevents Pokemon from using any move (chance of thawing out on each turn)

    > Paralysis: 25% speed reduction, 25% chance of getting turn skipped

    > Poison: deals 1/8 of max HP (could add "badly poisoned" status)

    > Sleep: that Pokemon can't attack for 1-3 turns

    > Drowsy: makes Pokemon take 1.33x more damage and move slower

## Potential Added Complexities

- Evolution

## Optimation

- For your team or against your team
    > Top 3 recommendations with explanations, 
    
    > Includes accompanying items

    > optimization should only be for the team that chooses second not first


## Difficulty levels tied to algorithms:

- Easy: random legal move.
- Medium: greedy one-turn evaluation.
- Hard: depth-limited minimax or expectimax with heuristics.

## Figma Mockup

- https://www.figma.com/design/OAAqZYNOS4J3CD5cQNKrt3/Untitled?node-id=0-1&t=HMMfa8oRlj9pGIIO-1


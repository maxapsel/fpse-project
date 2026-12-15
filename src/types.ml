type side = Player | Opponent
type difficulty = Easy | Medium | Hard
type round_number = RoundNumber of int

type element =
  | Normal
  | Fire
  | Water
  | Electric
  | Grass
  | Ice
  | Fighting
  | Poison
  | Ground
  | Flying
  | Psychic
  | Bug
  | Rock
  | Ghost
  | Dragon

type elemental_typing = Mono of element | Dual of element * element

type 'sleep status =
  | Burn
  | Freeze
  | Paralysis
  | Poisoned
  | Sleep of 'sleep
  | Drowsiness

type ailment = unit status
type sleep_turns = Sleep1 | Sleep2 | Sleep3

let ailment_of_status : 'sleep status -> ailment = function
  | Burn -> Burn
  | Freeze -> Freeze
  | Paralysis -> Paralysis
  | Poisoned -> Poisoned
  | Sleep _ -> Sleep ()
  | Drowsiness -> Drowsiness

type species_id = SpeciesID of int
type move_id = MoveID of string
type item_id = ItemID of string
type trainer_id = TrainerID of string

type move_slot = MoveSlot1 | MoveSlot2 | MoveSlot3 | MoveSlot4

type 'a move_slots = { move1 : 'a; move2 : 'a; move3 : 'a; move4 : 'a }

let move_at (moves : 'a move_slots) ~(slot : move_slot) : 'a =
  match slot with
  | MoveSlot1 -> moves.move1
  | MoveSlot2 -> moves.move2
  | MoveSlot3 -> moves.move3
  | MoveSlot4 -> moves.move4

type hp = HP of int
type pp = PP of int
type attack = Attack of int
type defense = Defense of int
type sp_attack = SpAttack of int
type sp_defense = SpDefense of int
type speed = Speed of int

type stats = {
  hp : hp;
  attack : attack;
  defense : defense;
  sp_attack : sp_attack;
  sp_defense : sp_defense;
  speed : speed;
}

type 'a weighted_outcome = { outcome : 'a; probability : float }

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

type team_slot =
  | TeamSlot1
  | TeamSlot2
  | TeamSlot3
  | TeamSlot4
  | TeamSlot5
  | TeamSlot6

type bag_slot =
  | BagSlot1
  | BagSlot2
  | BagSlot3
  | BagSlot4
  | BagSlot5
  | BagSlot6

type move_slot = MoveSlot1 | MoveSlot2 | MoveSlot3 | MoveSlot4

type 'a team_slots = {
  member1 : 'a;
  member2 : 'a;
  member3 : 'a;
  member4 : 'a;
  member5 : 'a;
  member6 : 'a;
}

type 'a bag_slots = {
  item1 : 'a;
  item2 : 'a;
  item3 : 'a;
  item4 : 'a;
  item5 : 'a;
  item6 : 'a;
}

type 'a move_slots = { move1 : 'a; move2 : 'a; move3 : 'a; move4 : 'a }

let team_at (team : 'a team_slots) ~(slot : team_slot) : 'a =
  match slot with
  | TeamSlot1 -> team.member1
  | TeamSlot2 -> team.member2
  | TeamSlot3 -> team.member3
  | TeamSlot4 -> team.member4
  | TeamSlot5 -> team.member5
  | TeamSlot6 -> team.member6

let bag_at (bag : 'a bag_slots) ~(slot : bag_slot) : 'a =
  match slot with
  | BagSlot1 -> bag.item1
  | BagSlot2 -> bag.item2
  | BagSlot3 -> bag.item3
  | BagSlot4 -> bag.item4
  | BagSlot5 -> bag.item5
  | BagSlot6 -> bag.item6

let move_at (moves : 'a move_slots) ~(slot : move_slot) : 'a =
  match slot with
  | MoveSlot1 -> moves.move1
  | MoveSlot2 -> moves.move2
  | MoveSlot3 -> moves.move3
  | MoveSlot4 -> moves.move4

type pokemon_ref = { side : side; slot : team_slot }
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

(** Common identifiers and types. *)

type side = Player | Opponent  (** The side of the battle. *)
type difficulty = Easy | Medium | Hard  (** The difficulty of the game. *)
type round_number = RoundNumber of int  (** The current round number. *)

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
  | Dragon  (** The element types in the game. *)

type elemental_typing =
  | Mono of element
  | Dual of element * element
      (** A Pokémon has either a single or dual elemental typing. *)

type 'sleep status =
  | Burn
  | Freeze
  | Paralysis
  | Poisoned
  | Sleep of 'sleep
  | Drowsiness
      (** The status effects that can affect a Pokémon. Only sleep carries extra
          data, and what it carries depends on where the status is used: see
          {!ailment} and [Battle.condition]. *)

type ailment = unit status
(** A status as the catalog names it, in a move's effect or a cure item: sleep
    has no length yet ([Sleep ()]). *)

type sleep_turns =
  | Sleep1
  | Sleep2
  | Sleep3  (** The number of turns a sleeping Pokémon has left to sleep. *)

val ailment_of_status : 'sleep status -> ailment
(** Forget how long a Pokémon will sleep, keeping which status it has. *)

type species_id = SpeciesID of int
type move_id = MoveID of string
type item_id = ItemID of string
type trainer_id = TrainerID of string

type move_slot =
  | MoveSlot1
  | MoveSlot2
  | MoveSlot3
  | MoveSlot4  (** The four slots in a Pokémon's move set. *)

type 'a move_slots = { move1 : 'a; move2 : 'a; move3 : 'a; move4 : 'a }
(** A record of four slots for the four moves in a Pokémon's move set. *)

val move_at : 'a move_slots -> slot:move_slot -> 'a
(** Read a value from a move slot. *)

type hp = HP of int  (** The current HP of a Pokémon. *)
type pp = PP of int  (** The PP of a move. *)
type attack = Attack of int  (** The attack stat of a Pokémon. *)
type defense = Defense of int  (** The defense stat of a Pokémon. *)
type sp_attack = SpAttack of int  (** The special attack stat of a Pokémon. *)

type sp_defense =
  | SpDefense of int  (** The special defense stat of a Pokémon. *)

type speed = Speed of int  (** The speed stat of a Pokémon. *)

type stats = {
  hp : hp;
  attack : attack;
  defense : defense;
  sp_attack : sp_attack;
  sp_defense : sp_defense;
  speed : speed;
}
(** Battle-ready statistics. *)

type 'a weighted_outcome = { outcome : 'a; probability : float }
(** A weighted outcome of a probabilistic event. *)

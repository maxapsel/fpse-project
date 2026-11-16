(** Common identifiers and types. *)

type side = Player | Opponent
type difficulty = Easy | Medium | Hard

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

type ailment = Burn | Freeze | Paralysis | Poisoned | Sleep | Drowsiness
type category = Physical | Special | Status

(** Species IDs correspond to the original 151 Pokémon. Other IDs are stable
    identifiers in the bundled catalog. *)

type species_id = int
type move_id = string
type item_id = string
type trainer_id = string

(** Battle-ready statistics. *)

type stats = {
  hp : int;
  attack : int;
  defense : int;
  sp_attack : int;
  sp_defense : int;
  speed : int;
}

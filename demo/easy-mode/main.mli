open Pokelab

val pokemon_name : Battle.t -> Battle.combatant -> string
(** Return the Pokémon's species name from the battle catalog. *)

val describe_condition : Battle.condition -> string
(** Format a condition, including how many move attempts remain during sleep. *)

val item_name : Catalog.t -> Types.item_id -> string
(** Return the name of an item whose ID exists in the catalog. *)

val bag_slot_number : Team.Bag.slot -> int
(** Return the bag slot's display number, from 1 to [Team.Bag.size]. *)

val describe_item_target :
  Battle.t -> Battle.team_view -> Battle.item_target -> string
(** Format a Pokémon target or a move on the given team. *)

val describe_pokemon_ref : Battle.t -> Battle.pokemon_ref -> string
(** Format the referenced Pokémon's side and species name. *)

val describe_skip : Battle.skip_reason -> string
(** Format the reason a Pokémon skipped its action. *)

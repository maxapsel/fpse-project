type t
(** Immutable battle state, including its catalog and rules. *)

type outcome = Winner of Types.side | Draw

type phase =
  | Choosing_actions
  | Replacing of Types.side list
  | Finished of outcome

type condition = { ailment : Types.ailment; turns_left : int option }
(** Sleep uses a positive remaining-turn count. Other ailments have
    [turns_left = None]. *)

type combatant = {
  species : Types.species_id;
  hp : int;
  max_hp : int;
  condition : condition option;
  moves : (Types.move_id * int) list;
}

type team_view = {
  members : combatant list;
  active : int;
  bag : Types.item_id option list;
}

type view = {
  round : int;
  player : team_view;
  opponent : team_view;
  phase : phase;
}
(** Consumed bag slots become [None], preserving slot identities. *)

type action =
  | Move of int
  | Switch of int
  | Use_item of { bag_slot : int; target_slot : int; move_slot : int option }
  | Struggle

(** Structured events used for the battle log and animations.
    [Hp_changed (side, slot, hp)] records the resulting HP. *)
type event =
  | Move_used of Types.side * Types.move_id
  | Missed of Types.side
  | Hp_changed of Types.side * int * int
  | Condition_changed of Types.side * int * condition option
  | Switched of Types.side * int
  | Item_used of Types.side * Types.item_id
  | Skipped of Types.side * string
  | Fainted of Types.side * int
  | Ended of outcome

val rules_version : string

val create : Catalog.t -> player:Team.t -> opponent:Team.t -> t
(** Create a battle with full HP and PP. Both teams must have been validated
    against this catalog. *)

val view : t -> view
(** Return an immutable description suitable for display. *)

val legal_actions : t -> Types.side -> action list
(** Return actions legal in the current phase. During replacement, only required
    switches are returned. Finished battles have no legal actions. *)

val round_outcomes :
  t ->
  player:action ->
  opponent:action ->
  ((float * (t * event list)) Seq.t, string) result
(** Resolve a pair of actions as a finite probability distribution. Includes
    action order, accuracy, status checks, move effects, item consumption,
    residual damage, fainting, and phase changes.

    Probabilities are nonnegative and sum to one. The sequence is lazy and
    replayable; no random sampling occurs. Invalid actions or phases produce an
    error. *)

val replace :
  t -> side:Types.side -> slot:int -> (t * event list, string) result
(** Replace a fainted active Pokémon when required. This does not consume a
    round or trigger another attack. *)

val to_json : t -> Yojson.Basic.t
(** Preserve the complete battle state, including HP, PP, conditions, bags,
    phase, and round number. *)

val of_json : Catalog.t -> Yojson.Basic.t -> (t, string list) result
(** Deserialize a battle from JSON, validating the data against the catalog. *)

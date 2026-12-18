type t
(** Immutable battle state, including its catalog and rules. *)

type condition = Types.sleep_turns Types.status option
(** A Pokémon's current condition: [None] when healthy, otherwise its status.
    This reuses {!Types.status}; while asleep it carries the turns left. *)

type move_state = { move_id : Types.move_id; remaining_pp : Types.pp }
(** A move in a Pokémon's move set and the PP it has left. *)

type combatant = {
  species_id : Types.species_id;
  current_hp : Types.hp;
  maximum_hp : Types.hp;
  condition : condition;
  moves : move_state Types.Moves.t;
}
(** A combatant in the battle, representing a single Pokémon. *)

type bag_entry =
  | Available of Types.item_id
  | Used of Types.item_id
      (** A single entry in a team's item bag, either available for use or
          already used. *)

type team_view = {
  members : combatant Team.Roster.t;
  active_pokemon : Team.Roster.slot;
  bag : bag_entry Team.Bag.t;
}
(** A view of a team in the battle, including its members, active Pokémon, and
    item bag. *)

type required_replacements =
  | Player_replacement
  | Opponent_replacement
  | Both_replacements  (** The types of replacements required in the battle. *)

type draw_reason =
  | Both_teams_fainted
  | Round_limit_reached  (** The reason for a draw in the battle. *)

type outcome =
  | Winner of Types.side
  | Draw of draw_reason  (** The outcome of the battle. *)

type phase =
  | Choosing_actions
  | Replacing of required_replacements
  | Finished of outcome  (** The current phase of the battle. *)

type battle_view = {
  round_number : Types.round_number;
  player_team : team_view;
  opponent_team : team_view;
  phase : phase;
}
(** A view of the current state of the battle. *)

type item_target =
  | Pokemon_target of Team.Roster.slot
  | Move_target of {
      pokemon_slot : Team.Roster.slot;
      move_slot : Types.Moves.slot;
    }  (** The target of an item use. *)

type action =
  | Use_move of Types.Moves.slot
  | Switch_to of Team.Roster.slot
  | Use_item of { bag_slot : Team.Bag.slot; target : item_target }
  | Use_struggle  (** The possible actions a player can take in the battle. *)

type used_move =
  | Catalog_move of Types.move_id
  | Struggle_move  (** The type of a move that has been used in the battle. *)

type skip_reason =
  | Frozen_solid
  | Fully_paralyzed
  | Fast_asleep
  | User_fainted  (** The reason an action is skipped in the battle. *)

type pokemon_ref = { side : Types.side; slot : Team.Roster.slot }
(** A reference to a specific Pokémon in the battle. *)

type event =
  | Move_used of { user : pokemon_ref; move : used_move }
  | Move_missed of { user : pokemon_ref; move : used_move }
  | HP_changed of { pokemon : pokemon_ref; new_hp : Types.hp }
  | Condition_changed of { pokemon : pokemon_ref; new_condition : condition }
  | Pokemon_switched of {
      side : Types.side;
      from_slot : Team.Roster.slot;
      to_slot : Team.Roster.slot;
    }
  | Item_used of {
      user_side : Types.side;
      bag_slot : Team.Bag.slot;
      item : Types.item_id;
      target : item_target;
    }
  | Action_skipped of { pokemon : pokemon_ref; reason : skip_reason }
  | Pokemon_fainted of pokemon_ref
  | Battle_ended of outcome  (** The events that can occur in the battle. *)

type round_actions = { player_action : action; opponent_action : action }
(** The actions taken by both players in a single round. *)

type resolution = { resulting_battle : t; events : event list }
(** The result of a round of the battle. *)

type action_error =
  | Wrong_phase of { actual_phase : phase }
  | Illegal_action of { side : Types.side; attempted : action }
  | Illegal_replacement of { side : Types.side; slot : Team.Roster.slot }
      (** The possible errors that can occur when attempting an action in the
          battle. *)

val create : Catalog.t -> player:Team.t -> opponent:Team.t -> t
(** Create a new battle with the given catalog and teams. *)

val view : t -> battle_view
(** Return a view of the current state of the battle. *)

val other_side : Types.side -> Types.side
(** Return the opposite side of the given side. *)

val team_for : t -> Types.side -> team_view
(** Return the view of the team for the given side. *)

val with_team : t -> Types.side -> team_view -> t
(** Return a new battle state with the team for the given side replaced by the
    provided team view. *)

val active : team_view -> combatant
(** Return the active Pokémon for the given team view. *)

val with_member : team_view -> Team.Roster.slot -> combatant -> team_view
(** Replace the Pokémon in the given team slot. *)

val update_active : t -> Types.side -> (combatant -> combatant) -> t
(** Return a new battle state with the active Pokémon for the given side updated
    by the provided function. *)

val fainted : combatant -> bool
(** Return true if the given combatant has fainted (its current HP is 0). *)

val bench : team_view -> Team.Roster.slot list
(** Return the list of bench slots for the given team view, in stable order. *)

val catalog_move : t -> combatant -> Types.Moves.slot -> Catalog.move
(** Look up the catalog move for the given combatant and move slot. *)

val with_pp : combatant -> Types.Moves.slot -> Types.pp -> combatant
(** Set the remaining PP in the given move slot. *)

val ailment_of_condition : condition -> Types.ailment option
(** Return the ailment associated with the condition, if any. *)

val hp_fraction : Types.hp -> Utils.Fraction.t -> int
(** Multiply a nonnegative HP value by a valid HP fraction and round down. *)

val restore_hp : combatant -> int -> combatant option
(** Restore HP up to the maximum. Return [None] if the Pokémon is fainted or its
    HP would stay the same. *)

val available_item : t -> team_view -> Team.Bag.slot -> Catalog.item option
(** Look up the item in the given bag slot if it is available. *)

val item_update :
  t ->
  team_view ->
  Catalog.item_effect ->
  item_target ->
  (Team.Roster.slot * combatant) option
(** Return the affected slot and updated Pokémon if the item would have an
    effect. *)

val legal_items : t -> team_view -> action list
(** List the available item actions with applicable targets on the team. *)

val legal_actions : t -> side:Types.side -> action list
(** Return legal actions in stable order, or [] when that side owes no such
    action. *)

val legal_replacements : t -> side:Types.side -> Team.Roster.slot list
(** Return legal replacement slots in stable order, or [] when that side owes no
    such replacement. *)

val switch : t -> Types.side -> Team.Roster.slot -> t * event list
(** Perform a switch action for the given side, replacing the active Pokémon
    with the one in the specified slot. *)

val pokemon_ref : t -> Types.side -> pokemon_ref
(** Return a reference to the active Pokémon for the given side. *)

val species_of : t -> combatant -> Catalog.species
(** Look up the catalog species for the given combatant. *)

type action_category = Move | Item | Switch

type order_key = {
  category : action_category;
  priority : Catalog.priority;
  speed : Types.speed * int;
      (** Whole effective speed and the number of remaining quarters (0 to 3).
      *)
}

val order_key : t -> Types.side -> action -> order_key
(** Return the key used to order actions by category, move priority, and exact
    effective speed. *)

val spend_pp : combatant -> Types.Moves.slot -> combatant
(** Return new combatant with the PP of the given move slot decremented by 1. *)

val damage :
  Catalog.species ->
  Catalog.species ->
  damage_class:Catalog.damage_class ->
  power:int ->
  element:Types.element option ->
  float
(** Damage an attacker's move does to a defender:
    [floor (22 * power * attack / defense / 50) + 2], times 1.5 for a move that
    shares the attacker's type and times the type effectiveness, rounded down
    and at least 1. Uses the physical or special stats by [damage_class].
    Returns [0.] against an immune type. [element = None] is a typeless move
    (Struggle): no type bonus and neutral effectiveness. *)

val change_active_hp : t -> Types.side -> Types.hp -> t * event list
(** Set the active Pokémon's HP and emit a fainting event if the new HP is zero.
*)

val change_condition : t -> Types.side -> condition -> t * event list
(** Set the active Pokémon's condition and return its condition change event. *)

val hit :
  t ->
  Types.side ->
  damage_class:Catalog.damage_class ->
  power:int ->
  element:Types.element option ->
  t * event list
(** Apply damage to the active Pokémon on the given side. *)

val weighted : float -> 'a -> 'a Types.weighted_outcome
(** Create a weighted outcome from a probability and a value. *)

val continue_outcomes :
  ('state * 'event list) Types.weighted_outcome list ->
  ('state -> ('next * 'event list) Types.weighted_outcome list) ->
  ('next * 'event list) Types.weighted_outcome list
(** Chain weighted outcomes, multiplying probabilities and appending events in
    order. *)

val inflicted_conditions :
  Types.ailment -> condition Types.weighted_outcome list
(** Return the possible conditions for an ailment, including sleep durations. *)

val apply_move_effect :
  t ->
  Types.side ->
  Catalog.move_effect ->
  (t * event list) Types.weighted_outcome list
(** Resolve one move effect after a hit. *)

val attempt_move :
  t ->
  Types.side ->
  (t -> (t * event list) Types.weighted_outcome list) ->
  (t * event list) Types.weighted_outcome list
(** Apply condition checks before calling the supplied move executor. *)

val use_move :
  t ->
  Types.side ->
  Types.Moves.slot ->
  (t * event list) Types.weighted_outcome list
(** Execute a catalog move with remaining PP after condition checks. *)

val use_item : t -> Types.side -> Team.Bag.slot -> item_target -> t * event list
(** Apply and consume an available item. Return the original battle and no
    events if the item is unavailable or has no applicable effect. *)

val execute :
  t -> Types.side -> action -> (t * event list) Types.weighted_outcome list
(** Execute one side's action and return its possible outcomes. A fainted user
    skips its action. *)

val replacement_phase : t -> phase
(** Return the phase after a faint: which sides owe a replacement, or
    [Choosing_actions] if neither does. *)

val residual_damage : t -> Types.side -> t * event list
(** Apply end-of-round burn or poison damage to the active Pokémon if it has HP.
*)

val finish_round : t -> event list -> resolution
(** Finish a round: apply burn and poison damage, then end the battle (a win, a
    draw when both teams are out, or a draw at round 200), ask for replacements,
    or start the next round. The round number only advances when the battle goes
    on. *)

val round_outcomes :
  t ->
  round_actions ->
  (resolution Types.weighted_outcome list, action_error) result
(** Compute the possible outcomes of a round of the battle, given the actions
    taken by both players. *)

val replace :
  t ->
  side:Types.side ->
  replacement_slot:Team.Roster.slot ->
  (resolution, action_error) result
(** Perform a replacement action for the given side, replacing the active
    Pokémon with the one in the specified slot. *)

val to_json : t -> Yojson.Safe.t
(** Convert the battle state to a JSON value. *)

val of_json : Catalog.t -> Yojson.Safe.t -> t option
(** Convert a JSON value back to a battle state, returning [None] if the JSON is
    invalid or references unknown species or items. *)

val event_to_json : event -> Yojson.Safe.t
(** Encode one event in a game's history. *)

val event_of_json : t -> Yojson.Safe.t -> event option
(** Decode a saved event, checking its references against the battle. *)

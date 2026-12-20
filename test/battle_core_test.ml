(* Battle rules that the item and status suites do not reach: HP fractions,
   team slots, Struggle, action order, move effects, accuracy, round errors,
   replacements, and how a battle ends. *)

open Pokelab
open Types
open OUnit2
open Fixtures

let player_lead : Battle.pokemon_ref =
  { side = Player; slot = Team.Roster.first }

let species id = Option.get (Catalog.species catalog (SpeciesID id))
let string_of_hp_list = string_of_list string_of_int

(* HP fractions, including values large enough to overflow hp * numerator. *)

let hp_fraction_cases =
  [
    (140, 1, 2, 70);
    (7, 1, 2, 3);
    (0, 1, 2, 0);
    (95, 1, 1, 95);
    (max_int, 1, 1, max_int);
    (max_int, 2, 3, 3074457345618258602);
    (max_int, 3, 4, 3458764513820540927);
  ]

let hp_fraction_tests =
  List.map
    (fun (hp, numerator, denominator, expected) ->
      Printf.sprintf "hp_fraction %d * %d/%d" hp numerator denominator
      >:: fun _ ->
      assert_equal ~printer:string_of_int expected
        (Battle.hp_fraction (HP hp) (fraction numerator denominator)))
    hp_fraction_cases

(* Team slots *)

let assert_team_slot expected actual =
  assert_equal ~cmp:Team.Roster.equal_slot ~printer:string_of_team_slot expected
    actual

(* Replacing one member changes that slot and no other. *)
let with_member_tests =
  List.map
    (fun slot ->
      "with_member " ^ string_of_team_slot slot >:: fun _ ->
      let team = Battle.team_for (battle 25 9) Player in
      let hurt =
        { (Team.Roster.get team.members ~slot) with current_hp = HP 1 }
      in
      let updated = Battle.For_testing.with_member team slot hurt in
      let hps team =
        Team.Roster.to_list team.Battle.members |> List.map hp_of
      in
      let expected =
        List.map2
          (fun other hp -> if Team.Roster.equal_slot other slot then 1 else hp)
          Team.Roster.all (hps team)
      in
      assert_equal ~printer:string_of_hp_list expected (hps updated))
    Team.Roster.all

let test_bench_skips_active_and_fainted _ =
  let battle = battle 25 9 in
  let team = Battle.team_for battle Player in
  let slot = team_slot 3 in
  let fainted =
    { (Team.Roster.get team.members ~slot) with current_hp = HP 0 }
  in
  let team = Battle.For_testing.with_member team slot fainted in
  assert_equal
    ~printer:(string_of_list string_of_team_slot)
    (List.map team_slot [ 2; 4; 5; 6 ])
    (Battle.For_testing.bench team)

(* Struggle *)

let out_of_pp battle side =
  Battle.For_testing.update_active battle side (fun pokemon ->
      List.fold_left
        (fun pokemon slot -> Battle.For_testing.with_pp pokemon slot (PP 0))
        pokemon Moves.all)

let test_struggle_is_the_only_move _ =
  let actions =
    Battle.legal_actions (out_of_pp (battle 25 9) Player) ~side:Player
  in
  let moves =
    List.filter
      (function Battle.Use_move _ | Use_struggle -> true | _ -> false)
      actions
  in
  assert_equal
    ~printer:(string_of_list string_of_action)
    [ Battle.Use_struggle ] moves

let test_struggle_hits _ =
  let battle = out_of_pp (battle 25 9) Player in
  match Battle.For_testing.execute battle Player Use_struggle with
  | [
   { outcome = after, Move_used { move = Struggle_move; _ } :: _; probability };
  ] ->
      assert_equal ~printer:string_of_float 1. probability;
      assert_bool "Struggle damages the foe"
        (hp_of (active_on after Opponent) < hp_of (active_on battle Opponent))
  | _ -> assert_failure "expected one certain Struggle outcome"

(* Struggle has no type, so it hits a Ghost that a Normal move cannot. *)
let test_typeless_damage _ =
  let damage element =
    Battle.damage ~attacker:(species 143) ~defender:(species 94)
      ~damage_class:Physical ~power:50 ~element
  in
  assert_bool "typeless damage hits a Ghost" (damage None > 0.);
  assert_equal ~printer:string_of_float 0. (damage (Some Normal))

(* Executing actions *)

let test_fainted_user_skips _ =
  let battle = set_hp 0 (battle 25 9) Player in
  match Battle.For_testing.execute battle Player (Use_move (move_slot 1)) with
  | [
   { outcome = _, [ Action_skipped { pokemon; reason = User_fainted } ]; _ };
  ] ->
      assert_equal player_lead pokemon
  | _ -> assert_failure "expected the fainted user to skip"

let test_switch _ =
  match
    Battle.For_testing.execute (battle 25 9) Player (Switch_to (team_slot 3))
  with
  | [ { outcome = after, [ Pokemon_switched { from_slot; to_slot; _ } ]; _ } ]
    ->
      assert_team_slot Team.Roster.first from_slot;
      assert_team_slot (team_slot 3) to_slot;
      assert_team_slot (team_slot 3)
        (Battle.team_for after Player).active_pokemon
  | _ -> assert_failure "expected one switch"

(* Action order: switches before items before moves, then priority. *)
let test_order_keys _ =
  let battle = battle 25 9 in
  let key action = Battle.For_testing.order_key battle Player action in
  let first a b = compare (key a) (key b) > 0 in
  let potion =
    Battle.Use_item
      { bag_slot = Team.Bag.first; target = Pokemon_target Team.Roster.first }
  in
  assert_bool "switch before move"
    (first (Switch_to (team_slot 2)) (Use_move (move_slot 1)));
  assert_bool "switch before item" (first (Switch_to (team_slot 2)) potion);
  assert_bool "item before move" (first potion (Use_move (move_slot 1)));
  assert_bool "Quick Attack before Thunderbolt"
    (first (Use_move (move_slot 3)) (Use_move (move_slot 1)));
  assert_equal (key (Use_move (move_slot 1))) (key Use_struggle)

(* Move effects *)

let inflicted_cases : (ailment * Battle.condition) list =
  [
    (Burn, Some Burn);
    (Freeze, Some Freeze);
    (Paralysis, Some Paralysis);
    (Poisoned, Some Poisoned);
    (Drowsiness, Some Drowsiness);
  ]

let inflicted_tests =
  List.map
    (fun (ailment, condition) ->
      "inflict " ^ string_of_condition condition >:: fun _ ->
      match Battle.For_testing.inflicted_conditions ailment with
      | [ { outcome; probability } ] ->
          assert_equal ~printer:string_of_condition condition outcome;
          assert_equal ~printer:string_of_float 1. probability
      | _ -> assert_failure "expected one condition")
    inflicted_cases

let test_inflicted_sleep _ =
  let outcomes = Battle.For_testing.inflicted_conditions (Sleep ()) in
  assert_equal
    ~printer:(string_of_list string_of_condition)
    [ Some (Sleep Sleep1); Some (Sleep Sleep2); Some (Sleep Sleep3) ]
    (List.map (fun { outcome; _ } -> outcome) outcomes);
  assert_bool "sleep lengths are equally likely"
    (close 1. (total_probability outcomes))

let heal_half =
  Catalog.Heal { target = User; fraction_of_max_hp = fraction 1 2 }

(* Pikachu has 95 HP; half of that, rounded down, is 47. *)
let test_heal _ =
  let battle = set_hp 10 (battle 25 9) Player in
  match Battle.For_testing.apply_move_effect battle Player heal_half with
  | [
   { outcome = after, [ HP_changed { new_hp = HP 57; _ } ]; probability = 1. };
  ] ->
      assert_equal ~printer:string_of_int 57 (hp_of (active_on after Player))
  | _ -> assert_failure "expected one heal to 57 HP"

let test_heal_at_full_hp _ =
  match Battle.For_testing.apply_move_effect (battle 25 9) Player heal_half with
  | [ { outcome = _, []; probability = 1. } ] -> ()
  | _ -> assert_failure "healing at full HP should change nothing"

let paralyze chance =
  Catalog.Inflict { target = Foe; ailment = Paralysis; chance }

(* Cases where an Inflict effect must leave the battle unchanged. *)
let no_effect_cases =
  [
    ("zero chance", Fun.id, paralyze 0.);
    ( "foe already has a condition",
      (fun b -> set_condition (Some Burn) b Opponent),
      paralyze 1. );
    ("foe fainted", (fun b -> set_hp 0 b Opponent), paralyze 1.);
  ]

let no_effect_tests =
  List.map
    (fun (name, prepare, effect_) ->
      name >:: fun _ ->
      match
        Battle.For_testing.apply_move_effect
          (prepare (battle 25 9))
          Player effect_
      with
      | [ { outcome = _, []; probability = 1. } ] -> ()
      | _ -> assert_failure "expected no change")
    no_effect_cases

let test_partial_chance _ =
  let outcomes =
    Battle.For_testing.apply_move_effect (battle 25 9) Player (paralyze 0.3)
  in
  assert_equal
    ~printer:(string_of_list string_of_condition)
    [ Some Paralysis; None ]
    (List.map
       (fun { outcome = after, _; _ } -> (active_on after Opponent).condition)
       outcomes);
  assert_equal
    ~printer:(string_of_list string_of_float)
    [ 0.3; 0.7 ]
    (List.map
       (fun { probability; _ } -> Float.round (probability *. 10.) /. 10.)
       outcomes)

(* Accuracy. The starter moves all have a number, so these use a catalog where
   Tackle always hits and Strength never does (Blastoise knows both). *)

let accuracy_catalog =
  lazy
    (let moves =
       starter "moves"
       |> replace_once ~old:"tackle,Tackle,normal,physical,40,1,"
            ~by:"tackle,Tackle,normal,physical,40,,"
       |> replace_once ~old:"strength,Strength,normal,physical,80,1,"
            ~by:"strength,Strength,normal,physical,80,0,"
     in
     catalog_with ~replacing:[ ("moves", moves) ])

let test_always_hits _ =
  let battle = battle ~catalog:(Lazy.force accuracy_catalog) 9 25 in
  match Battle.For_testing.use_move battle Player (move_slot 3) with
  | [ { outcome = _, Move_used _ :: _; probability = 1. } ] -> ()
  | _ -> assert_failure "Tackle should hit with certainty"

let test_never_hits _ =
  let battle = battle ~catalog:(Lazy.force accuracy_catalog) 9 25 in
  match Battle.For_testing.use_move battle Player (move_slot 4) with
  | [ { outcome = _, [ Move_missed _ ]; probability = 1. } ] -> ()
  | _ -> assert_failure "Strength should miss with certainty"

(* An item with nothing to do is not used up. *)
let test_useless_item _ =
  let battle = battle 25 9 in
  let after, events =
    Battle.For_testing.use_item battle Player Team.Bag.first
      (Pokemon_target Team.Roster.first)
  in
  assert_equal ~printer:string_of_int 0 (List.length events);
  assert_bool "the battle is unchanged" (Battle.view after = Battle.view battle)

(* Rounds *)

let round battle player_action opponent_action =
  Battle.round_outcomes battle { player_action; opponent_action }

let rejected_side = function
  | Error (Battle.Illegal_action { side; _ }) -> Some side
  | _ -> None

let test_illegal_player_action _ =
  assert_equal
    ~printer:(string_of_option string_of_side)
    (Some Player)
    (rejected_side
       (round (battle 25 9) (Switch_to Team.Roster.first)
          (Use_move (move_slot 1))))

let test_illegal_opponent_action _ =
  assert_equal
    ~printer:(string_of_option string_of_side)
    (Some Opponent)
    (rejected_side (round (battle 25 9) (Use_move (move_slot 1)) Use_struggle))

(* The battle after [side]'s active Pokémon faints, waiting for replacements. *)
let after_faint sides =
  let battle = List.fold_left (set_hp 0) (battle 25 9) sides in
  (Battle.For_testing.finish_round battle []).resulting_battle

let test_round_in_wrong_phase _ =
  match
    round (after_faint [ Player ])
      (Use_move (move_slot 1))
      (Use_move (move_slot 1))
  with
  | Error (Wrong_phase { actual_phase }) ->
      assert_equal ~printer:string_of_phase (Replacing Player_replacement)
        actual_phase
  | _ -> assert_failure "expected Wrong_phase"

(* Every pair of legal actions gives outcomes whose probabilities sum to 1,
   including when one side is paralyzed and the other frozen. *)
let probability_cases =
  [
    ("healthy", Fun.id);
    ( "paralyzed and frozen",
      fun b ->
        set_condition (Some Freeze)
          (set_condition (Some Paralysis) b Player)
          Opponent );
    ( "asleep and drowsy",
      fun b ->
        set_condition (Some Drowsiness)
          (set_condition (Some (Sleep Sleep2)) b Player)
          Opponent );
  ]

let probability_tests =
  List.map
    (fun (name, prepare) ->
      "probabilities sum to 1, " ^ name >:: fun _ ->
      let battle = prepare (set_hp 50 (battle 3 25) Player) in
      List.iter
        (fun player_action ->
          List.iter
            (fun opponent_action ->
              match round battle player_action opponent_action with
              | Error _ -> assert_failure "a legal pair was rejected"
              | Ok outcomes ->
                  let total = total_probability outcomes in
                  assert_bool
                    (Printf.sprintf "%s vs %s sums to %f"
                       (string_of_action player_action)
                       (string_of_action opponent_action)
                       total)
                    (close 1. total))
            (Battle.legal_actions battle ~side:Opponent))
        (Battle.legal_actions battle ~side:Player))
    probability_cases

(* Replacements *)

let replacement_phase_cases =
  [
    ([], Battle.Choosing_actions);
    ([ Player ], Replacing Player_replacement);
    ([ Opponent ], Replacing Opponent_replacement);
    ([ Player; Opponent ], Replacing Both_replacements);
  ]

let replacement_phase_tests =
  List.map
    (fun (sides, expected) ->
      "phase " ^ string_of_phase expected >:: fun _ ->
      assert_equal ~printer:string_of_phase expected (phase (after_faint sides)))
    replacement_phase_cases

let test_no_actions_while_replacing _ =
  let replacing = after_faint [ Player ] in
  assert_equal ~printer:string_of_int 0
    (List.length (Battle.legal_actions replacing ~side:Player));
  assert_equal ~printer:string_of_int 0
    (List.length (Battle.legal_replacements replacing ~side:Opponent));
  assert_equal ~printer:string_of_int 0
    (List.length (Battle.legal_replacements (battle 25 9) ~side:Player))

let test_replace_in_wrong_phase _ =
  match
    Battle.replace (battle 25 9) ~side:Player ~replacement_slot:(team_slot 2)
  with
  | Error (Wrong_phase { actual_phase = Choosing_actions }) -> ()
  | _ -> assert_failure "expected Wrong_phase"

let test_illegal_replacement _ =
  match
    Battle.replace (after_faint [ Player ]) ~side:Player
      ~replacement_slot:Team.Roster.first
  with
  | Error (Illegal_replacement { side = Player; slot })
    when Team.Roster.equal_slot slot Team.Roster.first ->
      ()
  | _ -> assert_failure "the fainted Pokémon cannot come back in"

let replace_ok battle side slot =
  get_ok "replacement failed"
    (Battle.replace battle ~side ~replacement_slot:slot)

(* When both sides owe a replacement, the battle waits for both. *)
let test_both_replacements _ =
  let first =
    replace_ok (after_faint [ Player; Opponent ]) Player (team_slot 2)
  in
  assert_equal ~printer:string_of_phase (Replacing Opponent_replacement)
    (phase first.resulting_battle);
  let second = replace_ok first.resulting_battle Opponent (team_slot 3) in
  assert_equal ~printer:string_of_phase Choosing_actions
    (phase second.resulting_battle);
  assert_team_slot (team_slot 3)
    (Battle.team_for second.resulting_battle Opponent).active_pokemon

(* Ending a battle *)

let finish battle = Battle.For_testing.finish_round battle []

let round_of battle =
  let (RoundNumber n) = (Battle.view battle).round_number in
  n

let ending_cases =
  [
    ([ Player ], Battle.Winner Opponent);
    ([ Opponent ], Winner Player);
    ([ Player; Opponent ], Draw Both_teams_fainted);
  ]

let ending_tests =
  List.map
    (fun (defeated, outcome) ->
      string_of_outcome outcome >:: fun _ ->
      let battle = List.fold_left faint_all (battle 25 9) defeated in
      let { Battle.resulting_battle; events } = finish battle in
      assert_equal ~printer:string_of_phase (Finished outcome)
        (phase resulting_battle);
      assert_bool "the last event ends the battle"
        (List.rev events |> List.hd = Battle_ended outcome);
      assert_equal ~printer:string_of_int 1 (round_of resulting_battle);
      assert_equal ~printer:string_of_int 0
        (List.length (Battle.legal_actions resulting_battle ~side:Player)))
    ending_cases

let test_round_advances _ =
  assert_equal ~printer:string_of_int 2
    (round_of (finish (battle 25 9)).resulting_battle)

(* With nobody fainting, the battle is a draw after round 200. *)
let test_round_limit _ =
  let rec play battle rounds =
    match phase battle with
    | Finished outcome -> (outcome, rounds)
    | _ -> play (finish battle).resulting_battle (rounds + 1)
  in
  let outcome, rounds = play (battle 25 9) 0 in
  assert_equal ~printer:string_of_outcome (Draw Round_limit_reached) outcome;
  assert_equal ~printer:string_of_int 200 rounds

(* Burn takes 1/16 of max HP and poison 1/8, but always at least 1. *)
let residual_cases : (string * Battle.condition * int * int) list =
  [
    ("burn", Some Burn, 140, 140 - 8);
    ("poison", Some Poisoned, 140, 140 - 17);
    ("burn on 10 max HP", Some Burn, 10, 9);
    ("poison on 7 max HP", Some Poisoned, 7, 6);
  ]

let residual_tests =
  List.map
    (fun (name, condition, maximum, expected) ->
      "residual " ^ name >:: fun _ ->
      let battle =
        Battle.For_testing.update_active (battle 25 9) Player (fun pokemon ->
            {
              pokemon with
              condition;
              current_hp = HP maximum;
              maximum_hp = HP maximum;
            })
      in
      let after, _ = Battle.For_testing.residual_damage battle Player in
      assert_equal ~printer:string_of_int expected
        (hp_of (active_on after Player)))
    residual_cases

let tests =
  "battle core"
  >::: [
         "bench skips active and fainted"
         >:: test_bench_skips_active_and_fainted;
         "struggle is the only move" >:: test_struggle_is_the_only_move;
         "struggle hits" >:: test_struggle_hits;
         "typeless damage" >:: test_typeless_damage;
         "fainted user skips" >:: test_fainted_user_skips;
         "switch" >:: test_switch;
         "order keys" >:: test_order_keys;
         "inflicted sleep" >:: test_inflicted_sleep;
         "heal" >:: test_heal;
         "heal at full hp" >:: test_heal_at_full_hp;
         "partial chance" >:: test_partial_chance;
         "always hits" >:: test_always_hits;
         "never hits" >:: test_never_hits;
         "useless item" >:: test_useless_item;
         "illegal player action" >:: test_illegal_player_action;
         "illegal opponent action" >:: test_illegal_opponent_action;
         "round in wrong phase" >:: test_round_in_wrong_phase;
         "no actions while replacing" >:: test_no_actions_while_replacing;
         "replace in wrong phase" >:: test_replace_in_wrong_phase;
         "illegal replacement" >:: test_illegal_replacement;
         "both replacements" >:: test_both_replacements;
         "round advances" >:: test_round_advances;
         "round limit" >:: test_round_limit;
       ]
       @ hp_fraction_tests @ with_member_tests @ inflicted_tests
       @ no_effect_tests @ probability_tests @ replacement_phase_tests
       @ ending_tests @ residual_tests

let () = run_test_tt_main tests

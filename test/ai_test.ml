open Pokelab
open Types
open OUnit2
open Fixtures

let rng = Rng.of_seed (Seed 1)

let value battle =
  let (Search.Value value) = Ai.evaluate battle in
  value

let string_of_choice : Ai.choice -> string = function
  | No_action_required -> "No_action_required"
  | Chosen_action action -> "Chosen_action " ^ string_of_action action
  | Chosen_replacement slot -> "Chosen_replacement " ^ string_of_team_slot slot

(* The AI's choice, run from [rng], and the state after it. *)
type selection = { choice : Ai.choice; next_rng : Rng.state }

let choose ?(rng = rng) difficulty battle =
  match Rng.run (Ai.choose ~difficulty battle) rng with
  | Ok choice, next_rng -> { choice; next_rng }
  | Error _, _ -> assert_failure "the AI should be able to choose"

(* The battle after the active Pokémon on [side] faints, waiting for a
   replacement. *)
let needs_replacement side =
  (Battle.For_testing.finish_round (set_hp 0 (battle 25 9) side) [])
    .resulting_battle

let finished ~player_defeated ~opponent_defeated =
  let battle = battle 25 9 in
  let battle = if player_defeated then faint_all battle Player else battle in
  let battle =
    if opponent_defeated then faint_all battle Opponent else battle
  in
  (Battle.For_testing.finish_round battle []).resulting_battle

(* The active Pokémon on [side] with no PP left in any move. *)
let drain_pp battle side =
  Battle.For_testing.update_active battle side (fun pokemon ->
      List.fold_left
        (fun pokemon slot -> Battle.For_testing.with_pp pokemon slot (PP 0))
        pokemon Moves.all)

(* Only the active Pokémon on [side] is left; the rest have fainted. *)
let last_pokemon battle side =
  let team = Battle.team_for battle side in
  let faint slot (pokemon : Battle.combatant) =
    if Team.Roster.equal_slot slot team.active_pokemon then pokemon
    else { pokemon with current_hp = HP 0 }
  in
  let members =
    Team.Roster.init (fun slot ->
        faint slot (Team.Roster.get team.members ~slot))
  in
  Battle.For_testing.with_team battle side { team with members }

(* Every item on [side] has been used. *)
let empty_bag battle side =
  let team = Battle.team_for battle side in
  let used : Battle.bag_entry -> Battle.bag_entry = function
    | Available id | Used id -> Used id
  in
  Battle.For_testing.with_team battle side
    { team with bag = Team.Bag.map used team.bag }

let legal_choice battle choice =
  match choice with
  | Ai.Chosen_action action ->
      List.mem action (Battle.legal_actions battle ~side:Opponent)
  | Chosen_replacement slot ->
      List.exists
        (Team.Roster.equal_slot slot)
        (Battle.legal_replacements battle ~side:Opponent)
  | No_action_required -> false

(* Evaluation *)

let test_even_start _ =
  assert_equal ~printer:string_of_float 0. (value (battle 25 25))

let test_hp_advantage _ =
  let hurt_player = set_hp 1 (battle 25 25) Player in
  let hurt_opponent = set_hp 1 (battle 25 25) Opponent in
  assert_bool "the AI is ahead when the player is hurt" (value hurt_player > 0.);
  assert_bool "the AI is behind when it is hurt" (value hurt_opponent < 0.)

let test_condition_penalty _ =
  let poisoned = set_condition (Some Poisoned) (battle 25 25) Opponent in
  let asleep = set_condition (Some (Sleep Sleep2)) (battle 25 25) Opponent in
  assert_bool "poison counts against the AI" (close (value poisoned) (-0.1));
  assert_bool "sleep costs more than poison" (value asleep < value poisoned)

(* Burn and drowsiness cost the same as poison. *)
let mild_condition_tests =
  List.map
    (fun (name, condition) ->
      name ^ " penalty" >:: fun _ ->
      let affected = set_condition (Some condition) (battle 25 25) Opponent in
      assert_bool
        (name ^ " counts 0.1 against the AI")
        (close (value affected) (-0.1)))
    [ ("burn", Types.Burn); ("drowsiness", Drowsiness) ]

(* A finished battle on round 1 is worth 1000 - 1 to the winner. *)
let finished_cases =
  [
    ("AI wins", true, false, 999.);
    ("AI loses", false, true, -999.);
    ("draw", true, true, 0.);
  ]

let finished_tests =
  List.map
    (fun (name, player_defeated, opponent_defeated, expected) ->
      name >:: fun _ ->
      assert_equal ~printer:string_of_float expected
        (value (finished ~player_defeated ~opponent_defeated)))
    finished_cases

(* Easy *)

let test_easy_picks_a_move _ =
  match (choose Easy (battle 25 9)).choice with
  | Chosen_action (Use_move _) -> ()
  | choice -> assert_failure ("expected a move, got " ^ string_of_choice choice)

let test_easy_same_seed _ =
  let pick () = (choose Easy (battle 25 9)).choice in
  assert_equal ~printer:string_of_choice (pick ()) (pick ())

(* Over many seeds Easy uses more than one move, and only ever moves. *)
let test_easy_varies _ =
  let choices =
    List.init 30 (fun seed ->
        (choose ~rng:(Rng.of_seed (Seed seed)) Easy (battle 25 9)).choice)
  in
  assert_bool "only moves"
    (List.for_all
       (function Ai.Chosen_action (Use_move _) -> true | _ -> false)
       choices);
  assert_bool "more than one move"
    (List.length (List.sort_uniq compare choices) > 1)

let test_easy_replacement _ =
  let battle = needs_replacement Opponent in
  match (choose Easy battle).choice with
  | Chosen_replacement slot ->
      assert_bool "a benched slot"
        (List.exists
           (Team.Roster.equal_slot slot)
           (Battle.legal_replacements battle ~side:Opponent))
  | choice ->
      assert_failure ("expected a replacement, got " ^ string_of_choice choice)

let no_action_tests =
  List.map
    (fun difficulty ->
      let name =
        match difficulty with
        | Easy -> "easy"
        | Medium -> "medium"
        | Hard -> "hard"
      in
      name ^ " owes nothing" >:: fun _ ->
      let finished = finished ~player_defeated:true ~opponent_defeated:false in
      assert_equal ~printer:string_of_choice No_action_required
        (choose difficulty finished).choice;
      (* Only the player owes a replacement, so the AI has nothing to do. *)
      assert_equal ~printer:string_of_choice No_action_required
        (choose difficulty (needs_replacement Player)).choice)
    [ Easy; Medium; Hard ]

(* Medium *)

(* Pikachu is faster than Blastoise, which has 1 HP left: Thunderbolt (the
   first move that knocks it out) beats switching or the status move. *)
let test_medium_finishing_blow _ =
  let battle = set_hp 1 (battle 9 25) Player in
  assert_equal ~printer:string_of_choice
    (Chosen_action (Use_move (move_slot 1)))
    (choose Medium battle).choice

(* Medium is not a fixed rule: against a full-HP Blastoise it may switch, but
   whatever it picks must be legal. *)
let test_medium_legal _ =
  let battle = battle 9 25 in
  match (choose Medium battle).choice with
  | Chosen_action action ->
      assert_bool
        (string_of_action action ^ " is legal")
        (List.mem action (Battle.legal_actions battle ~side:Opponent))
  | choice ->
      assert_failure ("expected an action, got " ^ string_of_choice choice)

(* Medium is deterministic: it draws nothing, so the state comes back as is. *)
let test_medium_draws_nothing _ =
  let selection = choose Medium (battle 9 25) in
  assert_bool "Medium leaves the state unchanged" (selection.next_rng == rng)

(* Easy draws once, so the state moves on. *)
let test_easy_draws _ =
  let selection = choose Easy (battle 25 9) in
  assert_bool "Easy advances the state" (selection.next_rng != rng)

let test_medium_replacement _ =
  let battle = needs_replacement Opponent in
  match (choose Medium battle).choice with
  | Chosen_replacement slot ->
      assert_bool "a benched slot"
        (List.exists
           (Team.Roster.equal_slot slot)
           (Battle.legal_replacements battle ~side:Opponent))
  | choice ->
      assert_failure ("expected a replacement, got " ^ string_of_choice choice)

(* Hard *)

(* The same finishing blow Medium finds: Thunderbolt knocks out the Blastoise
   with 1 HP before it can act. *)
let test_hard_finishing_blow _ =
  let battle = set_hp 1 (battle 9 25) Player in
  assert_equal ~printer:string_of_choice
    (Chosen_action (Use_move (move_slot 1)))
    (choose Hard battle).choice

let test_hard_legal _ =
  let battle = battle 9 25 in
  match (choose Hard battle).choice with
  | Chosen_action action ->
      assert_bool
        (string_of_action action ^ " is legal")
        (List.mem action (Battle.legal_actions battle ~side:Opponent))
  | choice ->
      assert_failure ("expected an action, got " ^ string_of_choice choice)

(* Hard is deterministic too: it draws nothing. *)
let test_hard_draws_nothing _ =
  let selection = choose Hard (battle 9 25) in
  assert_bool "Hard leaves the state unchanged" (selection.next_rng == rng)

let test_hard_replacement _ =
  let battle = needs_replacement Opponent in
  match (choose Hard battle).choice with
  | Chosen_replacement slot ->
      assert_bool "a benched slot"
        (List.exists
           (Team.Roster.equal_slot slot)
           (Battle.legal_replacements battle ~side:Opponent))
  | choice ->
      assert_failure ("expected a replacement, got " ^ string_of_choice choice)

(* The AI's Gengar has 30 HP left against a full-HP Snorlax. One round ahead,
   Medium sees that a Super Potion restores the most HP. Hard looks further,
   values the item it would spend, and sees that a sleeping Snorlax cannot
   attack at all, so it uses Hypnosis (Gengar's first move) instead. *)
let test_hard_sleep_over_potion _ =
  let battle = set_hp 30 (battle 143 94) Opponent in
  (match (choose Medium battle).choice with
  | Chosen_action (Use_item _) -> ()
  | choice ->
      assert_failure
        ("expected Medium to use an item, got " ^ string_of_choice choice));
  assert_equal ~printer:string_of_choice
    (Chosen_action (Use_move (move_slot 1)))
    (choose Hard battle).choice

(* The AI's Psyduck (water) faces a Pikachu. Medium judges one round and
   attacks with Surf. Hard expects Pikachu's strongest attack, a
   super-effective Thunderbolt, and switches to a Pokémon that takes it
   better. *)
let test_hard_switches_out_of_bad_matchup _ =
  let battle = battle 25 54 in
  (match (choose Medium battle).choice with
  | Chosen_action (Use_move _) -> ()
  | choice ->
      assert_failure
        ("expected Medium to attack, got " ^ string_of_choice choice));
  match (choose Hard battle).choice with
  | Chosen_action (Switch_to _) -> ()
  | choice ->
      assert_failure ("expected Hard to switch, got " ^ string_of_choice choice)

(* Neither active Pokémon has PP left. Easy struggles, its only attack. Hard
   must weigh the player's Struggle and its own empty moves, and still picks
   something legal. *)
let test_out_of_pp _ =
  let battle = drain_pp (drain_pp (battle 9 25) Player) Opponent in
  assert_equal ~printer:string_of_choice (Chosen_action Use_struggle)
    (choose Easy battle).choice;
  let choice = (choose Hard battle).choice in
  assert_bool
    (string_of_choice choice ^ " is legal")
    (legal_choice battle choice)

(* Each side is down to its last Pokémon and the player has no items, so the
   player can only attack and Hard's search reaches finished battles. The
   Blastoise has 1 HP, so Thunderbolt wins on the spot. *)
let test_hard_endgame _ =
  let battle = last_pokemon (battle 9 25) Player in
  let battle = last_pokemon battle Opponent in
  let battle = set_hp 1 (empty_bag battle Player) Player in
  assert_equal ~printer:string_of_choice
    (Chosen_action (Use_move (move_slot 1)))
    (choose Hard battle).choice

(* Both active Pokémon have 1 HP and are poisoned, so in Hard's search either
   can faint, or both in the same round, and the replacements that follow are
   searched too. Whatever Hard picks must be legal. *)
let test_hard_both_faint _ =
  let battle = set_hp 1 (set_hp 1 (battle 9 25) Player) Opponent in
  let battle = set_condition (Some Poisoned) battle Player in
  let battle = set_condition (Some Poisoned) battle Opponent in
  let choice = (choose Hard battle).choice in
  assert_bool
    (string_of_choice choice ^ " is legal")
    (legal_choice battle choice)

let tests =
  "ai"
  >::: [
         "even start" >:: test_even_start;
         "hp advantage" >:: test_hp_advantage;
         "condition penalty" >:: test_condition_penalty;
         "easy picks a move" >:: test_easy_picks_a_move;
         "easy same seed" >:: test_easy_same_seed;
         "easy varies" >:: test_easy_varies;
         "easy replacement" >:: test_easy_replacement;
         "medium finishing blow" >:: test_medium_finishing_blow;
         "medium legal" >:: test_medium_legal;
         "medium draws nothing" >:: test_medium_draws_nothing;
         "easy draws" >:: test_easy_draws;
         "medium replacement" >:: test_medium_replacement;
         "hard finishing blow" >:: test_hard_finishing_blow;
         "hard legal" >:: test_hard_legal;
         "hard draws nothing" >:: test_hard_draws_nothing;
         "hard replacement" >:: test_hard_replacement;
         "hard sleep over potion" >:: test_hard_sleep_over_potion;
         "hard switches out of bad matchup"
         >:: test_hard_switches_out_of_bad_matchup;
         "out of pp" >:: test_out_of_pp;
         "hard endgame" >:: test_hard_endgame;
         "hard both faint" >:: test_hard_both_faint;
       ]
       @ finished_tests @ no_action_tests @ mild_condition_tests

let () = run_test_tt_main tests

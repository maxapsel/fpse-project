(* Random (QCheck) tests: each property is checked on many randomly generated
   inputs instead of a few chosen by hand. Battles and games are played with
   random teams, items and choices, so they reach states no other test sets up.
   Each property is marked with an INVARIANT comment. *)

open Pokelab
open Types
open Fixtures

let fail = QCheck.Test.fail_reportf

(* Random teams *)

let species_ids =
  List.map
    (fun (species : Catalog.species) -> species.species_id)
    (Catalog.all_species catalog)

let item_ids =
  List.map
    (fun (item : Catalog.item) -> item.item_id)
    (Catalog.all_items catalog)

let take n list = List.filteri (fun i _ -> i < n) list

(* Six different species in a random order, and six random items (an item may
   repeat, as in a real bag). *)
let team_gen =
  QCheck.Gen.(
    map2
      (fun species items ->
        get_ok "random team"
          (Team.create catalog
             {
               roster =
                 Option.get
                   (Team.Roster.of_list (take Team.Roster.size species));
               bag = Option.get (Team.Bag.of_list items);
             }))
      (shuffle_list species_ids)
      (list_size (return Team.Bag.size) (oneof_list item_ids)))

let string_of_team team = Yojson.Safe.to_string (Team.to_json team)

(* Two teams and a seed for the random choices made while playing. *)
let match_arbitrary =
  QCheck.make
    ~print:(fun (player, opponent, seed) ->
      Printf.sprintf "player %s\nopponent %s\nseed %d" (string_of_team player)
        (string_of_team opponent) seed)
    QCheck.Gen.(triple team_gen team_gen (int_bound 1_000_000))

let pick rng = function
  | [] -> invalid_arg "pick: no choices"
  | choices -> List.nth choices (Random.State.int rng (List.length choices))

(* Picks one outcome with its probability. *)
let sample rng outcomes =
  let roll = Random.State.float rng 1. in
  let rec go total = function
    | [] -> invalid_arg "sample: no outcomes"
    | [ last ] -> last
    | ({ probability; _ } as outcome) :: rest ->
        if roll < total +. probability then outcome
        else go (total +. probability) rest
  in
  (go 0. outcomes).outcome

(* Battles *)

let sides = [ Player; Opponent ]

let members battle side =
  Team.Roster.to_list (Battle.team_for battle side).members

let all_fainted battle side = List.for_all Battle.fainted (members battle side)

let available_items battle side =
  Team.Bag.to_list (Battle.team_for battle side).bag
  |> List.filter (function Battle.Available _ -> true | Used _ -> false)
  |> List.length

let round_of battle =
  let (RoundNumber round) = (Battle.view battle).round_number in
  round

(* Checks one state, and what may change from the state before it. *)
let check_state ~before battle =
  List.iter
    (fun side ->
      List.iter2
        (fun (old : Battle.combatant) (pokemon : Battle.combatant) ->
          let (HP hp) = pokemon.current_hp
          and (HP max_hp) = pokemon.maximum_hp in
          if hp < 0 || hp > max_hp then fail "HP %d out of 0..%d" hp max_hp;
          if old.species_id <> pokemon.species_id then fail "a species changed";
          if old.maximum_hp <> pokemon.maximum_hp then
            fail "a maximum HP changed";
          List.iter
            (fun slot ->
              let (PP pp) = (Types.move_at pokemon.moves ~slot).remaining_pp in
              let (PP max_pp) =
                (Battle.catalog_move battle pokemon slot).max_pp
              in
              if pp < 0 || pp > max_pp then fail "PP %d out of 0..%d" pp max_pp)
            [ MoveSlot1; MoveSlot2; MoveSlot3; MoveSlot4 ])
        (members before side) (members battle side);
      if available_items battle side > available_items before side then
        fail "a used item came back")
    sides;
  if round_of battle > 200 then
    fail "round %d is past the limit" (round_of battle);
  (match (Battle.view battle).phase with
  | Choosing_actions ->
      List.iter
        (fun side ->
          if Battle.fainted (Battle.active (Battle.team_for battle side)) then
            fail "a fainted Pokémon is choosing an action";
          if Battle.legal_actions battle ~side = [] then
            fail "a side has no legal action")
        sides
  | Replacing _ ->
      if
        List.for_all
          (fun side -> Battle.legal_replacements battle ~side = [])
          sides
      then fail "a replacement is owed but none is possible"
  | Finished (Winner side) ->
      if not (all_fainted battle (Battle.other_side side)) then
        fail "the loser still has a Pokémon standing";
      if all_fainted battle side then fail "the winner has no Pokémon standing"
  | Finished (Draw Both_teams_fainted) ->
      if not (List.for_all (all_fainted battle) sides) then
        fail "a draw by fainting with a Pokémon standing"
  | Finished (Draw Round_limit_reached) ->
      if round_of battle <> 200 then fail "a round-limit draw before round 200");
  (* The battle saves and loads without losing anything. *)
  match Battle.of_json catalog (Battle.to_json battle) with
  | Some loaded when Battle.to_json loaded = Battle.to_json battle -> ()
  | _ -> fail "the battle did not survive a save and load"

(* One step: both sides pick random legal actions and a random outcome of the
   round happens, or a side that owes a replacement sends in a random one. *)
let next rng battle =
  match (Battle.view battle).phase with
  | Finished _ -> None
  | Choosing_actions -> (
      let player_action = pick rng (Battle.legal_actions battle ~side:Player) in
      let opponent_action =
        pick rng (Battle.legal_actions battle ~side:Opponent)
      in
      match Battle.round_outcomes battle { player_action; opponent_action } with
      | Error _ -> fail "a legal action was refused"
      | Ok outcomes ->
          if not (close (total_probability outcomes) 1.) then
            fail "round outcomes sum to %f" (total_probability outcomes);
          Some (sample rng outcomes).resulting_battle)
  | Replacing _ -> (
      let side =
        if Battle.legal_replacements battle ~side:Player <> [] then Player
        else Opponent
      in
      let replacement_slot =
        pick rng (Battle.legal_replacements battle ~side)
      in
      match Battle.replace battle ~side ~replacement_slot with
      | Error _ -> fail "a legal replacement was refused"
      | Ok resolution -> Some resolution.resulting_battle)

(* INVARIANT: in a battle between any two teams, played with random legal
   choices and random luck, every state is valid (HP and PP within their
   limits, no fainted Pokémon choosing actions, used items stay used, species
   and maximum HP never change, every state saves and loads), the round
   outcomes always sum to 1, the battle always ends, and the result matches
   who is left standing. *)
let battle_property =
  QCheck.Test.make ~name:"random battles stay valid and end" ~count:200
    match_arbitrary (fun (player, opponent, seed) ->
      let rng = Random.State.make [| seed |] in
      (* 200 rounds plus at most 10 replacements *)
      let rec play steps battle =
        if steps > 210 then fail "the battle did not end"
        else
          match next rng battle with
          | None -> true
          | Some after ->
              check_state ~before:battle after;
              play (steps + 1) after
      in
      let battle = Battle.create catalog ~player ~opponent in
      check_state ~before:battle battle;
      play 0 battle)

(* Games and saves *)

(* The battle inside a game, read from its save. *)
let battle_in game =
  match Game.to_json game with
  | `Assoc fields ->
      Option.get (Battle.of_json catalog (List.assoc "battle" fields))
  | _ -> failwith "a game saves as a JSON object"

(* One step of play with a random legal choice for the player. *)
let play_step rng game =
  let battle = battle_in game in
  let result =
    match (Battle.view battle).phase with
    | Finished _ | Replacing Opponent_replacement -> Ok game
    | Choosing_actions ->
        Game.submit game
          ~player_action:(pick rng (Battle.legal_actions battle ~side:Player))
    | Replacing (Player_replacement | Both_replacements) ->
        Game.replace game
          ~replacement_slot:
            (pick rng (Battle.legal_replacements battle ~side:Player))
  in
  match result with Ok game -> game | Error _ -> fail "a legal choice failed"

let rec play_steps rng steps game =
  if steps = 0 then game else play_steps rng (steps - 1) (play_step rng game)

let game_arbitrary =
  QCheck.make
    ~print:(fun ((player, opponent, seed), difficulty, steps) ->
      Printf.sprintf "player %s\nopponent %s\nseed %d\n%s, %d steps"
        (string_of_team player) (string_of_team opponent) seed
        (match difficulty with
        | Easy -> "easy"
        | Medium -> "medium"
        | Hard -> "hard")
        steps)
    QCheck.Gen.(
      triple
        (triple team_gen team_gen (int_bound 1_000_000))
        (oneof_list [ Easy; Medium ])
        (int_bound 15))

(* INVARIANT: a game saved at any point loads back as the same game, and the
   loaded game then plays on exactly like the original: the same choices give
   the same AI replies, the same luck and the same history. *)
let save_property =
  QCheck.Test.make ~name:"a loaded game plays on like the original" ~count:40
    game_arbitrary (fun ((player, opponent, seed), difficulty, steps) ->
      let setup = Setup.create ~difficulty ~first_side:Player in
      let setup =
        get_ok "player team" (Setup.set_team setup ~side:Player player)
      in
      let setup =
        get_ok "opponent team" (Setup.set_team setup ~side:Opponent opponent)
      in
      let rng = Random.State.make [| seed |] in
      let game =
        get_ok "start" (Game.start catalog setup ~seed:(Seed seed))
        |> play_steps rng steps
      in
      match Game.of_json catalog (Game.to_json game) with
      | None -> fail "the save did not load"
      | Some loaded ->
          if Game.to_json loaded <> Game.to_json game then
            fail "the loaded game is different";
          (* Both copies make the same choices from here on. *)
          let original = play_steps (Random.State.make [| seed |]) 5 game in
          let copy = play_steps (Random.State.make [| seed |]) 5 loaded in
          Game.to_json original = Game.to_json copy)

(* Search *)

(* A made-up game with random shape: [width] actions per turn, each with
   [chances] equally likely outcomes, for [turns] turns. Points depend on the
   action and the outcome, so some actions are worth more than others. *)
type tree = { width : int; chances : int; turns : int; score : float }

module Tree : Search.MODEL with type state = tree and type action = int = struct
  type state = tree
  type action = int

  let legal_actions tree =
    if tree.turns = 0 then [] else List.init tree.width Fun.id

  let evaluate tree = Search.Value tree.score
  let points action outcome = float_of_int (((action * 7) + (outcome * 3)) mod 5)

  let outcomes tree ~action =
    List.init tree.chances (fun outcome ->
        {
          Search.state =
            {
              tree with
              turns = tree.turns - 1;
              score = tree.score +. points action outcome;
            };
          probability = 1. /. float_of_int tree.chances;
        })
end

module Tree_search = Search.Make (Tree)

(* Expectimax written out directly, to compare against. *)
let rec expectimax tree depth =
  match Tree.legal_actions tree with
  | [] -> tree.score
  | _ when depth = 0 -> tree.score
  | actions ->
      List.fold_left
        (fun best action ->
          let value =
            List.fold_left
              (fun sum { Search.state; probability } ->
                sum +. (probability *. expectimax state (depth - 1)))
              0.
              (Tree.outcomes tree ~action)
          in
          Float.max best value)
        Float.neg_infinity actions

let search_arbitrary =
  QCheck.make
    ~print:(fun ((width, chances, turns), (depth, budget)) ->
      Printf.sprintf "width %d, chances %d, turns %d, depth %d, budget %d" width
        chances turns depth budget)
    QCheck.Gen.(
      pair
        (triple (int_range 1 5) (int_range 1 3) (int_range 1 6))
        (pair (int_range 1 6) (int_range 1 3000)))

(* INVARIANT: for any game shape, depth and node budget, the search answers,
   stays within its budget (except for the one-step search, which always runs),
   reports a depth between 1 and the limit, and its value is the true
   expectimax value at the depth it reports. *)
let search_property =
  QCheck.Test.make ~name:"search stays in budget and is exact" ~count:500
    search_arbitrary (fun ((width, chances, turns), (depth, budget)) ->
      let tree = { width; chances; turns; score = 0. } in
      match
        Tree_search.best_action ~max_depth:(Depth depth)
          ~max_nodes:(NodeBudget budget) tree
      with
      | Error _ -> fail "no answer"
      | Ok decision ->
          let one_step = 1 + (width * chances) in
          if decision.expanded_nodes > max budget one_step then
            fail "visited %d nodes with a budget of %d" decision.expanded_nodes
              budget;
          if decision.completed_depth < 1 || decision.completed_depth > depth
          then fail "reported depth %d" decision.completed_depth;
          let expected = expectimax tree decision.completed_depth in
          if not (close decision.value expected) then
            fail "value %f, expectimax gives %f" decision.value expected;
          true)

(* Optimizer *)

let roster_of team = Team.Roster.to_list (Team.selection team).roster

let optimizer_arbitrary =
  QCheck.make
    ~print:(fun (opponent, (pool, width)) ->
      Printf.sprintf "opponent %s\npool [%s]\nbeam width %d"
        (string_of_team opponent)
        (String.concat "; "
           (List.map (fun (SpeciesID id) -> string_of_int id) pool))
        width)
    QCheck.Gen.(
      pair team_gen
        (pair
           (* at least six species, some possibly listed twice *)
           (map2
              (fun shuffled (size, repeats) ->
                let pool = take size shuffled in
                take repeats pool @ pool)
              (shuffle_list species_ids)
              (pair
                 (int_range Team.Roster.size (List.length species_ids))
                 (int_bound 2)))
           (int_range 1 30)))

(* INVARIANT: for any opponent, any candidate pool of at least six species and
   any beam width, the optimizer recommends one to three different teams, each
   of six different species from the pool, best team first. *)
let optimizer_property =
  QCheck.Test.make ~name:"recommended teams are valid" ~count:100
    optimizer_arbitrary (fun (against, (pool, width)) ->
      match
        Optimizer.recommend catalog ~against ~pool:(Only_species pool)
          ~beam_width:(BeamWidth width)
      with
      | Error _ -> fail "no recommendation"
      | Ok recommendations ->
          let count = List.length recommendations in
          if count < 1 || count > 3 then fail "%d recommendations" count;
          let rosters =
            List.map
              (fun (r : Optimizer.recommendation) ->
                List.sort compare (roster_of r.team))
              recommendations
          in
          List.iter
            (fun roster ->
              if List.length (List.sort_uniq compare roster) <> 6 then
                fail "a team repeats a species";
              if not (List.for_all (fun id -> List.mem id pool) roster) then
                fail "a team uses a species outside the pool")
            rosters;
          if List.length (List.sort_uniq compare rosters) <> count then
            fail "the same team is recommended twice";
          let totals =
            List.map
              (fun (r : Optimizer.recommendation) ->
                let (Score total) = r.assessment.total in
                total)
              recommendations
          in
          if List.exists (fun total -> total > List.hd totals) totals then
            fail "the first team is not the best";
          true)

(* Fractions *)

let fraction_arbitrary =
  QCheck.make
    ~print:(fun (a, b) ->
      Utils.Fraction.to_string a ^ ", " ^ Utils.Fraction.to_string b)
    QCheck.Gen.(
      let fraction =
        map2 (fun n d -> fraction n d) (int_bound 1000) (int_range 1 1000)
      in
      pair fraction fraction)

let rec gcd a b = if b = 0 then a else gcd b (a mod b)

(* INVARIANT: sums and products of fractions are always in lowest terms with a
   positive denominator, addition and multiplication do not depend on order,
   and zero and one leave a fraction unchanged. *)
let fraction_property =
  QCheck.Test.make ~name:"fraction arithmetic" ~count:1000 fraction_arbitrary
    (fun (a, b) ->
      let open Utils.Fraction in
      let lowest f =
        denominator f > 0 && gcd (numerator f) (denominator f) = 1
      in
      lowest (plus a b)
      && lowest (times a b)
      && equal (plus a b) (plus b a)
      && equal (times a b) (times b a)
      && equal (plus a zero) a
      && equal (times a one) a)

let () =
  OUnit2.run_test_tt_main
    (OUnit2.( >::: ) "properties"
       (List.map QCheck_ounit.to_ounit2_test
          [
            battle_property;
            save_property;
            search_property;
            optimizer_property;
            fraction_property;
          ]))

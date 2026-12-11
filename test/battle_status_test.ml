open Pokelab
open Types
open Battle
open OUnit2

let check = assert_bool
let get message = function Ok value -> value | Error _ -> failwith message
let close a b = abs_float (a -. b) < 1e-10
let active_on battle side = active (team_for battle side)

let hp pokemon =
  let (HP hp) = pokemon.current_hp in
  hp

let pp pokemon slot = (move_at pokemon.moves ~slot).remaining_pp

let chance predicate outcomes =
  List.fold_left
    (fun total { probability; outcome } ->
      if predicate outcome then total +. probability else total)
    0. outcomes

let certain = function
  | [ { probability; outcome } ] when close 1. probability -> outcome
  | _ -> failwith "expected a single certain outcome"

let round battle player_action opponent_action =
  round_outcomes battle { player_action; opponent_action }
  |> get "expected a legal round"

let set battle side ~hp ~condition =
  update_active battle side (fun pokemon ->
      { pokemon with current_hp = HP hp; condition })

let load_catalog () =
  let starter =
    if Sys.file_exists "../data/starter/moves.csv" then "../data/starter"
    else "data/starter"
  in
  let path name = Filename.concat starter name in
  let csv name = Catalog.CsvPath (path name) in
  let fixture = Filename.temp_file "pokelab-status-" ".csv" in
  Fun.protect
    ~finally:(fun () -> Sys.remove fixture)
    (fun () ->
      let rows =
        In_channel.with_open_text (path "species.csv") In_channel.input_lines
      in
      (* A Ground target with speed 78 also tests ordering against speed 78.75. *)
      let rows =
        List.map
          (fun row ->
            if String.starts_with ~prefix:"54," row then
              "54,Ground fixture,ground,,110,57,53,70,55,78"
            else row)
          rows
      in
      Out_channel.with_open_text fixture (fun channel ->
          Out_channel.output_string channel (String.concat "\n" rows));
      Catalog.load_csv
        {
          species_csv = CsvPath fixture;
          moves_csv = csv "moves.csv";
          species_moves_csv = csv "species_moves.csv";
          items_csv = csv "items.csv";
          trainers_csv = csv "trainers.csv";
        }
      |> get "could not load status test catalog")

let battle catalog player_species opponent_species =
  let team first =
    let teammate species =
      SpeciesID (if first = species then 143 else species)
    in
    let potion = ItemID "potion" in
    Team.create catalog
      {
        roster =
          {
            member1 = SpeciesID first;
            member2 = teammate 3;
            member3 = teammate 6;
            member4 = teammate 9;
            member5 = teammate 25;
            member6 = teammate 54;
          };
        bag =
          {
            item1 = potion;
            item2 = potion;
            item3 = potion;
            item4 = potion;
            item5 = potion;
            item6 = potion;
          };
      }
    |> get "could not create test team"
  in
  create catalog ~player:(team player_species) ~opponent:(team opponent_species)

let player = { side = Player; slot = TeamSlot1 }
let foe = { side = Opponent; slot = TeamSlot1 }
let skipped pokemon reason = Action_skipped { pokemon; reason }

let test_sleep catalog =
  let battle = battle catalog 3 9 in
  let sleep = Use_move MoveSlot2 in
  check "status moves with PP are legal"
    (List.mem sleep (legal_actions battle ~side:Player));
  let outcomes = execute battle Player sleep in
  let initial_pp = pp (active_on battle Player) MoveSlot2 in
  let (PP initial) = initial_pp in
  check "status moves spend PP on both hit and miss"
    (close 1.
       (chance
          (fun (after, _) ->
            pp (active_on after Player) MoveSlot2 = PP (initial - 1))
          outcomes));
  List.iter
    (fun remaining_turns ->
      let condition = Some (Sleep remaining_turns) in
      check "sleep duration is drawn uniformly after accuracy"
        (close 0.25
           (chance
              (fun (after, events) ->
                (active_on after Opponent).condition = condition
                && List.mem
                     (Condition_changed
                        { pokemon = foe; new_condition = condition })
                     events)
              outcomes)))
    [ Sleep1; Sleep2; Sleep3 ];
  check "sleep can skip a queued move in the same round only if it hits"
    (close 0.75
       (chance
          (fun result -> List.mem (skipped foe Fast_asleep) result.events)
          (round battle sleep (Use_move MoveSlot4))))

let test_move_effects catalog =
  let before = battle catalog 6 9 in
  let ember = Use_move MoveSlot1 in
  check "Ember applies its secondary burn chance after dealing damage"
    (close 0.1
       (chance
          (fun (after, _) ->
            let target = active_on after Opponent in
            target.condition = Some Burn
            && hp target < hp (active_on before Opponent))
          (execute before Player ember)));
  let poisoned = set before Opponent ~hp:100 ~condition:(Some Poisoned) in
  check "secondary effects leave an existing ailment unchanged"
    (close 1.
       (chance
          (fun (after, _) ->
            (active_on after Opponent).condition = Some Poisoned)
          (execute poisoned Player ember)));
  let wave = execute (battle catalog 25 54) Player (Use_move MoveSlot2) in
  check "Thunder Wave can paralyze a Ground target on an accurate hit"
    (close 0.9
       (chance
          (fun (after, _) ->
            (active_on after Opponent).condition = Some Paralysis)
          wave));
  let before = battle catalog 25 94 in
  let slam = execute before Player (Use_move MoveSlot4) in
  check "Ghost immunity blocks Body Slam damage and secondary paralysis"
    (close 1.
       (chance
          (fun (after, _) ->
            active_on after Opponent = active_on before Opponent)
          slam))

let test_move_attempts catalog =
  let before = battle catalog 6 9 in
  let slot = MoveSlot3 in
  let action = Use_move slot in
  let starting_pp = pp (active_on before Player) slot in
  let sleep = Some (Sleep Sleep2) in
  let asleep = set before Player ~hp:10 ~condition:sleep in
  let check_skip condition expected reason weight =
    let battle = set before Player ~hp:100 ~condition in
    let outcomes = execute battle Player action in
    check "skipped moves preserve PP and update their condition"
      (close weight
         (chance
            (fun (after, events) ->
              let user = active_on after Player in
              user.condition = expected
              && pp user slot = starting_pp
              && List.mem (skipped player reason) events)
            outcomes));
    outcomes
  in
  ignore (check_skip sleep (Some (Sleep Sleep1)) Fast_asleep 1.);
  ignore (check_skip (Some (Sleep Sleep1)) None Fast_asleep 1.);
  ignore (check_skip (Some Paralysis) (Some Paralysis) Fully_paralyzed 0.25);
  let freeze = check_skip (Some Freeze) (Some Freeze) Frozen_solid 0.8 in
  let (PP starting) = starting_pp in
  check "the thaw branch clears freeze and uses the selected move"
    (close 0.2
       (chance
          (fun (after, _) ->
            let user = active_on after Player in
            user.condition = None && pp user slot = PP (starting - 1))
          freeze));
  let switched =
    round asleep (Switch_to TeamSlot2) (Switch_to TeamSlot2) |> certain
  in
  check "switching out pauses sleep"
    ((team_at (team_for switched.resulting_battle Player).members
        ~slot:TeamSlot1)
       .condition = sleep);
  let item =
    Use_item { bag_slot = BagSlot1; target = Pokemon_target TeamSlot1 }
  in
  let healed = round asleep item (Switch_to TeamSlot2) |> certain in
  let healed = active_on healed.resulting_battle Player in
  check "items work during sleep without advancing it"
    (hp healed > 10 && healed.condition = sleep)

let test_modifiers catalog =
  let before = battle catalog 6 9 in
  let action = Use_move MoveSlot3 in
  let reply = Use_move MoveSlot4 in
  let order battle =
    compare (order_key battle Player action) (order_key battle Opponent reply)
  in
  let drowsy = set before Player ~hp:120 ~condition:(Some Drowsiness) in
  check "paralysis and drowsiness reverse action order at equal priority"
    (order before > 0
    && order (set before Player ~hp:120 ~condition:(Some Paralysis)) < 0
    && order drowsy < 0);
  let damage_received battle =
    let after, _ = execute battle Opponent reply |> certain in
    hp (active_on battle Player) - hp (active_on after Player)
  in
  let expected = 1.33 *. float_of_int (damage_received before) in
  let actual = float_of_int (damage_received drowsy) in
  check "drowsiness multiplies damage by 1.33, subject to rounding"
    (abs_float (actual -. expected) < 1.)

let test_fractional_speed catalog =
  let battle =
    update_active (battle catalog 6 54) Player (fun pokemon ->
        { pokemon with condition = Some Drowsiness })
  in
  let action = Switch_to TeamSlot2 in
  let player_key = order_key battle Player action in
  let opponent_key = order_key battle Opponent action in
  check "a 25% speed reduction preserves fractional speed in the order key"
    (player_key.speed = (Speed 78, 3) && opponent_key.speed = (Speed 78, 0));
  check "a fractional speed advantage breaks the switch order tie"
    (match (round battle action action |> certain).events with
    | [
     Pokemon_switched { side = Player; _ };
     Pokemon_switched { side = Opponent; _ };
    ] ->
        true
    | _ -> false)

let test_residuals catalog =
  let battle = battle catalog 6 9 in
  let battle =
    set
      (set battle Player ~hp:100 ~condition:(Some Burn))
      Opponent ~hp:100 ~condition:(Some Poisoned)
  in
  let after = (finish_round battle []).resulting_battle in
  check "burn and poison subtract their declared fractions of maximum HP"
    (hp (active_on after Player) = 100 - (138 / 16)
    && hp (active_on after Opponent) = 100 - (139 / 8));
  let switched =
    round battle (Switch_to TeamSlot2) (Switch_to TeamSlot2) |> certain
  in
  List.iter
    (fun side ->
      check "benched burn and poison do not tick"
        (team_at (team_for switched.resulting_battle side).members
           ~slot:TeamSlot1
        = active_on battle side))
    [ Player; Opponent ];
  let last =
    set
      (set battle Player ~hp:1 ~condition:(Some Burn))
      Opponent ~hp:1 ~condition:(Some Poisoned)
  in
  check "simultaneous residual knockouts require both replacements"
    ((view (finish_round last []).resulting_battle).phase
   = Replacing Both_replacements);
  let remove_bench battle side =
    let team = team_for battle side in
    let faint pokemon = { pokemon with current_hp = HP 0 } in
    let members = team.members in
    let members =
      {
        members with
        member2 = faint members.member2;
        member3 = faint members.member3;
        member4 = faint members.member4;
        member5 = faint members.member5;
        member6 = faint members.member6;
      }
    in
    with_team battle side { team with members }
  in
  let last =
    finish_round (remove_bench (remove_bench last Player) Opponent) []
  in
  let draw = Draw Both_teams_fainted in
  check "both final residual knockouts occur before the draw is declared"
    ((view last.resulting_battle).phase = Finished draw
    && List.mem (Pokemon_fainted player) last.events
    && List.mem (Pokemon_fainted foe) last.events
    && List.hd (List.rev last.events) = Battle_ended draw)

let () =
  let catalog = load_catalog () in
  run_test_tt_main
    ("Battle status effects"
    >::: List.map
           (fun (name, test) -> name >:: fun _ -> test catalog)
           [
             ("sleep", test_sleep);
             ("move effects", test_move_effects);
             ("move attempts", test_move_attempts);
             ("speed and damage", test_modifiers);
             ("fractional speed", test_fractional_speed);
             ("residual damage", test_residuals);
           ])

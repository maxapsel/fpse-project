open Pokelab
open Types
open Battle
open OUnit2

let check = assert_bool

let catalog =
  let directory =
    if Sys.file_exists "../data/starter/species.csv" then "../data/starter"
    else "data/starter"
  in
  let csv name = Catalog.CsvPath (Filename.concat directory (name ^ ".csv")) in
  let files : Catalog.csv_files =
    {
      species_csv = csv "species";
      moves_csv = csv "moves";
      species_moves_csv = csv "species_moves";
      items_csv = csv "items";
      trainers_csv = csv "trainers";
    }
  in
  match Catalog.load_csv files with
  | Ok catalog -> catalog
  | Error _ -> failwith "Could not load the starter catalog"

let team first second first_item =
  let roster =
    {
      member1 = SpeciesID first;
      member2 = SpeciesID second;
      member3 = SpeciesID 9;
      member4 = SpeciesID 143;
      member5 = SpeciesID 54;
      member6 = SpeciesID 94;
    }
  in
  let bag =
    {
      item1 = ItemID first_item;
      item2 = ItemID "potion";
      item3 = ItemID "revive";
      item4 = ItemID "ether";
      item5 = ItemID "ether";
      item6 = ItemID "super-potion";
    }
  in
  match Team.create catalog { roster; bag } with
  | Ok team -> team
  | Error _ -> failwith "Could not create a regression team"

let battle ?(tie = false) ?(first_item = "potion") () =
  let player = team 3 6 first_item in
  let opponent = team (if tie then 3 else 25) 59 "potion" in
  Battle.create catalog ~player ~opponent

let member battle side slot = team_at (team_for battle side).members ~slot
let bag_entry battle slot = bag_at (team_for battle Player).bag ~slot

let update_reserve battle update =
  let team = team_for battle Player in
  let members = { team.members with member2 = update team.members.member2 } in
  with_team battle Player { team with members }

let set_reserve_hp battle hp =
  update_reserve battle (fun pokemon -> { pokemon with current_hp = HP hp })

let set_active_hp battle side hp =
  update_active battle side (fun pokemon -> { pokemon with current_hp = HP hp })

let pokemon_item bag_slot slot =
  Use_item { bag_slot; target = Pokemon_target slot }

let reserve_move_item bag_slot =
  Use_item
    {
      bag_slot;
      target = Move_target { pokemon_slot = TeamSlot2; move_slot = MoveSlot1 };
    }

let switch_reply = Switch_to TeamSlot2
let other_switch_reply = Switch_to TeamSlot3

let outcomes battle player_action opponent_action =
  match round_outcomes battle { player_action; opponent_action } with
  | Ok outcomes -> outcomes
  | Error _ -> failwith "Expected both actions to be legal"

let resolve battle player_action opponent_action =
  match outcomes battle player_action opponent_action with
  | [ { outcome; probability = 1. } ] -> outcome
  | _ -> failwith "Expected a deterministic outcome"

let rejects battle player_action =
  check "Illegal item appeared in legal_actions"
    (not (List.mem player_action (legal_actions battle ~side:Player)));
  let opponent_action =
    Switch_to (List.hd (bench (team_for battle Opponent)))
  in
  match round_outcomes battle { player_action; opponent_action } with
  | Error (Illegal_action { side = Player; attempted }) ->
      check "Wrong action reported in rejection" (attempted = player_action)
  | _ -> failwith "Expected the item's use to be rejected"

let test_hp_items () =
  let initial = battle () in
  let potion = pokemon_item BagSlot1 TeamSlot2 in
  rejects initial potion;
  rejects (set_reserve_hp initial 0) potion;
  let wounded = set_reserve_hp initial 100 in
  rejects wounded (reserve_move_item BagSlot1);
  let { resulting_battle = healed; events } =
    resolve wounded potion switch_reply
  in
  (match events with
  | Pokemon_switched { side = Opponent; _ } :: _ -> ()
  | _ -> failwith "Switch must resolve before the potion");
  let target = Pokemon_target TeamSlot2 in
  let potion_event =
    Item_used
      {
        user_side = Player;
        bag_slot = BagSlot1;
        item = ItemID "potion";
        target;
      }
  in
  let hp_event =
    HP_changed
      { pokemon = { side = Player; slot = TeamSlot2 }; new_hp = HP 120 }
  in
  check "Potion events should identify its slot and target"
    (List.mem potion_event events && List.mem hp_event events);
  check "Only the used bag slot should be consumed"
    (bag_entry healed BagSlot1 = Used (ItemID "potion")
    && bag_entry healed BagSlot2 = Available (ItemID "potion"));
  check "Healing should restore 20 HP and preserve the previous battle"
    ((member healed Player TeamSlot2).current_hp = HP 120
    && (member wounded Player TeamSlot2).current_hp = HP 100);
  rejects healed potion;
  let super_potion = pokemon_item BagSlot6 TeamSlot2 in
  let deep_wound = set_reserve_hp healed 40 in
  let amount =
    (resolve deep_wound super_potion other_switch_reply).resulting_battle
  in
  let capped =
    (resolve healed super_potion other_switch_reply).resulting_battle
  in
  check "Super Potion should restore its catalog amount up to maximum HP"
    ((member amount Player TeamSlot2).current_hp = HP 90
    && (member capped Player TeamSlot2).current_hp = HP 138);
  let near_fainting = set_active_hp initial Player 1 in
  let { events; _ } =
    resolve near_fainting (pokemon_item BagSlot1 TeamSlot1) (Use_move MoveSlot3)
  in
  let actions =
    List.filter
      (function Item_used _ | Move_used _ -> true | _ -> false)
      events
  in
  match actions with
  | [
   Item_used { user_side = Player; _ };
   Move_used { user = { side = Opponent; _ }; _ };
  ] ->
      ()
  | _ -> failwith "Item must resolve before a faster opponent's priority move"

let test_item_speed () =
  let wounded ~tie =
    let initial = battle ~tie () in
    set_active_hp (set_active_hp initial Player 70) Opponent 70
  in
  let potion = pokemon_item BagSlot1 TeamSlot1 in
  let use_order events =
    List.filter_map
      (function Item_used { user_side; _ } -> Some user_side | _ -> None)
      events
  in
  let { resulting_battle; events } =
    resolve (wounded ~tie:false) potion potion
  in
  check "The faster Pokémon should use its item first"
    (use_order events = [ Opponent; Player ]);
  List.iter
    (fun side ->
      check "Each side should receive its own potion"
        ((member resulting_battle side TeamSlot1).current_hp = HP 90))
    [ Player; Opponent ];
  let orders =
    outcomes (wounded ~tie:true) potion potion
    |> List.map (fun { outcome; probability } ->
        (probability, use_order outcome.events))
  in
  check "Equal-speed item users should have an equal chance of acting first"
    (List.sort compare orders
    = [ (0.5, [ Player; Opponent ]); (0.5, [ Opponent; Player ]) ])

let test_revive () =
  let initial = battle () in
  let revive = pokemon_item BagSlot3 TeamSlot2 in
  rejects (set_reserve_hp initial 100) revive;
  let knocked_out =
    update_reserve initial (fun pokemon ->
        {
          pokemon with
          current_hp = HP 0;
          maximum_hp = HP 139;
          condition = Some Burn;
        })
  in
  let revived = (resolve knocked_out revive switch_reply).resulting_battle in
  let reserve = member revived Player TeamSlot2 in
  check "Revive should round half HP down and preserve the target's condition"
    (reserve.current_hp = HP 69 && reserve.condition = Some Burn);
  check "A revived Pokémon should be available to switch in"
    (List.mem switch_reply (legal_actions revived ~side:Player));
  let one_hp_maximum =
    update_reserve knocked_out (fun pokemon ->
        { pokemon with maximum_hp = HP 1 })
  in
  let recovered =
    (resolve one_hp_maximum revive switch_reply).resulting_battle
  in
  check "A positive revival fraction must restore at least one HP"
    ((member recovered Player TeamSlot2).current_hp = HP 1)

let test_ether () =
  let initial = battle () in
  rejects initial (reserve_move_item BagSlot4);
  let depleted =
    update_reserve initial (fun pokemon ->
        let move1 = { pokemon.moves.move1 with remaining_pp = PP 13 } in
        { pokemon with current_hp = HP 0; moves = { pokemon.moves with move1 } })
  in
  rejects depleted (pokemon_item BagSlot4 TeamSlot2);
  let restored =
    (resolve depleted (reserve_move_item BagSlot4) switch_reply)
      .resulting_battle
  in
  let reserve = member restored Player TeamSlot2 in
  check "Ether should restore PP to the selected move on a fainted Pokémon"
    (reserve.moves.move1.remaining_pp = PP 23
    && reserve.moves.move2 = (member depleted Player TeamSlot2).moves.move2
    && reserve.current_hp = HP 0);
  let repeated =
    (resolve restored (reserve_move_item BagSlot5) other_switch_reply)
      .resulting_battle
  in
  check "Ether should cap restoration at the selected move's maximum PP"
    ((member repeated Player TeamSlot2).moves.move1.remaining_pp = PP 25)

let test_cures () =
  let cures =
    [
      ("burn-heal", Some Burn);
      ("ice-heal", Some Freeze);
      ("paralyze-heal", Some Paralysis);
      ("antidote", Some Poisoned);
      ("awakening", Some (Sleep Sleep2));
      ("wake-tonic", Some Drowsiness);
    ]
  in
  List.iter
    (fun (first_item, condition) ->
      let initial = battle ~first_item () in
      let initial =
        update_active initial Player (fun pokemon ->
            { pokemon with condition = Some Freeze })
      in
      let action = pokemon_item BagSlot1 TeamSlot2 in
      rejects initial action;
      let wrong_condition =
        if condition = Some Drowsiness then Some Poisoned else Some Drowsiness
      in
      let wrong =
        update_reserve initial (fun pokemon ->
            { pokemon with condition = wrong_condition })
      in
      rejects wrong action;
      let target_hp = if condition = Some Drowsiness then HP 0 else HP 138 in
      let symptomatic =
        update_reserve initial (fun pokemon ->
            { pokemon with condition; current_hp = target_hp })
      in
      let { resulting_battle; events } =
        resolve symptomatic action switch_reply
      in
      let reserve = member resulting_battle Player TeamSlot2 in
      check
        "A dedicated cure should remove only the targeted condition, even on a \
         fainted target"
        (reserve.condition = None
        && reserve.current_hp = target_hp
        && (member resulting_battle Player TeamSlot1).condition = Some Freeze);
      check "A cure should emit a condition change for the selected target"
        (List.mem
           (Condition_changed
              {
                pokemon = { side = Player; slot = TeamSlot2 };
                new_condition = None;
              })
           events))
    cures

let test_catalog () =
  let all = Catalog.all_items catalog in
  check "The catalog returns each starter item once"
    (List.length all = 10
    && List.length (List.sort_uniq compare all) = List.length all
    && List.for_all
         (fun item -> Catalog.item catalog item.Catalog.item_id = Some item)
         all)

let () =
  run_test_tt_main
    ("Battle items"
    >::: List.map
           (fun (name, test) -> name >:: fun _ -> test ())
           [
             ("catalog", test_catalog);
             ("HP recovery", test_hp_items);
             ("action order", test_item_speed);
             ("revival", test_revive);
             ("PP recovery", test_ether);
             ("cures", test_cures);
           ])

// From the repository root: dune build web/main.exe && node --test web/test.mjs
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { mkdtemp, readdir, readFile, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { item, itemArt, setCatalog, trainerInfo } from "./public/ui.js";
import { changeStep, createLab, labView } from "./public/lab.js";
import { typeIcon, conditionIcon } from "./public/emblems.js";
import { battleView } from "./public/battle.js";
import { typeHelp, typeMatchup } from "./public/type-guide.js";
import { setupView } from "./public/setup.js";
import { chosenTeam, createOptimizer, optimizerClick, optimizerView } from "./public/optimizer.js";
import { pickSpecies } from "./public/picker.js";
import { dexNumber, searchSpecies } from "./public/pokedex.js";
import { confirmation, saveCard } from "./public/saves.js";

test("the save card and confirmation distinguish empty, saved and unreadable slots", () => {
  const save = { opponentName: "Blue & Red", round: 2, difficulty: "easy", savedAt: 1700000000000 };
  const game = { opponentName: "Custom team", battle: { round: 5 } };
  assert.match(saveCard(null), /data-action="load" disabled/);
  assert.match(saveCard(undefined), /data-action="check-save"/);
  assert.match(saveCard(save), /Blue &amp; Red · Turn 02/);
  assert.match(saveCard(save, true), /Battle saved/);
  const warning = confirmation("save", save, game);
  assert.match(warning, /Custom team · Turn 05/);
  assert.match(warning, /Blue &amp; Red · Turn 02/);
  assert.match(warning, /autofocus>Cancel/);
  assert.match(confirmation("save", undefined, game), /any existing save/);
  assert.match(confirmation("load", save, game), /lose unsaved progress/);
});

async function startServer(t, data) {
  const socket = createServer().listen(0, "127.0.0.1");
  await once(socket, "listening");
  const { port } = socket.address();
  socket.close();
  await once(socket, "close");

  const saves = await mkdtemp(join(tmpdir(), "pokelab-test-"));
  const env = { ...process.env, PORT: String(port), POKELAB_SAVES: saves };
  if (data) env.POKELAB_DATA = data;
  else delete env.POKELAB_DATA; // Exercise the server default even if the shell overrides it.
  const server = spawn("_build/default/web/main.exe", {
    env,
    stdio: ["ignore", "ignore", "inherit"],
  });
  t.after(async () => {
    if (server.kill()) await once(server, "exit");
    await rm(saves, { recursive: true, force: true });
  });
  await once(server, "spawn");

  const origin = `http://127.0.0.1:${port}`;
  async function api(path, body, status = 200) {
    const response = await fetch(`${origin}/api/${path}`, body && {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
    });
    const result = await response.json();
    assert.equal(response.status, status, `${path} returned ${response.status} ${result?.error ?? ""}`);
    return result;
  }

  for (let i = 0; i < 100 && server.exitCode === null; i++) {
    const page = await fetch(origin).catch(() => null);
    if (page) {
      assert.equal(page.status, 200);
      assert.match(await page.text(), /app\.js/);
      return { api, saves };
    }
    await delay(30);
  }
  assert.fail("Dream failed to start");
}

test("team editing advances to empty slots and swaps existing picks without duplicates", () => {
  const roster = [6, null, 9, null, 3, 25];
  assert.equal(pickSpecies(roster, 1, 151), 3);
  assert.equal(pickSpecies(roster, 3, 9), 2);
  assert.deepEqual(roster, [6, 151, null, 9, 3, 25]);
  assert.equal(pickSpecies(roster, 2, 122), 3);
  assert.equal(pickSpecies(roster, 5, 6), 0);
  assert.deepEqual(roster, [25, 151, 122, 9, 3, 6]);
});

test("trainer cards resolve their portrait filenames", () => {
  const portraits = {
    Brock: "brock.png",
    Misty: "misty.png",
    "Lt. Surge": "surge.png",
    Erika: "erika.png",
    Koga: "koga.png",
    Sabrina: "sabrina.png",
    Blaine: "blaine.png",
    Giovanni: "giovanni.png",
    Lorelei: "lorelei.png",
    Bruno: "bruno.png",
    Agatha: "agatha.png",
    Lance: "lance.png",
    Blue: "blue.png",
    "Kanto Red": "red.png",
  };
  for (const [name, filename] of Object.entries(portraits)) {
    assert.ok(trainerInfo({ name }).sprite.includes(`/art/trainers/${filename}`), name);
  }
});

test("the full catalog supports browsing and editing the optimizer pool across pages", async t => {
  const { api } = await startServer(t);
  const catalog = await api("catalog");
  setCatalog(catalog);
  const types = new Set(catalog.species.flatMap(s => s.types));
  assert.equal(types.size, 15);
  for (const type of types) assert.match(typeIcon(type), /class="glyph type-icon"/);
  // Chart columns are attacking moves. Every species must agree with the
  // product of its individual defending types, including immunities.
  const chart = catalog.typeChart;
  assert.deepEqual(new Set(Object.keys(chart)), types);
  assert.equal(chart.fire.water, 2);
  assert.equal(chart.water.fire, 0.5);
  assert.equal(chart.grass.fire, 2);
  assert.equal(chart.water.grass, 2);
  for (const s of catalog.species) {
    for (const attack of types) {
      const factor = s.types.reduce((n, type) => n * chart[type][attack], 1);
      assert.equal(factor, s.multipliers[attack], attack + " vs " + s.name);
    }
  }
  assert.match(typeMatchup("water", "fire"), /2× Super effective/);
  assert.match(typeMatchup("fire", "water"), /0\.5× Not very effective/);
  assert.match(typeMatchup("ground", "flying"), /0× No effect/);
  assert.match(typeMatchup("ice", "normal"), /1× Neutral/);
  assert.match(labView(createLab("player"), "easy"), /glyph type-icon/);
  const ids = query => searchSpecies({ query }).map(s => s.id);
  for (const s of catalog.species) assert.deepEqual(ids(dexNumber(s.id)), [s.id]);
  assert.deepEqual(ids("25"), [25]);
  assert.deepEqual(ids("mr mime"), [122]);
  assert.deepEqual(ids("Farfetch'd"), [83]);
  assert.deepEqual(ids("Nidoran"), [29, 32]);
  assert.deepEqual(ids("Nidoran f"), [29]);
  assert.deepEqual(ids("missing"), []);
  const water = searchSpecies({ type: "water", sort: "hp" });
  assert.equal(water.length, 32);
  assert.equal(water[0].name, "Lapras");
  assert.ok(water.every(s => s.types.includes("water")));
  const iceBeam = searchSpecies({ type: "water", query: "ice beam" });
  assert.ok(iceBeam.length > 0 && iceBeam.length < water.length);
  assert.ok(iceBeam.every(s => s.moves.some(m => m.id === "ice-beam")));
  assert.equal(item("max-revive").description, "Revive at full HP");
  assert.equal(item("max-ether").description, "Restore all PP for one move");
  assert.equal(item("max-potion").description, "Restore all HP");
  assert.equal(item("potion").sprite, "potion.png");
  assert.equal(item("wake-tonic").sprite, "wake-tonic.png");
  assert.match(itemArt(item("wake-tonic")), /\/art\/items\/wake-tonic\.png/);

  const ui = createOptimizer();
  const click = opt => optimizerClick({ dataset: { opt } }, ui);
  ui.type = "water";
  await click("next");
  await click("only");
  assert.deepEqual(ui.pool, new Set(water.map(s => s.id)));
  ui.query = "ice beam";
  await click("exclude");
  assert.equal(ui.pool.size, water.length - iceBeam.length);
  await click("add");
  assert.equal(ui.pool.size, water.length);
  await click("reset");
  assert.equal(ui.page, 0);
  assert.equal(searchSpecies(ui).length, 151);
  assert.equal(ui.pool.size, water.length);
});

test("the default catalog supports full-pool optimization and battles with new species and items", async t => {
  const { api } = await startServer(t);
  const catalog = await api("catalog");
  setCatalog(catalog);
  const { species, items, trainers } = catalog;
  const pool = species.map(s => s.id);
  assert.deepEqual(pool, Array.from({ length: 151 }, (_, i) => i + 1));
  assert.ok(species.every(s => s.portrait === String(s.id)), "every Gen I portrait uses its Pokédex number");
  for (const s of species) {
    assert.equal(s.moves.length, 4, s.name);
    assert.equal(new Set(s.moves.map(m => m.id)).size, 4, s.name);
  }
  assert.equal(new Set(species.flatMap(s => s.moves.map(m => m.id))).size, 49);
  assert.equal(items.length, 14);
  assert.equal(trainers.length, 14);

  const player = {
    roster: [151, 1, 29, 32, 83, 122],
    bag: ["hyper-potion", "max-potion", "max-ether", "max-revive", "antidote", "burn-heal"],
  };
  const picker = labView(createLab("opponent"), "easy");
  const portraits = new Set();
  for (const trainer of trainers) {
    const { sprite, name } = trainerInfo(trainer);
    assert.ok(picker.includes(sprite), name);
    const path = sprite.match(/src="(\/art\/trainers\/[^"]+\.png)"/)[1];
    assert.ok((await readFile(join("web/public", path))).length > 0);
    portraits.add(path);
    const match = await api("start", { player, opponent: trainer, difficulty: "easy", opponentName: name });
    assert.deepEqual(match.battle.opponent.roster, trainer.roster);
    assert.deepEqual(match.battle.opponent.bag, trainer.bag);
  }
  assert.equal(portraits.size, 14);
  const { recommendations } = await api("recommend", { against: player, pool });
  assert.equal(recommendations.length, 3);
  const preview = optimizerView({ ...createOptimizer(), results: recommendations }, player);
  assert.equal(preview.match(/\/art\/pokemon\//g).length, 6 + 12 + 3 * 6);
  const trainerPreview = labView(createLab("opponent"), "easy");
  assert.equal(trainerPreview.match(/\/art\/pokemon\//g).length, 6);
  const game = await api("start", { player, opponent: recommendations[0], difficulty: "easy" });
  assert.deepEqual(game.battle.player.roster, player.roster);
  assert.deepEqual(game.battle.player.bag, player.bag);
  assert.deepEqual(game.battle.opponent.roster, recommendations[0].roster);
  const fight = battleView(game, "Opponent", {});
  assert.match(fight, /Earthquake/);
  assert.equal(fight.match(/glyph type-icon/g).length, 4);
  assert.equal(fight.match(/glyph condition-icon/g).length, 6);
  assert.equal(conditionIcon("healthy"), "");
  for (const status of ["burn", "freeze", "poison", "paralysis", "sleep2", "drowsy"]) {
    const affected = structuredClone(game);
    const side = affected.battle.player;
    side.members[side.active - 1][1] = status;
    const html = battleView(affected, "Opponent", {});
    assert.equal(html.match(/glyph condition-icon/g).length, 8);
    if (status === "sleep2") assert.match(html, /Sleep 2/);
  }
  assert.match(battleView(game, "Opponent", { tab: "bag" }), /Max Revive/);
  assert.match(battleView(game, "Opponent", { tab: "bag" }), /\/art\/items\/max-potion\.png/);
});

test("Pokélab web setup, legal actions and save continuity", async t => {
  const { api, saves } = await startServer(t, "data/starter");

  assert.equal(await api("save"), null);
  await api("load", undefined, 400);
  const catalog = await api("catalog");
  setCatalog(catalog);
  const { trainers, species } = catalog;
  const blue = trainers.find(trainer => trainer.id === "kanto-blue");
  const manual = { roster: [143, 6, 9, 25, 54, 94], bag: Array(6).fill("potion") };
  const pool = species.map(p => p.id).filter(id => id !== 59);
  await api("recommend", { against: blue, pool: pool.slice(0, 5) }, 400);
  assert.deepEqual(catalog.difficulties, ["easy", "medium", "hard"]);
  await api("start", { player: manual, opponent: blue, difficulty: "expert" }, 400);
  const hard = await api("start", { player: manual, opponent: blue, difficulty: "hard" });
  assert.equal(hard.difficulty, "hard");
  const firstMove = hard.actions.find(action => action.type === "move");
  const afterHard = await api("action", { game: hard, action: firstMove });
  assert.equal(afterHard.battle.round, hard.battle.round + 1);
  for (const against of [manual, blue]) {
    const lab = createLab(against === manual ? "player" : "opponent");
    assert.doesNotMatch(labView(lab, "medium"), /data-mode="optimize"/);
    changeStep(lab, 2);
    assert.match(labView(lab, "medium"), /data-mode="optimize"/);
    const { recommendations } = await api("recommend", { against, pool });
    assert.equal(recommendations.length, 3);
    lab.optimizer.results = recommendations;
    await optimizerClick({ dataset: { opt: "select" }, value: "1" }, lab.optimizer);
    const team = chosenTeam(lab.optimizer);
    assert.deepEqual(team.roster, recommendations[1].roster);
    await optimizerClick({ dataset: { opt: "clear" } }, lab.optimizer);
    assert.equal(chosenTeam(lab.optimizer), null);
    assert.equal(new Set(team.roster).size, 6);
    assert.ok(team.roster.every(id => pool.includes(id)));
    const [player, opponent] = against === manual ? [manual, team] : [team, blue];
    const game = await api("start", {
      player, opponent, difficulty: "medium", opponentName: opponent.name ?? "Custom",
    });
    assert.deepEqual(game.battle.player.roster, player.roster);
    assert.deepEqual(game.battle.opponent.roster, opponent.roster);
  }

  // Charizard acts before Blastoise, so the first attack always hits a water type.
  const duel = await api("start", {
    player: { ...manual, roster: [6, 9, 25, 54, 94, 143] },
    opponent: { ...manual, roster: [9, 6, 25, 54, 94, 143] }, difficulty: "easy",
  });
  assert.equal(Object.keys(catalog.typeChart).length, 15, "the starter guide includes every type");
  const setup = setupView({ first: "player", difficulty: "hard" }, null);
  for (const difficulty of catalog.difficulties) {
    const help = typeHelp[difficulty];
    assert.ok(setup.includes(help.description));
    assert.equal(help.guide, difficulty !== "hard");
    const fight = battleView({ ...duel, difficulty }, "Opponent", {});
    assert.match(fight, /Flamethrower/);
    assert.match(fight, /90 power · 100% accuracy/);
    if (difficulty === "easy") assert.match(fight, /0\.5× Not very effective/);
    else assert.doesNotMatch(fight, /class="type-effect"/);
  }
  const switched = structuredClone(duel);
  switched.battle.opponent.active = 5; // Gengar is immune to Normal attacks.
  assert.equal(battleView(switched, "Opponent", {}).match(/0× No effect/g).length, 2);
  switched.battle.player.active = 3; // Thunder Wave is a status move.
  assert.equal(battleView(switched, "Opponent", {}).match(/class="type-effect"/g).length, 3);
  const turn = await api("action", { game: duel, action: { type: "move", slot: 2 } });
  const arena = battleView(turn, "Opponent", {});
  assert.match(arena, /Charizard used Flamethrower/);
  assert.match(arena, /Not very effective/);

  const lastHit = structuredClone(duel);
  lastHit.battle.opponent.members.forEach((member, i) => { member[0] = i === 0 ? 1 : 0; });
  lastHit.battle.player.members[5][0] = 0;
  const won = await api("action", { game: lastHit, action: { type: "move", slot: 2 } });
  assert.equal(won.battle.phase, "player-won");
  const victory = battleView(won, "Blue", {});
  assert.match(victory, /Victory!/);
  assert.match(victory, /Indigo Plateau · Single battle/);
  assert.match(battleView(won, "Misty", {}), /Cerulean City · Single battle/);
  assert.doesNotMatch(battleView(won, "Custom team", {}), /Indigo Plateau/i);
  assert.doesNotMatch(battleView(duel, "Optimized team", {}), /Indigo Plateau/i);
  assert.match(victory, /You defeated Blue/);
  assert.match(victory, /5 \/ 6 remaining/);
  assert.match(victory, /Charizard used Flamethrower/);
  assert.match(victory, /data-action="rematch"/);
  assert.match(victory, /data-action="setup"/);
  assert.doesNotMatch(victory, /data-command/);
  const rematch = await api("start", {
    player: won.battle.player, opponent: won.battle.opponent, difficulty: won.difficulty,
  });
  assert.deepEqual(rematch.battle.player.members, duel.battle.player.members);
  assert.deepEqual(rematch.battle.opponent.members, duel.battle.opponent.members);

  const initial = await api("start", {
    player: manual, opponent: blue, difficulty: "easy", opponentName: "Blue",
  });
  await api("action", { game: initial, action: { type: "switch", slot: 1 } }, 400);
  const move = initial.actions.find(a => a.type === "move");
  const game = await api("action", { game: initial, action: move });
  assert.equal(game.battle.round, 2);
  assert.ok(game.history.length > 0);
  // All four of Blue's opening moves damage Snorlax, making a potion legal.
  const potion = game.actions.find(a => a.type === "item");
  const healed = await api("action", { game, action: potion });
  assert.deepEqual(healed.battle.player.used, [potion.slot]);

  const path = join(saves, "latest.json");
  const summary = await api("save", { game });
  const { savedAt } = summary;
  assert.ok(Number.isSafeInteger(savedAt) && savedAt > 0);
  assert.deepEqual(summary, { round: 2, difficulty: "easy", opponentName: "Blue", savedAt, roster: manual.roster });
  for (const html of [saveCard(summary), confirmation("load", summary, game), confirmation("save", summary, game)]) {
    const portraits = Array.from(html.matchAll(/\/art\/pokemon\/(\d+)\.png/g), match => Number(match[1]));
    assert.deepEqual(portraits, manual.roster);
  }
  assert.doesNotMatch(saveCard({ ...summary, roster: [999] }), /saved-team/);
  assert.deepEqual(await api("save"), summary);
  const snapshot = await readFile(path, "utf8");
  const { actions, ...session } = game;
  assert.deepEqual(JSON.parse(snapshot), { ...session, savedAt });

  await api("save", { game: { ...healed, rng: "invalid" } }, 400);
  assert.equal(await readFile(path, "utf8"), snapshot);
  const loaded = await api("load");
  assert.deepEqual(loaded, game);
  assert.equal(battleView(loaded, "Blue", {}), battleView(game, "Blue", {}));
  const action = actions.find(a => a.type === "switch");
  const next = await api("action", { game, action });
  assert.equal(next.battle.player.active, action.slot);
  assert.deepEqual(await api("action", { game: loaded, action }), next);

  const updated = await api("save", { game: healed });
  assert.deepEqual(await readdir(saves), ["latest.json"]);
  assert.equal(updated.round, healed.battle.round);
  assert.deepEqual(await api("save"), updated);
  assert.deepEqual(await api("load"), healed);

  // At 1 HP, Snorlax faints to any of Blue's opening moves.
  const fragile = structuredClone(initial);
  fragile.battle.player.members[0][0] = 1;
  const lastStand = structuredClone(fragile);
  lastStand.battle.player.members.slice(1).forEach(member => { member[0] = 0; });
  const lost = await api("action", { game: lastStand, action: move });
  assert.equal(lost.battle.phase, "opponent-won");
  const loss = battleView(lost, "Custom team", {});
  assert.match(loss, /Defeat<\/h1>/);
  assert.match(loss, /You lost to Custom team/);
  assert.match(loss, /0 \/ 6 remaining/);
  assert.match(loss, /data-action="rematch"/);
  assert.match(loss, /Battle log/);
  assert.doesNotMatch(loss, /Indigo Plateau|Your winning team|data-command/i);
  const fainted = await api("action", { game: fragile, action: move });
  assert.equal(fainted.battle.phase, "replace-player");
  await api("save", { game: fainted });
  const resumed = await api("load");
  assert.deepEqual(resumed, fainted);
  const replacementView = battleView(resumed, "Blue", {});
  assert.match(replacementView, /Choose a replacement/);
  assert.match(replacementView, /Your team<\/h2>\s*<div class="quick-switch"/);
  const cards = Array.from(replacementView.matchAll(/class="switch-art"><img[^>]+pokemon\/(\d+)\.png/g));
  assert.deepEqual(cards.map(match => Number(match[1])), resumed.battle.player.roster);
  const replacement = resumed.actions.find(a => a.type === "replace");
  const replaced = await api("action", { game: resumed, action: replacement });
  assert.equal(replaced.battle.player.active, replacement.slot);

  const incompatible = JSON.parse(await readFile(path, "utf8"));
  incompatible.battle.player.roster[0] = -1;
  for (const contents of ["{", JSON.stringify(incompatible)]) {
    await writeFile(path, contents);
    await api("save", undefined, 400);
    await api("load", undefined, 400);
  }
});

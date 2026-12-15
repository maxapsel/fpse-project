// From the repository root: dune build web/main.exe && node --test web/test.mjs
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { mkdtemp, readdir, rm } from "node:fs/promises";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { setCatalog } from "./public/ui.js";
import { changeStep, createLab, labView } from "./public/lab.js";
import { battleView } from "./public/battle.js";
import { chosenTeam, optimizerClick } from "./public/optimizer.js";

async function startServer(t, saves) {
  const socket = createServer().listen(0, "127.0.0.1");
  await once(socket, "listening");
  const { port } = socket.address();
  socket.close();
  await once(socket, "close");

  const server = spawn("_build/default/web/main.exe", {
    env: { ...process.env, PORT: String(port), POKELAB_DATA: "data/starter", POKELAB_SAVES: saves },
    stdio: ["ignore", "ignore", "inherit"],
  });
  t.after(async () => {
    if (server.kill()) await once(server, "exit");
    await rm(saves, { recursive: true, force: true });
  });
  await once(server, "spawn");

  const origin = `http://127.0.0.1:${port}`;
  for (let i = 0; i < 100 && server.exitCode === null; i++) {
    const page = await fetch(origin).catch(() => null);
    if (page) {
      assert.equal(page.status, 200);
      assert.match(await page.text(), /app\.js/);
      return origin;
    }
    await delay(30);
  }
  assert.fail("Dream failed to start");
}

test("Pokélab web setup, legal actions and save continuity", async t => {
  const saves = await mkdtemp(join(tmpdir(), "pokelab-test-"));
  const origin = await startServer(t, saves);
  async function api(path, body, status = 200) {
    const response = await fetch(`${origin}/api/${path}`, body && {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
    });
    const result = await response.json();
    assert.equal(response.status, status, `${path} returned ${response.status} ${result?.error ?? ""}`);
    return result;
  }

  assert.equal(await api("save"), null);
  const catalog = await api("catalog");
  setCatalog(catalog);
  const { trainers, species } = catalog;
  const blue = trainers.find(trainer => trainer.id === "kanto-blue");
  const manual = { roster: [143, 6, 9, 25, 54, 94], bag: Array(6).fill("potion") };
  const pool = species.map(p => p.id).filter(id => id !== 59);
  await api("recommend", { against: blue, pool: pool.slice(0, 5) }, 400);
  await api("start", { player: manual, opponent: blue, difficulty: "hard" }, 400);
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
  const turn = await api("action", { game: duel, action: { type: "move", slot: 2 } });
  const arena = battleView(turn, "Opponent", {});
  assert.match(arena, /Charizard used Flamethrower/);
  assert.match(arena, /Not very effective/);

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

  const summary = await api("save", { game });
  assert.equal(summary.round, 2);
  assert.deepEqual(await api("save"), summary);
  assert.ok((await readdir(saves)).length > 0);
  const loaded = await api("load");
  assert.deepEqual(loaded, game);
  assert.equal(battleView(loaded, "Blue", {}), battleView(game, "Blue", {}));
  const action = game.actions.find(a => a.type === "switch");
  const next = await api("action", { game, action });
  assert.equal(next.battle.player.active, action.slot);
  assert.deepEqual(await api("action", { game: loaded, action }), next);
});

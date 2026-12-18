import { api, catalog, escape, setCatalog } from "./ui.js";
import { setupView, nextLabel } from "./setup.js";
import { confirmation } from "./saves.js";
import {
  changeStep, chooseMode, createLab, currentMode, currentSide, labView,
  opponentName, ready, team, trainerRows,
} from "./lab.js";
import { openPicker } from "./picker.js";
import { optimizerClick, optimizerInput } from "./optimizer.js";
import { battleView, battleClick } from "./battle.js";
import { openTypeGuide, typeHelp } from "./type-guide.js";

const main = document.querySelector("main");
const dialog = document.querySelector("dialog");
const message = document.querySelector("#message");
const guideButton = document.querySelector("[data-action=type-guide]");
const settings = { first: "player" };
let screen = "setup";
let lab, game, saved;
let unsaved = false;
let battleUI = {};
let busy = false;

function notify(error) {
  const text = error instanceof TypeError ? "Cannot reach Pokélab. Check the server and try again." : error.message;
  message.innerHTML = `${escape(text)}<button data-action="dismiss" aria-label="Dismiss">×</button>`;
  message.hidden = false;
}

function updateGuide() {
  // A resumed battle can have a different difficulty from the next game.
  const difficulty = screen === "battle" ? game.difficulty : settings.difficulty;
  guideButton.hidden = !typeHelp[difficulty].guide;
}

function render(justSaved = false) {
  updateGuide();
  const active = document.activeElement;
  const focused = main.contains(active) && active.matches(":focus-visible")
    ? [...main.querySelectorAll("button")].indexOf(active) : -1;
  document.querySelectorAll("nav button").forEach(button => {
    if (button.dataset.action === screen) button.setAttribute("aria-current", "page");
    else button.removeAttribute("aria-current");
  });
  main.className = screen;
  if (screen === "lab" && currentMode(lab) === "optimize") main.classList.add("optimizing");
  main.innerHTML = screen === "setup" ? setupView(settings, saved, justSaved)
    : screen === "lab" ? labView(lab, settings.difficulty)
    : battleView(game, game.opponentName, battleUI);
  if (focused >= 0) main.querySelectorAll("button")[focused]?.focus({ preventScroll: true });
}

function show(page, justSaved = false) {
  screen = page;
  render(justSaved);
  window.scrollTo(0, 0);
  const target = justSaved ? main.querySelector(".saved") : main;
  target.focus({ preventScroll: true });
  if (justSaved) target.scrollIntoView({ block: "nearest" });
}

function showGame(next, loaded = false) {
  game = next;
  unsaved = !loaded;
  battleUI = {};
  show("battle");
}

async function checkSave() {
  try {
    saved = await api("save");
  } catch (error) {
    saved = undefined;
    notify(error);
  }
}

async function loadGame() {
  try {
    showGame(await api("load"), true);
  } catch (error) {
    await checkSave();
    render();
    throw error;
  }
}

function askToReplace(action) {
  dialog.innerHTML = confirmation(action, saved, game);
  dialog.showModal();
}

async function start() {
  const player = team(lab, "player");
  const opponent = team(lab, "opponent");
  if (!ready(player) || !ready(opponent)) {
    show("lab");
    throw new Error("Choose both teams before starting a battle.");
  }
  showGame(await api("start", { player, opponent, opponentName: opponentName(lab), difficulty: settings.difficulty }));
}

async function labClick(button) {
  const data = button.dataset;
  const selection = lab[currentSide(lab)];
  if (data.browse !== undefined) return openPicker(selection, "roster");
  if (data.pick !== undefined) return openPicker(selection, "roster", Number(data.pick));
  if (data.bag !== undefined) return openPicker(selection, "bag", Number(data.bag));
  if (data.mode) await chooseMode(lab, data.mode);
  if (data.remove !== undefined) selection.roster[Number(data.remove)] = null;
  if (data.trainer !== undefined) lab.trainer = lab.trainers[Number(data.trainer)];
  if (data.opt) await optimizerClick(button, lab.optimizer, team(lab, lab.first));
  if (!dialog.open) render();
}

async function click(button) {
  const { action } = button.dataset;
  const confirmed = button.hasAttribute("data-confirm");
  if (action === "retry") return initialize();
  if (!lab) return;
  if (!confirmed && unsaved && (action === "load" || action === "start")) {
    return askToReplace(action);
  }
  switch (action) {
    case "dismiss": return;
    case "type-guide":
      if (!guideButton.hidden) openTypeGuide(dialog);
      return;
    case "setup":
      if (game && !game.actions.length) game = null;
      await checkSave();
      return show("setup");
    case "check-save":
      await checkSave();
      return render();
    case "begin":
      lab = createLab(settings.first);
      return show("lab");
    case "lab": return show("lab");
    case "battle":
      if (game) return show("battle");
      if (screen === "setup" && saved) return loadGame();
      return start();
    case "edit-first":
    case "confirm":
      changeStep(lab, action === "confirm" ? 2 : 1);
      return show("lab");
    case "start": return start();
    case "save":
      if (!confirmed) {
        await checkSave();
        if (saved !== null) return askToReplace("save");
      }
      saved = await api("save", { game });
      game = null;
      unsaved = false;
      return show("setup", true);
    case "load": return loadGame();
    case "rematch":
      return showGame(await api("start", {
        difficulty: game.difficulty, opponentName: game.opponentName,
        player: game.battle.player, opponent: game.battle.opponent,
      }));
  }
  if (screen === "lab") return labClick(button);
  if (screen === "battle") {
    const command = battleClick(button, battleUI);
    if (command) {
      game = await api("action", { game, action: command });
      unsaved = game.actions.length > 0;
      battleUI = {};
      if (!unsaved) return show("battle");
    }
    render();
  }
}

document.addEventListener("click", async event => {
  const button = event.target.closest("button, [data-action]");
  if (!button) return;
  if (button.closest("dialog")) {
    if (button.dataset.action === "close" || button.hasAttribute("data-confirm")) dialog.close("");
    if (!button.hasAttribute("data-confirm")) return;
  }
  event.preventDefault();
  if (busy || button.disabled) return;
  busy = true;
  message.hidden = true;
  document.body.setAttribute("aria-busy", "true");
  try {
    await click(button);
  } catch (error) {
    notify(error);
  } finally {
    busy = false;
    document.body.removeAttribute("aria-busy");
  }
});

dialog.addEventListener("close", () => {
  // A queued close event can arrive after the next guide or picker opens.
  if (dialog.open) return;
  if (dialog.returnValue === "picked") render();
  dialog.replaceChildren();
  dialog.returnValue = "";
});

main.addEventListener("change", ({ target }) => {
  if (target.name === "difficulty") {
    settings.difficulty = target.value;
    updateGuide();
  }
  if (target.name === "first") {
    settings.first = target.value;
    lab = createLab(settings.first);
    main.querySelector("[data-action=begin]").textContent = nextLabel(settings.first);
  }
});

main.addEventListener("input", ({ target }) => {
  if (target.name === "trainer") {
    lab.trainerSearch = target.value;
    main.querySelector(".trainer-list").innerHTML = trainerRows(lab);
  }
  if (target.closest(".pool-filters")) optimizerInput(target, lab.optimizer);
});

async function initialize() {
  try {
    setCatalog(await api("catalog"));
    if (catalog.species.length < 6 || !catalog.items.length) {
      throw new Error("The catalog needs at least six Pokémon and one item.");
    }
    settings.difficulty = catalog.difficulties.at(-1);
    lab = createLab(settings.first);
    await checkSave();
    render();
  } catch (error) {
    main.innerHTML = `<section class="startup"><h1>Couldn’t load Pokélab</h1>
      <p>${escape(error.message)}</p><button class="primary" data-action="retry">Try again</button></section>`;
  }
}

initialize();

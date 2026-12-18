import { typeIcon } from "./emblems.js";
import { art, catalog, escape, item, itemArt, pad, species, teamNames, titleCase, trainerInfo } from "./ui.js";
import { chosenTeam, createOptimizer, findTeams, optimizerView } from "./optimizer.js";

const otherSide = side => side === "player" ? "opponent" : "player";
export const currentSide = lab => lab.step === 1 ? lab.first : otherSide(lab.first);
export const currentMode = lab => lab.modes[currentSide(lab)];

function defaultTeam() {
  const preferred = [6, 9, 3, 25, 94, 143].filter(id => species(id));
  const roster = [...new Set([...preferred, ...catalog.species.map(s => s.id)])].slice(0, 6);
  const bag = [
    ["hyper-potion", "super-potion", "potion"], ["full-heal", "antidote"],
    ["revive"], ["ether"], ["burn-heal"], ["awakening"],
  ].map(options => options.find(id => item(id)) ?? catalog.items[0].id);
  return { roster, bag };
}

export function createLab(first) {
  const order = [
    "Blue", "Red", "Brock", "Misty", "Lt. Surge", "Erika", "Koga", "Sabrina",
    "Blaine", "Giovanni", "Lorelei", "Bruno", "Agatha", "Lance",
  ];
  const rank = trainer => {
    const index = order.indexOf(trainerInfo(trainer).name);
    return index === -1 ? order.length : index;
  };
  const trainers = [...catalog.trainers].sort((a, b) => rank(a) - rank(b));
  return {
    first, step: 1,
    modes: { player: "manual", opponent: trainers.length ? "trainer" : "manual" },
    player: defaultTeam(), opponent: defaultTeam(),
    trainers, trainer: trainers[0], trainerSearch: "",
    optimizer: createOptimizer(),
  };
}

export function team(lab, side) {
  switch (lab.modes[side]) {
    case "trainer": return lab.trainer;
    case "optimize": return chosenTeam(lab.optimizer);
    default: return lab[side];
  }
}

export function opponentName(lab) {
  if (lab.modes.opponent === "trainer") return trainerInfo(lab.trainer).name;
  return lab.modes.opponent === "optimize" ? "Optimized team" : "Custom team";
}

export function ready(selection) {
  return selection && selection.roster.filter(Boolean).length === 6 && selection.bag.length === 6;
}

export async function chooseMode(lab, mode) {
  if (currentMode(lab) === mode) return;
  if (mode === "optimize") {
    await findTeams(lab.optimizer, team(lab, lab.first));
  }
  lab.modes[currentSide(lab)] = mode;
}

export function changeStep(lab, step) {
  lab.step = step;
  if (step === 1) {
    // A change to the first six invalidates every ranking for the other side.
    if (lab.modes[otherSide(lab.first)] === "optimize") lab.modes[otherSide(lab.first)] = "manual";
    lab.optimizer = createOptimizer();
  }
}

function heading(lab, player, first, mode) {
  if (mode === "optimize") return player
    ? ["Build your best response.", `${lab.modes.opponent === "trainer" ? escape(opponentName(lab)) + "’s" : "The custom"} team is fixed. Pick your own six or find your strongest matchup.`]
    : ["Find your toughest matchup.", "Your six are fixed. Choose how to build your opponent’s team."];
  if (mode === "trainer") return first
    ? ["Set the challenge first.", "Choose a trainer or manually build a custom opponent. No optimization at this step."]
    : ["Choose your challenger.", "Your six are confirmed. Choose a trainer, build a custom team, or optimize your opponent."];
  if (player) return ["Your team. Your six picks.", first
    ? "Pick exactly six Pokémon by hand. Your opponent comes next."
    : "Your opponent is fixed. Pick six Pokémon yourself, or switch to the optimizer."];
  return ["Choose your opponent’s six.", first
    ? "Build a custom opponent manually. Your own team comes next."
    : "Your six are fixed. Choose six Pokémon manually for your opponent."];
}

function stepBar(lab, mode) {
  const first = lab.step === 1;
  const playerFirst = lab.first === "player";
  const left = playerFirst
    ? "Your team · " + (first ? "Manual selection" : "6 / 6 confirmed ✓")
    : "Opponent · " + (first ? (mode === "trainer" ? "Trainer or custom team" : "Custom team")
      : escape(opponentName(lab)) + " selected ✓");
  const right = playerFirst
    ? "Opponent · " + ({ manual: first ? "Trainer, custom or optimizer" : "Custom team",
      trainer: "Trainer, custom or optimizer", optimize: "Choose a team" })[mode]
    : "Your team · Manual or optimizer";
  return `<div class="step-bar">
    <button data-action="edit-first" ${first ? 'aria-current="step" disabled' : ""}>01  ${left}</button>
    <span ${first ? "" : 'aria-current="step"'}>02  ${right}</span>
  </div>`;
}

function modeTabs(player, first, mode) {
  if (player && first) return "";
  const tabs = player ? [["manual", "Pick six manually"]]
    : [["trainer", "Choose trainer"], ["manual", "Build custom team"]];
  if (!first) tabs.push(["optimize", player ? "Optimize my team" : "Optimize opponent"]);
  return `<div class="mode-tabs" role="group" aria-label="Team selection method">
    ${tabs.map(([value, label]) => `<button data-mode="${value}" aria-pressed="${value === mode}"
      ${value === "trainer" && !catalog.trainers.length ? "disabled" : ""}>${label}</button>`).join("")}
  </div>`;
}

export function labView(lab, difficulty) {
  const player = currentSide(lab) === "player";
  const first = lab.step === 1;
  const mode = currentMode(lab);
  const [title, lead] = heading(lab, player, first, mode);
  const content = mode === "trainer" ? trainerView(lab, first)
    : mode === "optimize" ? optimizerView(lab.optimizer, team(lab, lab.first), player ? opponentName(lab) : null)
    : manualView(lab, player, first);
  return `<div class="lab-heading">
    <p class="eyebrow">The team lab</p>
    <h1>${title}</h1>
    <p>${lead}</p>
    <span>${titleCase(difficulty)} difficulty</span>
  </div>
  ${stepBar(lab, mode)}
  ${modeTabs(player, first, mode)}
  ${content}`;
}

function nextButton(first, player, disabled = false) {
  const label = first ? (player ? "Choose opponent" : "Confirm opponent") : "Start battle";
  return `<button class="primary" data-action="${first ? "confirm" : "start"}" ${disabled ? "disabled" : ""}>${label} →</button>`;
}

const back = '<button class="link" data-action="setup">← Back to New Adventure</button>';

export function trainerRows(lab) {
  const query = lab.trainerSearch.trim().toLowerCase();
  return lab.trainers.map((trainer, index) => {
    const { name, sprite, place, role } = trainerInfo(trainer);
    if (!`${trainer.name} ${place} ${role}`.toLowerCase().includes(query)) return "";
    const selected = lab.trainer === trainer;
    return `<button class="trainer-row" data-trainer="${index}" aria-pressed="${selected}">
      <span class="sprite">${sprite}</span>
      <span><strong>${escape(name)}</strong>${place} · ${role}</span>
      <span>${selected ? "Selected ✓" : "View team →"}</span>
    </button>`;
  }).join("") || '<p class="empty">No matching trainers. Try another search.</p>';
}

function trainerView(lab, first) {
  const { name, place } = trainerInfo(lab.trainer);
  return `<div class="lab-columns trainers">
    <section>
      <h2>Search trainers</h2>
      <input class="lab-search" type="search" aria-label="Search trainers" name="trainer"
        value="${escape(lab.trainerSearch)}" placeholder="Search by name or location">
      <div class="trainer-list">${trainerRows(lab)}</div>
      <p>${first ? "No optimizer for the first team. Your opponent stays fixed in step 2."
        : "Prefer a custom challenge? Build six manually, or optimize an opponent against your six."}</p>
    </section>
    <aside class="guidance">
      <p class="eyebrow">Selected opponent</p>
      <h2>${escape(name)} · ${place}</h2>
      <p>${first ? "A preset trainer team. Confirm it before building your own team."
        : "A preset trainer team to challenge your confirmed six."}</p>
      <ol>${lab.trainer.roster.map((id, i) => `<li><span>${pad(i+1)}</span>${art(id)}${escape(species(id).name)}</li>`).join("")}</ol>
      <h3>${first ? "Your team comes next" : "Your team is confirmed"}</h3>
      <p>${first ? "Pick six manually, or optimize a full team from your chosen Pokémon pool."
        : teamNames(lab.player, true)}</p>
    </aside>
  </div>
  <div class="lab-actions">${back}${nextButton(first, false)}</div>`;
}

function slot(id, i) {
  const number = `<span class="slot-number">${pad(i+1)}</span>`;
  if (!id) return `<button class="slot vacant" data-pick="${i}">${number}＋ Add Pokémon</button>`;
  const { name, types, stats } = species(id);
  return `<div class="slot">
    <button class="member" data-pick="${i}" aria-label="Change ${escape(name)}, slot ${i+1}">
      ${number}
      <strong>${escape(name)}</strong>
      <span class="typing">${types.map(type =>
        `<span data-type="${escape(type)}">${typeIcon(type)}${escape(type)}</span>`).join("")}</span>
      <span>Lv. 50 · ${stats.hp} HP</span>
      <span class="artwork" data-type="${escape(types[0])}">${art(id)}</span>
    </button>
    <button class="remove" data-remove="${i}" aria-label="Remove ${escape(name)}">×</button>
  </div>`;
}

function guide(lab, player, first) {
  let title, suggestion, note;
  const trainer = escape(opponentName(lab));
  if (player) {
    title = first ? "Start with your favorites." : lab.modes.opponent === "trainer"
      ? `Build your answer to ${trainer}.` : "Build your best response.";
    suggestion = "Optimize your team from a pool you choose.";
    note = first ? "Your six picks stay fixed while you choose an opponent." : "Only your team changes. The opponent stays fixed.";
  } else {
    title = "Build the challenge by hand.";
    suggestion = "Switch to Optimize opponent to use a candidate pool.";
    note = first ? "Your opponent’s six stay fixed in the next step." : "Your original six remain unchanged.";
  }
  const next = first
    ? player ? "Next · Build your opponent" : "Next · Build your team"
    : player ? `Opponent locked · ${trainer}` : "Your team is confirmed";
  const help = first
    ? player ? "Choose a trainer<br>Build a custom team of six<br>Optimize an opponent against your six"
      : "Choose six Pokémon manually<br>Or select a candidate pool and find<br>the best teams against this opponent."
    : teamNames(team(lab, lab.first), true);
  return `<aside class="guidance">
    <p class="eyebrow">Step ${lab.step} of 2</p>
    <h2>${title}</h2>
    <p>Click a slot to change one pick or browse the Pokédex to edit all six. Slot 01 leads the team.</p>
    <div class="suggestion">
      <strong>${first ? "Manual selection only" : "Prefer a little help?"}</strong>
      <p>${first ? "The optimizer is not available for the first team." : suggestion}</p>
    </div>
    <p class="eyebrow">${next}</p>
    <p class="next-info">${help}</p>
    <p class="guide-note">${note}</p>
  </aside>`;
}

function manualView(lab, player, first) {
  const { roster, bag } = lab[currentSide(lab)];
  const count = roster.filter(Boolean).length;
  const owner = player ? "Your" : "Opponent’s";
  const summary = `${count} of 6 ${player ? "" : "opponent "}Pokémon selected`;
  const status = count !== 6 ? summary : first
    ? summary + (player ? " · Ready to choose an opponent" : " · Ready to build your team")
    : "Both teams ready · " + summary;
  return `<div class="lab-columns manual">
    <section>
      <div class="slot-head">
        <h2>${owner} Pokémon</h2><span>${count} / 6 selected</span>
        <button data-browse aria-haspopup="dialog">Browse all ${catalog.species.length} Pokémon ↗</button>
      </div>
      <div class="members">${roster.map(slot).join("")}</div>
      <div class="slot-head item-head">
        <h2>${owner} item bag</h2><span>${bag.length} / 6 items</span>
        <span>HP recovery · Status healing · Revive &amp; PP</span>
      </div>
      <div class="bag-slots">
        ${bag.map((id, i) => {
          const entry = item(id);
          return `<button data-bag="${i}" aria-label="Change ${escape(entry.name)}, item ${i+1}">
            ${itemArt(entry)}
            <span class="bag-item-info"><strong>${escape(entry.name)}</strong>
              <small>${escape(entry.description)}</small></span>
          </button>`;
        }).join("")}
      </div>
    </section>
    ${guide(lab, player, first)}
  </div>
  <div class="lab-actions"><p role="status">${status}</p>${nextButton(first, player, count !== 6)}</div>
  ${back}`;
}

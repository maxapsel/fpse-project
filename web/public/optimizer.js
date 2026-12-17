import { api, art, catalog, escape, item, itemArt, pad, species } from "./ui.js";
import { dexNumber, searchSpecies, typeSelect } from "./pokedex.js";

const pageSize = 12;
const allSpecies = () => new Set(catalog.species.map(s => s.id));

export function createOptimizer() {
  return { pool: allSpecies(), query: "", type: "", page: 0, results: [], selected: 0 };
}

export function chosenTeam(ui) {
  const result = ui.results[ui.selected];
  return result ? { roster: result.roster, bag: result.bag } : null;
}

export async function findTeams(ui, against) {
  if (ui.pool.size < 6) return;
  const { recommendations } = await api("recommend", { against, pool: [...ui.pool] });
  ui.results = recommendations;
  ui.selected = 0;
}

function rosterPreview(roster) {
  return `<ul class="roster-preview">${roster.map(id =>
    `<li>${art(id)}${escape(species(id).name)}</li>`).join("")}</ul>`;
}

function candidateList({ query, type, pool, page }) {
  const matches = searchSpecies({ query, type });
  const filtered = query.trim() || type;
  const start = page * pageSize;
  const visible = matches.slice(start, start + pageSize);
  const count = matches.length;
  const selected = matches.filter(s => pool.has(s.id)).length;
  return `<div class="pool-actions">
      <strong>${pool.size} / ${catalog.species.length} selected</strong>
      ${filtered ? `<button class="link" data-opt="reset">Clear filters</button>`
        : `<button class="link" data-opt="all">Select all ${count}</button>
           <button class="link" data-opt="clear">Clear</button>`}
    </div>
    ${filtered && count ? `<div class="pool-actions match-actions">
      <span>${count} ${count === 1 ? "match" : "matches"}</span>
      <button class="link" data-opt="only">Use only these</button>
      <button class="link" data-opt="add" ${selected === count ? "disabled" : ""}>Add</button>
      <button class="link" data-opt="exclude" ${!selected ? "disabled" : ""}>Remove</button>
    </div>` : ""}
    <div class="candidates">
      ${visible.map(({ id, name }) => `
        <button data-opt="candidate" value="${id}" aria-pressed="${pool.has(id)}">
          <span aria-hidden="true">${pool.has(id) ? "✓" : "○"}</span>
          ${art(id)}<strong>${escape(name)}</strong><small>${dexNumber(id)}</small>
        </button>`).join("")}
    </div>
    <div class="pool-actions">
      <span aria-live="polite">${count ? `${start + 1}–${start + visible.length} of ${count}` : "No matches"}</span>
      <button class="link" data-opt="previous" ${page === 0 ? "disabled" : ""}>Previous</button>
      <button class="link" data-opt="next" ${start + pageSize >= count ? "disabled" : ""}>Next →</button>
    </div>`;
}

function candidatePool(ui) {
  return `<section class="candidate-pool">
    <h2>Choose the candidate pool</h2>
    <p>Only checked Pokémon can appear in a result.</p>
    <div class="pool-filters">
      <input type="search" data-opt-search aria-label="Search candidates"
        placeholder="Name, #, type or move" value="${escape(ui.query)}">
      ${typeSelect(ui.type)}
    </div>
    <div data-opt-list>${candidateList(ui)}</div>
    <p class="pool-note">Select at least 6. Results are full teams of 6.</p>
  </section>`;
}

function rankings(ui, opponent) {
  const label = opponent ? `${escape(opponent)}’s six` : "your confirmed six";
  const teams = ui.results.length === 1 ? "Best team" : "Top 3 teams";
  return `<section class="rankings">
    <div class="rankings-heading">
      <h2>${teams} for ${opponent ? "you" : "your opponent"}</h2>
      ${ui.results.length ? '<button class="link" data-opt="score" aria-haspopup="dialog">View team score ↗</button>' : ""}
    </div>
    <p>Ranked against ${label} · ${ui.pool.size} candidates</p>
    ${ui.results.length ? ui.results.map(({ roster }, index) => {
      const selected = ui.selected === index;
      return `<article class="ranked-team${selected ? " selected" : ""}">
        <h3>
          <b>${pad(index + 1)}</b>${index === 0 ? "Best matchup" : "Alternative " + index}
          <button data-opt="select" value="${index}" aria-pressed="${selected}"
            aria-label="${selected ? "Selected team" : "Use team"} ${index + 1}">
            ${selected ? "Selected ✓" : "Use this team"}
          </button>
        </h3>
        ${rosterPreview(roster)}
      </article>`;
    }).join("") : `<p class="empty-ranking">${ui.pool.size < 6
      ? "Choose at least 6 Pokémon to build a team."
      : "Choose “Find teams” to rank this pool."}</p>`}
  </section>`;
}

export function optimizerView(ui, against, opponentName) {
  const selected = chosenTeam(ui);
  return `<div class="optimizer">
    <section class="locked-team">
      <div>
        <h2 class="eyebrow">${opponentName ? "Opponent · " + escape(opponentName) : "Your team"} · Locked</h2>
        ${rosterPreview(against.roster)}
      </div>
      <button class="link" data-action="edit-first">Edit ${opponentName ? "opponent" : "first team"} ↗</button>
    </section>
    <div class="optimizer-grid">
      ${candidatePool(ui)}
      ${rankings(ui, opponentName)}
      <button class="primary" data-opt="find" ${ui.pool.size < 6 ? "disabled" : ""}>Find teams →</button>
      <p>Re-run after changing the pool. ${opponentName ? "Your opponent stays fixed." : "The first team never changes."}</p>
    </div>
    <div class="optimizer-footer">
      <span aria-live="polite">${selected
        ? `${opponentName ? "Your team" : "Opponent"} selected · Ranked team ${pad(ui.selected + 1)} · 6 Pokémon`
        : "Find a team before starting the battle."}</span>
      <button class="primary" data-action="start" ${selected ? "" : "disabled"}>Use team &amp; start battle →</button>
    </div>
  </div>`;
}

function showScore(ui) {
  const result = ui.results[ui.selected];
  const dialog = document.querySelector("dialog");
  dialog.innerHTML = `<div class="score-details">
    <button data-action="close" aria-label="Close" autofocus>×</button>
    <p class="eyebrow">Ranked team ${pad(ui.selected + 1)}</p>
    <h2 id="dialog-title">Team score · ${result.score.toFixed(2)}</h2>
    ${rosterPreview(result.roster)}
    <dl>${result.contributions.map(({ factor, explanation, points }) => `
      <dt>${escape(factor)}<span>${points.toFixed(2)}</span></dt><dd>${escape(explanation)}</dd>
    `).join("")}</dl>
    <h3>Item bag</h3>
    <ul class="score-bag">${result.bag.map(id => {
      const entry = item(id);
      return `<li>${itemArt(entry)}${escape(entry.name)}</li>`;
    }).join("")}</ul>
  </div>`;
  dialog.returnValue = "";
  dialog.showModal();
}

export function optimizerInput(input, ui) {
  if (input.name === "type") ui.type = input.value;
  else ui.query = input.value;
  ui.page = 0;
  input.closest(".candidate-pool").querySelector("[data-opt-list]").innerHTML = candidateList(ui);
}

export async function optimizerClick(button, ui, against) {
  const id = Number(button.value);
  switch (button.dataset.opt) {
    case "find": return findTeams(ui, against);
    case "previous": ui.page--; return;
    case "next": ui.page++; return;
    case "select": ui.selected = id; return;
    case "score": return showScore(ui);
    case "reset": ui.query = ""; ui.type = ""; ui.page = 0; return;
    case "only": ui.pool = new Set(searchSpecies(ui).map(s => s.id)); break;
    case "add": searchSpecies(ui).forEach(s => ui.pool.add(s.id)); break;
    case "exclude": searchSpecies(ui).forEach(s => ui.pool.delete(s.id)); break;
    case "candidate":
      if (!ui.pool.delete(id)) ui.pool.add(id);
      break;
    case "all": ui.pool = allSpecies(); break;
    case "clear": ui.pool.clear(); break;
    default: return;
  }
  // Never start with a recommendation calculated for a different pool.
  ui.results = [];
}

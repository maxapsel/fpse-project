import { api, catalog, escape, item, pad, species, teamNames } from "./ui.js";

const pageSize = 12;
const allSpecies = () => new Set(catalog.species.map(s => s.id));

export function createOptimizer() {
  return { pool: allSpecies(), query: "", page: 0, results: [], selected: 0 };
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

function candidateList({ query, pool, page }) {
  const search = query.trim().toLowerCase();
  const matches = catalog.species.filter(s =>
    [s.name, s.id, ...s.types].join(" ").toLowerCase().includes(search)
  );
  const start = page * pageSize;
  const visible = matches.slice(start, start + pageSize);
  const count = matches.length;
  return `<div class="candidates">
      ${visible.map(({ id, name }) => `
        <button data-opt="candidate" value="${id}" aria-pressed="${pool.has(id)}">
          <span aria-hidden="true">${pool.has(id) ? "✓" : "○"}</span>${escape(name)}
        </button>`).join("")}
    </div>
    <div class="pool-actions">
      <span aria-live="polite">${count ? `${start + 1}–${start + visible.length} of ${count}` : "No matches"}</span>
      <button class="link" data-opt="previous" ${page === 0 ? "disabled" : ""}>Previous</button>
      <button class="link" data-opt="next" ${start + pageSize >= count ? "disabled" : ""}>Next →</button>
    </div>`;
}

function candidatePool(ui) {
  const count = catalog.species.length;
  return `<section class="candidate-pool">
    <h2>Choose the candidate pool</h2>
    <p>Only checked Pokémon can appear in a result.</p>
    <input type="search" data-opt-search aria-label="Search candidates"
      placeholder="Search all ${count} Pokémon" value="${escape(ui.query)}">
    <div class="pool-actions">
      <strong>${ui.pool.size} selected / ${count}</strong>
      <button class="link" data-opt="all">Select all ${count}</button>
      <button class="link" data-opt="clear">Clear</button>
    </div>
    <div data-opt-list>${candidateList(ui)}</div>
    <p class="pool-note">Select at least 6. Results are full teams of 6.</p>
  </section>`;
}

function rankings(ui, opponent) {
  const label = opponent ? `${escape(opponent)}’s six` : "your confirmed six";
  return `<section class="rankings">
    <div class="rankings-heading">
      <h2>${opponent ? "Top 3 teams for you" : "Top 3 opponent teams"}</h2>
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
        <ul>${roster.map(id => `<li>${escape(species(id).name)}</li>`).join("")}</ul>
      </article>`;
    }).join("") : `<p class="empty-ranking">${ui.pool.size < 6
      ? "Choose at least 6 Pokémon to build a team."
      : "Choose “Find top 3 teams” to rank this pool."}</p>`}
  </section>`;
}

export function optimizerView(ui, against, opponentName) {
  const selected = chosenTeam(ui);
  return `<div class="optimizer">
    <section class="locked-team">
      <div>
        <h2 class="eyebrow">${opponentName ? "Opponent · " + escape(opponentName) : "Your team"} · Locked</h2>
        <p>${teamNames(against, Boolean(opponentName))}</p>
      </div>
      <button class="link" data-action="edit-first">Edit ${opponentName ? "opponent" : "first team"} ↗</button>
    </section>
    <div class="optimizer-grid">
      ${candidatePool(ui)}
      ${rankings(ui, opponentName)}
      <button class="primary" data-opt="find" ${ui.pool.size < 6 ? "disabled" : ""}>Find top 3 teams →</button>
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
    <p>${teamNames(result)}</p>
    <dl>${result.contributions.map(({ factor, explanation, points }) => `
      <dt>${escape(factor)}<span>${points.toFixed(2)}</span></dt><dd>${escape(explanation)}</dd>
    `).join("")}</dl>
    <h3>Item bag</h3>
    <p>${result.bag.map(id => escape(item(id).name)).join(" · ")}</p>
  </div>`;
  dialog.returnValue = "";
  dialog.showModal();
}

export function optimizerInput(input, ui) {
  if (!input.hasAttribute("data-opt-search")) return;
  ui.query = input.value;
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

import { art, escape, pad, species, titleCase } from "./ui.js";

function matchup(name, round) {
  return `You vs. ${escape(name || "Opponent")} · Turn ${pad(round)}`;
}

function savedTeam(roster) {
  if (!Array.isArray(roster) || roster.length !== 6 || !roster.every(species)) return "";
  return `<ul class="saved-team" aria-label="Your saved team">${roster.map(id => {
    const name = escape(species(id).name);
    return `<li title="${name}" aria-label="${name}">${art(id)}</li>`;
  }).join("")}</ul>`;
}

function details(save) {
  const when = new Date(save.savedAt);
  const time = Number.isFinite(when.getTime())
    ? `Saved <time datetime="${when.toISOString()}">${when.toLocaleString([], { dateStyle: "medium", timeStyle: "short" })}</time>`
    : "Save time unavailable";
  return `<strong>${matchup(save.opponentName, save.round)}</strong>
    <span>${escape(titleCase(save.difficulty))} · ${time}</span>
    ${savedTeam(save.roster)}`;
}

// The server returns null for an empty slot. An unavailable preview is a
// separate state so a failed read never implies it's safe to overwrite.
export function saveCard(save, justSaved = false) {
  if (!save) {
    const unavailable = save === undefined;
    return `<section class="saved">
      <div>
        <p class="eyebrow">Saved battle</p>
        <h2>${unavailable ? "Couldn’t check your save" : "No saved battle yet"}</h2>
        <p>${unavailable ? "Try again to check for a battle on this server."
          : "Use Save &amp; exit during a battle to continue here."}</p>
      </div>
      ${unavailable ? '<button class="secondary" data-action="check-save">Try again</button>'
        : '<button class="secondary" data-action="load" disabled>Load game ↗</button>'}
    </section>`;
  }
  return `<section class="saved has-save" tabindex="-1" aria-labelledby="save-heading">
    <div>
      <h2 class="eyebrow" id="save-heading">${justSaved ? "Battle saved" : "Pick up where you left off"}</h2>
      ${details(save)}
    </div>
    <button class="primary" data-action="load">Load game ↗</button>
  </section>`;
}

export function confirmation(action, save, game) {
  const overwrite = action === "save";
  const current = matchup(game.opponentName, game.battle.round);
  const label = { save: "Replace &amp; exit", load: "Load game", start: "Start battle" }[action];
  const warning = overwrite
    ? `This server keeps one battle. Saving <b>${current}</b> will permanently replace ${save ? "the battle below" : "any existing save"}.`
    : `You’ll lose unsaved progress in <b>${current}</b>. You can return to Battle to save it first.`;
  return `<div class="save-confirm">
    <h2 id="dialog-title">${overwrite ? "Replace your saved battle?" : "Leave your current battle?"}</h2>
    <p>${warning}</p>
    ${action === "start" ? "" : save ? `<div>${details(save)}</div>`
      : "<p>Couldn’t check the previous save.</p>"}
    <footer>
      <button class="secondary" data-action="close" autofocus>Cancel</button>
      <button class="primary" data-action="${action}" data-confirm>${label}</button>
    </footer>
  </div>`;
}

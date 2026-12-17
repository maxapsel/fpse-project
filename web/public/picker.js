import { typeIcon } from "./emblems.js";
import { art, catalog, escape, item, itemArt, pad, species } from "./ui.js";
import { dexNumber, searchSpecies, typeSelect } from "./pokedex.js";

const stats = [
  ["hp", "HP"], ["attack", "Atk"], ["defense", "Def"],
  ["spAttack", "Sp. Atk"], ["spDefense", "Sp. Def"], ["speed", "Speed"],
];

function pokemonDetails({ id, name, types, moves, stats: values }, sort) {
  return `<span class="sprite">${art(id)}</span>
    <span class="pick-info">
      <span class="pick-name"><strong>${escape(name)}</strong> ${dexNumber(id)}
        ${types.map(type => `<span data-type="${escape(type)}">${typeIcon(type)}${escape(type)}</span>`).join("")}
      </span>
      <small>${escape(moves.map(move => move.name).join(" · "))}</small>
    </span>
    <span class="pick-stats">${stats.map(([key, label]) =>
      `<span${sort === key ? ' class="sorted"' : ""}>${label}<b>${values[key]}</b></span>`).join("")}
    </span>`;
}

function choices(matches, roster, draft, slot, sort) {
  return matches.map(entry => {
    const { id, name } = entry;
    const other = draft.indexOf(id);
    const selected = draft[slot] === id;
    const text = selected ? "Selected ✓" : roster && other !== -1
      ? (draft[slot] == null ? "Move " : "Swap ") + pad(other + 1) : "Choose →";
    const itemEntry = roster ? null : item(id);
    return `<button class="pick-option" data-choice="${escape(id)}" aria-pressed="${selected}">
      ${roster ? pokemonDetails(entry, sort)
        : `<span class="sprite">${itemArt(itemEntry)}</span>
          <span class="item-option-info"><strong>${escape(name)}</strong>
            <small>${escape(entry.description)}</small></span>`}
      <span>${text}</span>
    </button>`;
  }).join("") || '<p class="empty">No matches. Try another search or clear the filters.</p>';
}

// Moving a teammate into an empty slot leaves their original slot vacant.
export function pickSpecies(roster, slot, id) {
  const existing = roster.indexOf(id);
  if (existing !== -1) roster[existing] = roster[slot];
  roster[slot] = id;
  const empty = roster.indexOf(null);
  return empty === -1 ? (slot + 1) % roster.length : empty;
}

export function openPicker(team, kind, slot) {
  const dialog = document.querySelector("dialog");
  const roster = kind === "roster";
  // Opening the whole catalog stages a series of picks. A slot still takes one click.
  const multiple = roster && slot === undefined;
  const touch = matchMedia("(pointer: coarse)").matches;
  const draft = [...team[kind]];
  if (multiple) slot = Math.max(0, draft.indexOf(null));
  const title = multiple ? "Edit team" : roster ? "Choose a Pokémon" : "Choose an item";
  dialog.innerHTML = `<div class="picker ${roster ? "pokedex" : ""}">
    <div class="picker-head"><h2 id="dialog-title">${title}</h2>
      <button data-action="close" aria-label="Close">×</button>
    </div>
    <div class="picker-targets" role="group" aria-label="Choose a slot"></div>
    <div class="picker-filters">
      <input ${touch ? "" : "autofocus"} class="lab-search" type="search" aria-label="Search choices"
        placeholder="${roster ? "Name, number, type or move" : "Search by item or effect"}">
      ${roster ? `${typeSelect()}
        <select name="sort" aria-label="Sort Pokémon by">
          <option value="id">Pokédex #</option>
          <option value="name">Name A–Z</option>
          ${stats.map(([key, label]) => `<option value="${key}">Highest ${label}</option>`).join("")}
        </select>` : ""}
    </div>
    <div class="picker-summary">
      <span role="status"></span>
      <button class="link" data-reset>Clear filters</button>
    </div>
    <div class="picker-results"></div>
    ${multiple ? `<footer>
      <button class="link" data-clear>Clear team</button>
      <button class="secondary" data-action="close">Cancel</button>
      <button class="primary" data-apply>Apply team</button>
    </footer>` : ""}
  </div>`;

  const picker = dialog.querySelector(".picker");
  const search = picker.querySelector("input");
  const type = picker.querySelector("[name=type]");
  const sort = picker.querySelector("[name=sort]");
  const targets = picker.querySelector(".picker-targets");
  const results = picker.querySelector(".picker-results");
  const reset = picker.querySelector("[data-reset]");

  function updateResults() {
    const query = search.value.trim().toLowerCase();
    const matches = roster ? searchSpecies({ query, type: type.value, sort: sort.value })
      : catalog.items.filter(i => `${i.name} ${i.id} ${i.description}`.toLowerCase().includes(query));
    const noun = roster ? "Pokémon" : matches.length === 1 ? "item" : "items";
    picker.querySelector("[role=status]").textContent =
      `${matches.length} ${noun} · Choosing for slot ${pad(slot + 1)}${roster && slot === 0 ? " (lead)" : ""}`;
    reset.hidden = !query && !type?.value && (!sort || sort.value === "id");
    results.innerHTML = choices(matches, roster, draft, slot, sort?.value);
  }

  function updateTeam() {
    targets.innerHTML = draft.map((id, index) => `<button data-target="${index}" aria-pressed="${slot === index}">
      ${pad(index + 1)}<small>${id == null ? "Empty" : escape((roster ? species : item)(id).name)}</small>
    </button>`).join("");
    updateResults();
  }

  function apply() {
    team[kind] = draft;
    dialog.close("picked");
  }

  picker.oninput = () => {
    updateResults();
    results.scrollTop = 0;
  };
  picker.onclick = event => {
    const button = event.target.closest("button");
    if (!button || button.dataset.action === "close") return;
    event.stopPropagation();
    const data = button.dataset;
    if ("apply" in data) return apply();
    if ("reset" in data) {
      search.value = "";
      if (roster) {
        type.value = "";
        sort.value = "id";
      }
      results.scrollTop = 0;
    } else if ("target" in data) {
      slot = Number(data.target);
    } else if ("clear" in data) {
      draft.fill(null);
      slot = 0;
    } else if ("choice" in data) {
      if (roster) slot = pickSpecies(draft, slot, Number(data.choice));
      else draft[slot] = data.choice;
      if (!multiple) return apply();
    }
    updateTeam();
    if (!touch) {
      search.focus({ preventScroll: true });
      search.select();
    }
  };
  search.onkeydown = event => {
    if (event.key === "Enter" && !event.isComposing && results.childElementCount === 1) {
      results.querySelector("button")?.click();
    }
  };
  updateTeam();
  dialog.returnValue = "";
  dialog.showModal();
}

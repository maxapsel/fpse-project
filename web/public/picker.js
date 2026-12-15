import { art, catalog, escape, item, pad, species } from "./ui.js";

const dialog = document.querySelector("dialog");

function choices(team, kind, slot, query = "") {
  const roster = kind === "roster";
  const matches = (roster ? catalog.species : catalog.items).filter(entry =>
    [entry.name, entry.id, ...entry.types ?? []].join(" ").toLowerCase().includes(query.trim().toLowerCase())
  );
  return matches.map(entry => {
    const { id, name } = entry;
    const other = team[kind].indexOf(id);
    const selected = team[kind][slot] === id;
    const text = selected ? "Selected ✓" : roster && other !== -1 ? "Swap " + pad(other+1) : "Choose →";
    const details = roster ? `${entry.types.join(" / ")} · ${entry.stats.hp} HP` : entry.description;
    return `<button class="pick-option" data-choice="${escape(id)}" aria-pressed="${selected}">
      ${roster ? `<span class="sprite">${art(id)}</span>` : ""}
      <span><strong>${escape(name)}</strong>${escape(details)}
        ${roster ? `<small>${escape(entry.moves.map(move => move.name).join(" · "))}</small>` : ""}
      </span>
      <span>${text}</span>
    </button>`;
  }).join("") || '<p class="empty">No matches. Try a different search.</p>';
}

export function openPicker(team, kind, slot) {
  const roster = kind === "roster";
  const title = roster ? "Choose a Pokémon" : "Choose an item";
  dialog.innerHTML = `<div class="picker">
    <div class="picker-head"><h2 id="dialog-title">${title}</h2>
      <button data-action="close" aria-label="Close">×</button>
    </div>
    <div class="picker-targets">
      ${team[kind].map((id, index) => `<button data-target="${index}" aria-pressed="${slot === index}">
        ${pad(index+1)}<small>${id == null ? "Empty" : escape((roster ? species : item)(id).name)}</small>
      </button>`).join("")}
    </div>
    <input autofocus class="lab-search" type="search" aria-label="Search choices"
      placeholder="${roster ? "Search by name, number or type" : "Search items"}">
    <div class="picker-results">${choices(team, kind, slot)}</div>
  </div>`;

  const picker = dialog.querySelector(".picker");
  const search = picker.querySelector("input");
  const results = picker.querySelector(".picker-results");
  search.oninput = () => {
    results.innerHTML = choices(team, kind, slot, search.value);
    results.scrollTop = 0;
  };
  picker.onclick = event => {
    const target = event.target.closest("[data-target]");
    if (!target) return;
    slot = Number(target.dataset.target);
    picker.querySelectorAll("[data-target]").forEach(b => b.setAttribute("aria-pressed", b === target));
    results.innerHTML = choices(team, kind, slot, search.value);
  };
  results.onclick = event => {
    const option = event.target.closest("[data-choice]");
    if (!option) return;
    const id = roster ? Number(option.dataset.choice) : option.dataset.choice;
    const existing = team[kind].indexOf(id);
    if (roster && existing !== -1) team.roster[existing] = team.roster[slot];
    team[kind][slot] = id;
    dialog.close("picked");
  };
  dialog.returnValue = "";
  dialog.showModal();
}

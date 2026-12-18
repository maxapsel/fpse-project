import { typeIcon } from "./emblems.js";
import { catalog, titleCase } from "./ui.js";

export const typeHelp = {
  easy: { guide: true, moveLabels: true, description: "Type guide + move effectiveness labels" },
  medium: { guide: true, moveLabels: false, description: "Type guide only" },
  hard: { guide: false, moveLabels: false, description: "No type guide or move effectiveness labels" },
};

export function effectLabel(factor) {
  const label = factor === 0 ? "No effect" : factor < 1 ? "Not very effective"
    : factor > 1 ? "Super effective" : "Neutral";
  return `<span class="type-effect" data-factor="${factor}">${factor}× ${label}</span>`;
}

export function typeMatchup(attack, defense) {
  const factor = catalog.typeChart[defense][attack];
  const icon = type => `<span data-type="${type}">${typeIcon(type)}${titleCase(type)}</span>`;
  return `<strong>${icon(attack)} vs. ${icon(defense)}</strong>${effectLabel(factor)}`;
}

export function openTypeGuide(dialog) {
  if (!catalog.typeChart) {
    throw new Error("Restart the Pokélab server and refresh the page to load the type guide.");
  }
  const options = Object.keys(catalog.typeChart)
    .map(type => `<option value="${type}">${titleCase(type)}</option>`).join("");
  dialog.innerHTML = `<section class="type-guide">
    <div class="picker-head">
      <h2 id="dialog-title">Type guide</h2>
      <button data-action="close" aria-label="Close type guide">×</button>
    </div>
    <div class="matchup-controls">
      <label>Move type<select name="attack">${options}</select></label>
      <span aria-hidden="true">→</span>
      <label>Defending type<select name="defender">${options}</select></label>
    </div>
    <div class="matchup-result" aria-live="polite"></div>
  </section>`;
  const guide = dialog.querySelector(".type-guide");
  const attack = guide.querySelector("[name=attack]");
  const defense = guide.querySelector("[name=defender]");
  attack.value = "water";
  defense.value = "fire";
  function update() {
    guide.querySelector(".matchup-result").innerHTML = typeMatchup(attack.value, defense.value);
  }
  guide.onchange = update;
  update();
  dialog.showModal();
}

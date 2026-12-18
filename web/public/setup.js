import { catalog, titleCase } from "./ui.js";
import { saveCard } from "./saves.js";
import { typeHelp } from "./type-guide.js";

const difficulties = {
  easy: "Random legal moves",
  medium: "Greedy, one-turn evaluation",
  hard: "Depth-limited expectimax + heuristics",
};

export const nextLabel = first => first === "player" ? "Create my team →" : "Choose opponent →";

export function setupView({ difficulty, first }, save, justSaved = false) {
  const count = catalog.species.length;
  return `<div class="setup-intro">
      <p class="eyebrow">Your next challenge starts here</p>
      <h1>A classic battle. A smarter strategy.</h1>
      <p>Build your dream team. Find your edge. Make every turn count.</p>
    </div>
    <section class="showcase">
      <p class="eyebrow">${count} Pokémon. Endless possibilities.</p>
      <h2>Welcome back<br>to Kanto.</h2>
      <p class="sub">The original generation.<br>An entirely new game plan.</p>
      <div class="showcase-art"><img src="/art/pokemon/6.png" alt="Charizard"></div>
      <p class="showcase-foot"><span>GEN 1</span>Made for the strategist in you.</p>
    </section>
    ${saveCard(save, justSaved)}
    <section class="settings">
      <h2>Make it your battle</h2>
      <p>A little preparation goes a long way.</p>
      <fieldset>
        <legend><span>01</span>Choose your difficulty</legend>
        ${Object.entries(difficulties).map(([id, description]) => {
          const available = catalog.difficulties.includes(id);
          return `<label class="choice difficulty">
            <input type="radio" name="difficulty" value="${id}"
              ${difficulty === id ? "checked" : ""} ${available ? "" : "disabled"}>
            <span>
              <span class="difficulty-heading">${titleCase(id)}
                <span>${typeHelp[id].description}</span>
              </span>
              <small>${description}${available ? "" : " · Unavailable"}</small>
            </span>
          </label>`;
        }).join("")}
      </fieldset>
      <fieldset class="order">
        <legend><span>02</span>Who do you pick first?</legend>
        <div class="order-options">
          ${["player", "opponent"].map(side => `<label class="choice">
            <input type="radio" name="first" value="${side}" ${first === side ? "checked" : ""}>
            ${side === "player" ? "My team" : "Opponent"} first
          </label>`).join("")}
        </div>
      </fieldset>
      <p class="hints">
        My team first → manual six, then trainer, custom or optimizer.<br>
        Opponent first → trainer or custom, then manual six or optimizer.<br>
        Choose from all ${count} to find up to 3 teams of six.
      </p>
      <button class="primary" data-action="begin">${nextLabel(first)}</button>
    </section>
    <small class="credit">FAN-MADE CONCEPT</small>
    <small class="setup-note">No evolutions. Just ${count === 151 ? "the original 151" : "Kanto"}, a good team, and you.</small>`;
}

// Catalog IDs are the common keys shared by setup, the team lab and battles.
export let catalog;
let speciesIndex, itemIndex;

export function setCatalog(data) {
  catalog = data;
  speciesIndex = new Map(data.species.map(entry => [entry.id, entry]));
  itemIndex = new Map(data.items.map(entry => [entry.id, entry]));
}

export const species = id => speciesIndex.get(id);
export const item = id => itemIndex.get(id);
export const pad = number => String(number).padStart(2, "0");
export const titleCase = value => value.charAt(0).toUpperCase() + value.slice(1);

const entities = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" };
export const escape = value => String(value).replace(/[&<>"']/g, ch => entities[ch]);

const artwork = new Set(["charizard", "blastoise", "venusaur", "pikachu", "gengar", "snorlax"]);

function portrait(file, name) {
  return file
    ? `<img class="art" src="/art/${file}.png" alt="">`
    : `<span class="monogram" aria-hidden="true">${escape(name.slice(0, 2).toUpperCase())}</span>`;
}

export function art(id) {
  const name = species(id).name;
  const key = name.toLowerCase();
  return portrait(artwork.has(key) && key, name);
}

const trainers = {
  blue: ["Indigo Plateau", "Champion"],
  sabrina: ["Saffron City", "Psychic specialist"],
  koga: ["Fuchsia City", "Poison specialist"],
};

export function trainerInfo(trainer) {
  const name = trainer.name.replace(/^Kanto /i, "");
  const key = name.toLowerCase();
  const [place, role] = Object.hasOwn(trainers, key) ? trainers[key] : ["Kanto", "Trainer"];
  return { name, place, role, sprite: portrait(Object.hasOwn(trainers, key) && key, name) };
}

export function teamNames(team, wrap = false) {
  const names = team.roster.map(id => escape(species(id).name));
  return wrap ? names.slice(0, 3).join(" · ") + "<br>" + names.slice(3).join(" · ") : names.join(" · ");
}

export async function api(path, body) {
  const response = await fetch(`/api/${path}`, body === undefined ? {} : {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const result = await response.json();
  if (!response.ok) throw new Error(result.error || "The request failed. Try again.");
  return result;
}

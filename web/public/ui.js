import { emblem } from "./emblems.js";

// Catalog IDs are the common keys shared by setup, the team lab and battles.
export let catalog;
let speciesIndex, itemIndex;

// The full CSV uses 999 for a complete refill and fractions for revives.
function displayItem(entry) {
  const description = {
    "max-potion +999 HP": "Restore all HP",
    "max-ether +999 PP": "Restore all PP for one move",
    "max-revive Restore 1 HP": "Revive at full HP",
    "revive Restore 1/2 HP": "Revive at half HP",
  }[`${entry.id} ${entry.description}`];
  return description ? { ...entry, description } : entry;
}

export function setCatalog(data) {
  catalog = { ...data, items: data.items.map(displayItem) };
  speciesIndex = new Map(data.species.map(entry => [entry.id, entry]));
  itemIndex = new Map(catalog.items.map(entry => [entry.id, entry]));
}

export const species = id => speciesIndex.get(id);
export const item = id => itemIndex.get(id);
export const pad = number => String(number).padStart(2, "0");
export const titleCase = value => value.charAt(0).toUpperCase() + value.slice(1);

const entities = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" };
export const escape = value => String(value).replace(/[&<>"']/g, ch => entities[ch]);

export function itemArt(entry) {
  const image = entry.sprite
    ? `<img src="/art/items/${encodeURIComponent(entry.sprite)}" alt="">`
    : escape(entry.name.slice(0, 1).toUpperCase());
  return `<span class="item-icon" aria-hidden="true">${image}</span>`;
}

function portrait(folder, file, name) {
  return file
    ? `<img class="art" src="/art/${folder}/${file}.png" alt="">`
    : `<span class="monogram" aria-hidden="true">${escape(name.slice(0, 2).toUpperCase())}</span>`;
}

export function art(id) {
  const { name, types, portrait: file } = species(id);
  return file ? portrait("pokemon", encodeURIComponent(file), name) : emblem(types[0], id);
}

const trainers = {
  brock: ["Pewter City", "Rock specialist"],
  misty: ["Cerulean City", "Water specialist"],
  "lt. surge": ["Vermilion City", "Electric specialist", "surge"],
  erika: ["Celadon City", "Grass specialist"],
  koga: ["Fuchsia City", "Poison specialist"],
  sabrina: ["Saffron City", "Psychic specialist"],
  blaine: ["Cinnabar Island", "Fire specialist"],
  giovanni: ["Viridian City", "Ground specialist"],
  lorelei: ["Elite Four", "Ice specialist"],
  bruno: ["Elite Four", "Fighting specialist"],
  agatha: ["Elite Four", "Ghost specialist"],
  lance: ["Elite Four", "Dragon specialist"],
  blue: ["Indigo Plateau", "Champion"],
  red: ["Indigo Plateau", "Champion"],
};

export function trainerInfo(trainer) {
  const name = trainer.name.replace(/^Kanto /i, "");
  const key = name.toLowerCase();
  const known = Object.hasOwn(trainers, key);
  const [place, role, sprite] = known ? trainers[key] : ["Kanto", "Trainer"];
  return { name, place, role, sprite: portrait("trainers", known && (sprite ?? key), name) };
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

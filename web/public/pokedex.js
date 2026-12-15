import { catalog, escape, titleCase } from "./ui.js";

export const dexNumber = id => "#" + String(id).padStart(3, "0");

// Match both the catalog spelling and keyboard-friendly forms such as
// "mr mime", "farfetch'd", "nidoran f" and "double edge".
function normalize(text) {
  return text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "")
    .replaceAll("♀", "f").replaceAll("♂", "m").replace(/[\s.'’\-]/g, "");
}

export function searchSpecies({ query = "", type = "", sort = "id" }) {
  const text = normalize(query);
  const number = /^#?\d+$/.test(text) ? Number(text.replace("#", "")) : null;
  const byType = catalog.species.some(s => s.types.includes(text));
  const matches = catalog.species.filter(s => {
    if (type && !s.types.includes(type)) return false;
    if (!text || text === "#") return true;
    if (number !== null) return s.id === number;
    // "Psychic" is both a type and a move. The type dropdown always filters
    // the species itself, even when the search matches a move.
    if (byType) return s.types.includes(text) || s.moves.some(m => normalize(m.name) === text);
    return [s.name, ...s.types, ...s.moves.map(m => m.name)].some(value => normalize(value).includes(text));
  });
  if (sort === "name") matches.sort((a, b) => a.name.localeCompare(b.name, "en"));
  else if (sort !== "id") matches.sort((a, b) => b.stats[sort] - a.stats[sort] || a.id - b.id);
  return matches;
}

export function typeSelect(selected = "") {
  const types = new Set(catalog.species.flatMap(s => s.types));
  return `<select name="type" aria-label="Filter by type">
    <option value="">All types</option>
    ${[...types].sort().map(type => `<option value="${escape(type)}" ${type === selected ? "selected" : ""}>
      ${escape(titleCase(type))}</option>`).join("")}
  </select>`;
}

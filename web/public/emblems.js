// Each type has a 24-unit line drawing. The outer circle scales to its slot.
const paths = {
  normal: "M12 2 Q13 11 22 12 Q13 13 12 22 Q11 13 2 12 Q11 11 12 2Z",
  fire: "M9 21 C1 18 4 10 7 8 L9 12 Q13 8 10 2 Q17 5 17 12 L20 9 Q23 18 15 21 Q16 17 12 14 Q9 17 9 21Z",
  water: "M12 2 C10 6 5 10 5 14 A7 7 0 0 0 19 14 C19 10 14 6 12 2Z M9 14 Q9 17 12 17",
  electric: "M14 2 L4 14 H11 L9 22 L20 9 H13Z",
  grass: "M6 18 Q1 7 13 6 Q19 5 21 3 Q22 22 6 18Z M3 21 L15 10 M10 15 H15",
  ice: "M12 2 V22 M9 4 L12 7 L15 4 M9 20 L12 17 L15 20 M3 7 L21 17 M3 17 L21 7 M3 11 L7 9 L6 5 M3 13 L7 15 L6 19 M21 11 L17 9 L18 5 M21 13 L17 15 L18 19",
  fighting: "M8 17 L4 12 Q2 7 7 9 L9 11 V6 Q9 3 12 3 H16 Q21 3 21 9 V11 L18 17 V21 H8Z M8 17 H18 M13 3 V7 M17 4 V8",
  poison: "M8 3 H16 M10 3 V9 L4 18 Q3 21 6 21 H18 Q21 21 20 18 L14 9 V3 M7 14 Q10 12 13 14 T17 14 M12 17 H12.1",
  ground: "M2 17 L9 6 L13 12 L16 9 L22 17Z M6 21 H18 M6 11 L9 12 L12 11",
  flying: "M3 21 L16 8 M7 17 Q4 5 21 3 L20 9 L15 12 H19 Q16 19 7 17Z",
  psychic: "M2 12 Q12 -2 22 12 Q12 26 2 12Z M15 12 A3 3 0 1 1 9 12 A3 3 0 1 1 15 12Z",
  bug: "M6 12 A6 6 0 0 1 18 12 V15 A6 6 0 0 1 6 15Z M6 11 H18 M12 11 V21 M10 6 L8 3 M14 6 L16 3 M6 10 L3 8 M6 14 H3 M7 17 L4 20 M18 10 L21 8 M18 14 H21 M17 17 L20 20",
  rock: "M2 14 L7 5 L16 3 L22 13 L17 20 H6Z M2 14 L10 12 L16 3 M10 12 L17 20",
  ghost: "M4 21 V11 A8 8 0 0 1 20 11 V21 L16 18 L12 21 L8 18Z M9 10 V12 M15 10 V12",
  dragon: "M4 20 Q3 13 8 9 L4 7 L10 6 L13 2 L14 8 L21 13 L19 17 L13 15 Q10 17 11 21 M13 11 L14 12",
};

export function emblem(type, id) {
  const kind = Object.hasOwn(paths, type) ? type : "normal";
  return `<svg class="emblem" data-type="${kind}" viewBox="0 0 56 56" aria-hidden="true">
    <circle cx="28" cy="28" r="27" fill="var(--type-bg)" stroke="currentColor" stroke-opacity=".2"/>
    <path d="${paths[kind]}" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
    <text x="28" y="43" text-anchor="middle" fill="currentColor">#${String(Number(id)).padStart(3, "0")}</text>
  </svg>`;
}

const conditions = {
  burn: "M12 2C13 8 4 9 5 15a7 7 0 0 0 14 0c0-3-1-5-3-7l-1 4Q16 5 12 2Z M10 21Q8 18 12 14Q16 18 14 21",
  freeze: "M12 2v20M3 7l18 10M3 17 21 7M9 5l3 3 3-3M9 19l3-3 3 3M7 6v4l-4 1M17 18v-4l4-1M3 13l4 1v4M21 11l-4-1V6",
  paralysis: "M13 2 6 13h5l-1 9 8-12h-6Z M3 5l2 2M19 17l2 2",
  poison: "M7 17C1 14 3 3 12 3s11 11 5 14v4H7Z M10 18v3M14 18v3 M8 10a1.5 1.5 0 1 0 .01 0M16 10a1.5 1.5 0 1 0 .01 0",
  sleep: "M10 5A8 8 0 1 0 20 15 9 9 0 0 1 10 5Z M15 3h6l-6 6h6",
  drowsy: "M3 10Q12 20 21 10M6 13l-2 3M12 15v4M18 13l2 3M8 5h8",
};

function glyph(path, kind) {
  return `<svg class="glyph ${kind}" viewBox="0 0 24 24" aria-hidden="true" fill="none"
    stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
    <path d="${path}"/>
  </svg>`;
}

export function typeIcon(type) {
  return Object.hasOwn(paths, type) ? glyph(paths[type], "type-icon") : "";
}

export function conditionIcon(status) {
  const key = status.replace(/^sleep[1-3]$/, "sleep");
  return Object.hasOwn(conditions, key) ? glyph(conditions[key], "condition-icon") : "";
}

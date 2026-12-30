// Small helpers for the page.

// Makes a part of the page: make("button.wide", {type: "button"}, "Text", part…).
export function make(what, about = {}, ...inside) {
  const [name, ...classes] = what.split(".");
  const part = document.createElement(name);
  if (classes.length > 0) part.className = classes.join(" ");
  for (const [key, value] of Object.entries(about)) {
    if (key.startsWith("on")) part.addEventListener(key.slice(2), value);
    else if (value === true) part.setAttribute(key, "");
    else if (value !== false && value !== null) part.setAttribute(key, value);
  }
  part.append(...inside.filter((one) => one !== null));
  return part;
}

export const find = (id) => document.getElementById(id);

const SHAPES = {
  run: '<path d="M7 4.5v15l12-7.5z" fill="currentColor" stroke-linejoin="round"/>',
  stop: '<rect x="6" y="6" width="12" height="12" rx="2" fill="currentColor"/>',
  down: '<path d="m7 10 5 5 5-5"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  close: '<path d="m7 7 10 10M17 7 7 17"/>',
  share: '<path d="M12 15V4m0 0L8 8m4-4 4 4M6 12v7h12v-7"/>',
  save: '<path d="M12 4v11m0 0 4-4m-4 4-4-4M5 18v2h14v-2"/>',
  window: '<rect x="4" y="5" width="16" height="14" rx="3"/><path d="M4 9.5h16"/>',
  text: '<path d="M5 7h14M5 12h14M5 17h8"/>',
  wrong: '<path d="M12 4 3 19.5h18zM12 10v4.5"/><path d="M12 17h.01" stroke-width="2.4"/>',
  file: '<path d="M7 4h7l4 4v12H7zM14 4v4h4"/>',
};

export function icon(name) {
  const part = document.createElement("span");
  part.className = "icon";
  part.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" '
    + `stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${SHAPES[name]}</svg>`;
  return part;
}

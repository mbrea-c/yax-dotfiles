"use strict";

const byId = id => document.getElementById(id);
const palettes = JSON.parse(byId("palette-data").textContent);
const initialAnalyses = JSON.parse(byId("analysis-data").textContent);
initialAnalyses.forEach((analysis, index) => { palettes[index].analysis = analysis; });
const sourceData = JSON.parse(byId("sample-data").textContent);
for (const [index, pixels] of sourceData.samples) palettes[index].pixels = Uint8Array.from(pixels);
const served = sourceData.served && location.protocol === "http:" && location.hostname === "127.0.0.1";
let applying = false;
const axes = ["hue", "chroma", "lightness"];
const sliders = axes.map(axis => byId(axis + "-limit"));
const roleSelect = byId("limit-role");
function roleLimits(analysis) {
  return { ansi: analysis.limits, background: analysis.background_match.limits, foreground: analysis.foreground_match.limits };
}
const defaultLimits = sourceData.defaultLimits;
let selectedIndex = 0;
const ansiNames = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"];

function luminance(color) {
  const rgb = color.slice(1).match(/../g).map(value => {
    const component = parseInt(value, 16) / 255;
    return component <= 0.04045
      ? component / 12.92
      : ((component + 0.055) / 1.055) ** 2.4;
  });
  return rgb[0] * 0.2126 + rgb[1] * 0.7152 + rgb[2] * 0.0722;
}

function contrast(a, b) {
  const left = luminance(a);
  const right = luminance(b);
  return (Math.max(left, right) + 0.05) / (Math.min(left, right) + 0.05);
}

function color(value) {
  if (typeof value !== "string" || !/^#?[0-9a-f]{6}$/i.test(value)) {
    throw new Error("Each color needs six hexadecimal digits.");
  }
  return "#" + value.replace(/^#/, "").toLowerCase();
}

function parsePalette(palette) {
  if (!palette || typeof palette.name !== "string" ||
      !["light", "dark"].includes(palette.mode) ||
      !Array.isArray(palette.ansi) || palette.ansi.length !== 16) {
    throw new Error("A palette needs a name, light or dark mode, and 16 ANSI colors.");
  }
  const fields = {};
  if (palette.desktop !== undefined) {
    if (!palette.desktop || typeof palette.desktop !== "object" || Array.isArray(palette.desktop)) {
      throw new Error("Desktop colors must be a table of named colors.");
    }
    fields.desktop = Object.fromEntries(Object.entries(palette.desktop).map(([name, value]) => {
      if (!/^[a-z][a-z0-9_]*$/i.test(name) || /^term[0-9]+$/.test(name)) {
        throw new Error("Invalid desktop role " + name);
      }
      return [name, color(value)];
    }));
  }
  if (palette.seeds !== undefined) {
    if (!Array.isArray(palette.seeds)) throw new Error("Seeds must be a list of colors.");
    fields.seeds = palette.seeds.map(color);
  }
  return {
    ...fields,
    name: palette.name,
    mode: palette.mode,
    background: color(palette.background),
    foreground: color(palette.foreground),
    accent: color(palette.accent),
    ansi: palette.ansi.map(color),
  };
}

async function copyColor(value) {
  try {
    await navigator.clipboard.writeText(value);
    byId("copy-status").textContent = "Copied " + value;
  } catch {
    byId("copy-status").textContent = value + " · Clipboard unavailable";
  }
}

function colorChip(label, value) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "chip";
  button.title = "Copy " + label + " " + value;
  const swatch = document.createElement("i");
  swatch.style.backgroundColor = value;
  const name = document.createElement("span");
  name.textContent = label;
  const hex = document.createElement("code");
  hex.textContent = value;
  button.append(swatch, name, hex);
  button.addEventListener("click", () => copyColor(value));
  return button;
}

function traceSwatch(value, detail) {
  const group = document.createElement("div");
  const swatch = document.createElement("span");
  swatch.className = "trace-swatch";
  const block = document.createElement("i");
  block.style.backgroundColor = value;
  swatch.append(block, value);
  group.append(swatch);
  if (detail) {
    const caption = document.createElement("small");
    caption.textContent = detail;
    group.append(caption);
  }
  return group;
}

function resultSwatch(value, ratio, shift) {
  const group = traceSwatch(value, ratio == null ? "" : ratio.toFixed(2) + ":1");
  const change = document.createElement("small");
  const signed = (value, digits) => (value > 0 ? "+" : "") + value.toFixed(digits);
  change.textContent = "ΔH " + signed(shift.hue, 1) + "° · ΔC " + signed(shift.chroma, 3) +
    " · ΔL " + signed(shift.lightness, 3);
  group.append(change);
  return group;
}

function renderAnalysis(palette) {
  const { analysis, pixels } = palette;
  byId("analysis").hidden = !analysis;
  if (!analysis) return;

  const { seed, candidates, sampled_pixels, matches, limits } = analysis;
  byId("analysis-source").textContent = sampled_pixels ? "32 × 32 wallpaper sample" : "Single color seed";
  byId("sample-note").textContent = sampled_pixels
    ? "The largest cluster is the first seed. Each next pick balances pixel coverage with OKLab distance from the nearest earlier seed. The bar shows sample coverage."
    : "This example starts with one color. A wallpaper can contribute up to six distinct colors.";
  const canvas = byId("sample-image");
  canvas.hidden = !pixels;
  if (pixels) {
    const context = canvas.getContext("2d");
    const image = context.createImageData(canvas.width, canvas.height);
    for (let i = 0, j = 0; i < pixels.length; i += 3, j += 4) {
      image.data.set(pixels.subarray(i, i + 3), j);
      image.data[j + 3] = 255;
    }
    context.putImageData(image, 0, 0);
  }

  const segments = candidates.map((candidate, index) => {
    const span = document.createElement("span");
    const coverage = sampled_pixels ? (candidate.pixels / sampled_pixels) * 100 : 100;
    span.style.width = coverage + "%";
    span.style.backgroundColor = candidate.color;
    span.title = candidate.color + (sampled_pixels ? " · " + coverage.toFixed(1) + "%" : "");
    return span;
  });
  const coverage = sampled_pixels ? candidates.reduce((total, candidate) => total + candidate.pixels, 0) / sampled_pixels : 1;
  if (coverage < 1) {
    const other = document.createElement("span");
    other.style.width = ((1 - coverage) * 100) + "%";
    other.title = "Other sampled colors";
    segments.push(other);
  }
  byId("candidate-bar").replaceChildren(...segments);
  byId("candidates").replaceChildren(...candidates.map((candidate, index) => {
    const coverage = sampled_pixels ? " · " + (candidate.pixels / sampled_pixels * 100).toFixed(1) + "%" : "";
    const rank = index === 0 && sampled_pixels ? "Dominant" : "Seed " + (index + 1);
    const distance = candidate.separation == null ? "" : " · ΔE " + candidate.separation.toFixed(3);
    return colorChip(rank + coverage + distance, candidate.color);
  }));
  byId("surface-note").textContent = "The background takes its hue from the dominant seed. The foreground moves toward the seed nearest its text anchor. " +
    "Text contrast is " + contrast(palette.background, palette.foreground).toFixed(2) + ":1.";
  byId("surface-matches").replaceChildren(...[["Background", analysis.background_match], ["Foreground", analysis.foreground_match]].map(([name, match]) => {
    const row = document.createElement("tr");
    const heading = document.createElement("th");
    heading.scope = "row";
    heading.textContent = name;
    row.append(heading);
    for (const content of [traceSwatch(match.anchor), traceSwatch(candidates[match.candidate].color, "Seed " + (match.candidate + 1)),
      resultSwatch(match.color, null, match.shift)]) {
      const cell = row.insertCell();
      cell.append(content);
    }
    return row;
  }));
  byId("analysis-roles").replaceChildren(colorChip("Accent", palette.accent));
  const chromaLimit = typeof limits.chroma === "string" ? limits.chroma + " of the anchor's chroma" : limits.chroma.toFixed(2) + " chroma";
  byId("match-note").textContent = "Each pure ANSI anchor picks the nearest seed by OKLab distance (ΔE). " +
    "Both shades stay within ±" + limits.hue + "° hue, ±" + chromaLimit + " and ±" +
    limits.lightness.toFixed(2) + " lightness. Normal aims for 4.8:1 contrast against the background, then favors the closest shade to the seed. Bright seeks extra contrast within the same bounds.";
  byId("matches").replaceChildren(...matches.map(match => {
    const row = document.createElement("tr");
    const family = document.createElement("th");
    family.scope = "row";
    family.textContent = match.family;
    row.append(family);
    for (const content of [
      traceSwatch(match.anchor),
      traceSwatch(candidates[match.candidate].color, "Seed " + (match.candidate + 1) + " · ΔE " + match.distance.toFixed(3)),
      resultSwatch(match.normal, match.normal_contrast, match.normal_shift),
      resultSwatch(match.bright, match.bright_contrast, match.bright_shift),
    ]) {
      const cell = document.createElement("td");
      cell.append(content);
      row.append(cell);
    }
    return row;
  }));
}

function renderTuningShades(palette) {
  const ansi = roleSelect.value === "ansi";
  byId("tuning-swatches").hidden = !ansi;
  const sample = byId("tuning-surface");
  sample.hidden = ansi;
  if (!ansi) {
    sample.style.backgroundColor = palette.background;
    sample.style.color = palette.foreground;
    sample.textContent = palette.foreground + " on " + palette.background + " · " + contrast(palette.foreground, palette.background).toFixed(2) + ":1";
    return;
  }
  const rows = [1, 9].map((start, index) => {
    const row = document.createElement("div");
    const label = document.createElement("span");
    label.textContent = index === 0 ? "Normal" : "Bright";
    row.append(label, ...palette.ansi.slice(start, start + 6).map((value, slot) =>
      colorChip(ansiNames[slot + 1], value)));
    return row;
  });
  byId("tuning-swatches").replaceChildren(...rows);
}

function updateApplyButton() {
  byId("apply").disabled = applying || Boolean(palettes[selectedIndex].pendingLimits);
}

function select(index) {
  selectedIndex = index;
  updateApplyButton();
  const palette = palettes[index];
  byId("tuning").hidden = !served || !palette.analysis;
  if (served && palette.analysis) {
    setSliders((palette.pendingLimits ?? roleLimits(palette.analysis))[roleSelect.value]);
    renderTuningShades(palette);
  }
  byId("tuning-status").textContent = "";
  renderAnalysis(palette);
  const preview = byId("preview");
  const { background, foreground, accent, ansi } = palette;
  const light = palette.mode === "light";
  byId("name").textContent = palette.name;
  byId("desktop-name").textContent = palette.name;
  byId("mode").textContent = light ? "Light palette" : "Dark palette";
  preview.style.colorScheme = palette.mode;
  preview.style.setProperty("--bg", background);
  preview.style.setProperty("--fg", foreground);
  preview.style.setProperty("--accent", accent);
  const ink = contrast(accent, "#000000") >= contrast(accent, "#ffffff") ? "#000000" : "#ffffff";
  preview.style.setProperty("--accent-ink", ink);
  ansi.forEach((value, slot) => preview.style.setProperty("--c" + slot, value));
  const desktop = palette.desktop ?? {};
  const scene = byId("desktop");
  const sceneRoles = ["surface", "onSurface", "onSurfaceVariant", "surfaceContainer", "surfaceContainerHigh",
    "outlineVariant", "primary", "onPrimary", "primaryContainer", "onPrimaryContainer", "secondary", "tertiary"];
  for (const role of sceneRoles) {
    if (desktop[role]) scene.style.setProperty("--ui-" + role, desktop[role]);
    else scene.style.removeProperty("--ui-" + role);
  }
  byId("desktop-legacy").hidden = sceneRoles.every(role => desktop[role]);
  byId("desktop-colors").hidden = Object.keys(desktop).length === 0;
  byId("desktop-roles").replaceChildren(...Object.entries(desktop).map(([role, value]) => colorChip(role, value)));
  const seeds = palette.seeds ?? [];
  byId("saved-seeds").hidden = !seeds.length || Boolean(palette.analysis);
  byId("seed-colors").replaceChildren(...seeds.map((value, i) => colorChip(i === 0 ? "Desktop seed" : "Seed " + (i + 1), value)));
  for (const [position, button] of [...byId("palettes").children].entries()) {
    button.setAttribute("aria-pressed", String(position === index));
  }
  byId("contrast").textContent = "Text contrast " + contrast(background, foreground).toFixed(2) + ":1";
  byId("copy-status").textContent = "";
  byId("roles").replaceChildren(
    colorChip("Background", background),
    colorChip("Foreground", foreground),
    colorChip("Accent", accent),
  );
  byId("ansi").replaceChildren(...ansi.map((value, slot) =>
    colorChip((slot >= 8 ? "Bright " : "") + ansiNames[slot % 8], value)));
  byId("ansi-text").replaceChildren(...ansi.map((value, slot) => {
    const sample = document.createElement("span");
    sample.textContent = (slot >= 8 ? "+" : "") + ansiNames[slot % 8];
    sample.style.color = value;
    return sample;
  }));
}

function makePaletteButton(palette, index) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "palette-button";
  button.setAttribute("aria-pressed", "false");
  const title = document.createElement("span");
  title.className = "palette-title";
  title.textContent = palette.name;
  const strip = document.createElement("span");
  strip.className = "mini";
  strip.setAttribute("aria-hidden", "true");
  [palette.background, ...palette.ansi.slice(1, 7), palette.foreground].forEach(color => {
    const swatch = document.createElement("i");
    swatch.style.backgroundColor = color;
    strip.append(swatch);
  });
  button.append(title, strip);
  button.addEventListener("click", () => select(index));
  return button;
}

function addPaletteButton(palette, index) {
  byId("palettes").append(makePaletteButton(palette, index));
}

const tabs = [...byId("tabs").querySelectorAll("button")];
for (const tab of tabs) {
  tab.addEventListener("click", () => {
    for (const other of tabs) {
      const selected = other === tab;
      other.setAttribute("aria-pressed", String(selected));
      byId(other.dataset.view).hidden = !selected;
    }
  });
}

byId("import").addEventListener("change", async event => {
  const file = event.target.files[0];
  event.target.value = "";
  if (!file) return;
  try {
    if (file.size > 1024 * 1024) throw new Error("Palette files must be under 1 MiB.");
    const contents = await file.text();
    let data;
    if (served) {
      const response = await fetch("/preview", {
        method: "POST", headers: { "Content-Type": "application/json" }, body: contents,
      });
      if (!response.ok) throw new Error(await response.text());
      data = await response.json();
    } else {
      data = JSON.parse(contents);
    }
    const palette = parsePalette(data);
    const index = palettes.push(palette) - 1;
    addPaletteButton(palette, index);
    select(index);
    byId("import-status").textContent = "Imported " + palette.name;
  } catch (error) {
    byId("import-status").textContent = error.message;
  }
});

function updateSliderLabels(limits) {
  sliders.forEach((slider, index) => {
    const value = limits[axes[index]];
    const label = "±" + value + (index === 0 ? "°" : "");
    slider.labels[0].querySelector("output").textContent = label;
    slider.setAttribute("aria-valuetext", label);
  });
}

function setSliders(limits) {
  const percent = typeof limits.chroma === "string";
  const chroma = byId("chroma-limit");
  chroma.dataset.unit = percent ? "%" : "";
  chroma.max = percent ? "100" : "0.4";
  chroma.step = percent ? "1" : "0.01";
  sliders.forEach((slider, i) => { slider.value = parseFloat(limits[axes[i]]); });
  updateSliderLabels(limits);
}

function queueTuning(changes) {
  const index = selectedIndex;
  const palette = palettes[index];
  clearTimeout(palette.tuningTimer);
  palette.tuningRequest?.abort();
  const controller = new AbortController();
  palette.tuningRequest = controller;
  const limits = { ...(palette.pendingLimits ?? roleLimits(palette.analysis)) };
  limits[roleSelect.value] = { ...limits[roleSelect.value], ...changes };
  updateSliderLabels(limits[roleSelect.value]);
  palette.pendingLimits = limits;
  updateApplyButton();
  const query = new URLSearchParams(Object.entries(limits).map(([role, values]) =>
    [role === "ansi" ? "limits" : role, axes.map(axis => values[axis]).join(",")]));

  palette.tuningTimer = setTimeout(async () => {
    const status = byId("tuning-status");
    if (index === selectedIndex) status.textContent = "Updating colors…";
    try {
      const kind = palette.pixels ? "wallpaper" : "seed";
      const pixels = palette.pixels ?? Uint8Array.from(
        palette.analysis.seed.slice(1).match(/../g).map(value => parseInt(value, 16)),
      );
      const response = await fetch("/" + kind + "/" + palette.mode + "?" + query, {
        method: "POST",
        headers: { "Content-Type": "application/octet-stream" },
        body: pixels,
        signal: controller.signal,
      });
      if (!response.ok) throw new Error("Could not update the palette.");
      const analysis = await response.json();
      if (controller.signal.aborted) return;

      const name = palette.name;
      const adjusted = parsePalette(analysis.palette);
      const changes = ["background", "foreground", "accent"].filter(role => adjusted[role] !== palette[role]);
      const changed = adjusted.ansi.filter((value, slot) => slot % 8 >= 1 && slot % 8 <= 6 && value !== palette.ansi[slot]).length;
      if (changed) changes.push(changed + " ANSI " + (changed === 1 ? "shade" : "shades"));
      delete palette.pendingLimits;
      Object.assign(palette, adjusted, { name, analysis });
      const strip = byId("palettes").children[index].querySelector(".mini");
      const swatches = [palette.background, ...palette.ansi.slice(1, 7), palette.foreground];
      swatches.forEach((value, i) => { strip.children[i].style.backgroundColor = value; });
      if (index === selectedIndex) {
        select(index);
        status.textContent = changes.length ? "Changed " + changes.join(", ") + "." : "Same colors at these limits.";
      }
    } catch (error) {
      if (!controller.signal.aborted) {
        delete palette.pendingLimits;
        if (index === selectedIndex) {
          select(index);
          status.textContent = error.message;
        }
      }
    }
  }, 100);
}

roleSelect.addEventListener("change", () => {
  const palette = palettes[selectedIndex];
  setSliders((palette.pendingLimits ?? roleLimits(palette.analysis))[roleSelect.value]);
  renderTuningShades(palette);
  byId("tuning-status").textContent = "";
});
sliders.forEach((slider, i) => slider.addEventListener("input", () => {
  queueTuning({ [axes[i]]: slider.dataset.unit === "%" ? slider.value + "%" : slider.valueAsNumber });
}));
byId("reset-limits").addEventListener("click", () => {
  setSliders(defaultLimits[roleSelect.value]);
  queueTuning(defaultLimits[roleSelect.value]);
});

async function wallpaperPixels(file) {
  const bitmap = await createImageBitmap(file, {
    resizeWidth: 32,
    resizeHeight: 32,
    resizeQuality: "high",
  });
  try {
    const canvas = document.createElement("canvas");
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const context = canvas.getContext("2d");
    context.fillStyle = "#808080";
    context.fillRect(0, 0, bitmap.width, bitmap.height);
    context.drawImage(bitmap, 0, 0);
    const rgba = context.getImageData(0, 0, bitmap.width, bitmap.height).data;
    const rgb = new Uint8Array(rgba.length / 4 * 3);
    for (let i = 0, j = 0; i < rgba.length; i += 4, j += 3) {
      rgb[j] = rgba[i];
      rgb[j + 1] = rgba[i + 1];
      rgb[j + 2] = rgba[i + 2];
    }
    return rgb;
  } finally {
    bitmap.close();
  }
}

if (served) {
  const apply = byId("apply");
  const follow = byId("follow-wallpaper");
  const status = byId("import-status");
  let selectionRequest = 0;
  async function readSelection() {
    const id = ++selectionRequest;
    const response = await fetch("/follow-wallpaper");
    if (!response.ok) throw new Error(await response.text());
    const selection = await response.json();
    if (id === selectionRequest && !applying) showSelection(selection);
  }
  function showSelection(selection) {
    follow.checked = selection.followWallpaper;
    follow.disabled = false;
    palettes[0] = parsePalette(selection.palette);
    byId("palettes").firstElementChild.replaceWith(makePaletteButton(palettes[0], 0));
    if (selectedIndex === 0) select(0);
  }
  function refreshSelection() {
    if (!applying) readSelection().catch(error => { status.textContent = error.message; });
  }
  byId("follow-control").hidden = false;
  follow.addEventListener("change", async () => {
    const enabled = follow.checked;
    ++selectionRequest;
    applying = true;
    follow.disabled = true;
    updateApplyButton();
    try {
      const response = await fetch("/follow-wallpaper", {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(enabled),
      });
      if (!response.ok) throw new Error(await response.text());
      showSelection(await response.json());
      select(0);
      status.textContent = enabled ? "Following the desktop wallpaper" : "Pinned " + palettes[0].name;
    } catch (error) {
      follow.checked = !enabled;
      status.textContent = error.message;
    } finally {
      applying = false;
      follow.disabled = false;
      updateApplyButton();
      refreshSelection();
    }
  });
  window.addEventListener("focus", refreshSelection);
  refreshSelection();
  apply.hidden = false;
  apply.addEventListener("click", async () => {
    const palette = parsePalette(palettes[selectedIndex]);
    ++selectionRequest;
    applying = true;
    follow.disabled = true;
    updateApplyButton();
    try {
      const response = await fetch("/apply", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(palette),
      });
      if (!response.ok) throw new Error(await response.text());
      status.textContent = "Applied " + palette.name;
    } catch (error) {
      status.textContent = error.message;
    } finally {
      applying = false;
      follow.disabled = false;
      updateApplyButton();
      refreshSelection();
    }
  });
  byId("wallpaper-tools").hidden = false;
  byId("wallpaper").addEventListener("change", async event => {
    const input = event.target;
    const file = input.files[0];
    input.value = "";
    if (!file) return;
    const status = byId("import-status");
    const mode = byId("wallpaper-mode").value;
    input.disabled = true;
    status.textContent = "Generating palette…";
    try {
      const pixels = await wallpaperPixels(file);
      const response = await fetch("/wallpaper/" + mode, {
        method: "POST",
        headers: { "Content-Type": "application/octet-stream" },
        body: pixels,
      });
      if (!response.ok) throw new Error("Palette generation failed (" + response.status + ").");
      const analysis = await response.json();
      const palette = parsePalette(analysis.palette);
      palette.analysis = analysis;
      palette.pixels = pixels;
      palette.name = file.name.replace(/\.[^.]+$/, "") || "Wallpaper";
      const index = palettes.push(palette) - 1;
      addPaletteButton(palette, index);
      select(index);
      status.textContent = "Generated from " + file.name;
    } catch (error) {
      status.textContent = error.message;
    } finally {
      input.disabled = false;
    }
  });
}

palettes.forEach(addPaletteButton);
select(sourceData.initial);

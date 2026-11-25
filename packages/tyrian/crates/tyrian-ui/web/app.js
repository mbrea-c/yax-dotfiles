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
  if (palette.editor != null) {
    if (typeof palette.editor !== "object" || Array.isArray(palette.editor)) {
      throw new Error("Editor colors must be a table of named colors.");
    }
    fields.editor = Object.fromEntries(Object.entries(palette.editor).map(([role, value]) => {
      if (!["gutter", "panel", "edge"].includes(role)) throw new Error("Invalid editor role " + role);
      return [role, color(value)];
    }));
  }
  if (palette.seeds !== undefined) {
    if (!Array.isArray(palette.seeds)) throw new Error("Seeds must be a list of colors.");
    fields.seeds = palette.seeds.map(seed => {
      if (typeof seed === "string") return color(seed);
      if (!seed || typeof seed !== "object" || !Number.isFinite(seed.weight) || seed.weight <= 0) {
        throw new Error("A weighted seed needs a color and a positive finite weight.");
      }
      return { color: color(seed.color), weight: seed.weight };
    });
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

function formatCoverage(coverage) {
  return (coverage * 100).toFixed(1).replace(/\.0$/, "") + "%";
}

function colorFlowStep(label, color, detail) {
  const item = document.createElement("li");
  const title = document.createElement("strong");
  title.textContent = label;
  item.append(title, color ? traceSwatch(color, detail) : detail);
  return item;
}

function renderSeedAnalysis({ candidates, sampled_pixels }, pixels) {
  const canvas = byId("sample-image");
  byId("sample-figure").hidden = !pixels;
  byId("candidate-bar").hidden = !sampled_pixels;
  byId("sample-note").textContent = sampled_pixels
    ? "Tyrian reduces the image to " + sampled_pixels.toLocaleString() + " pixels and groups similar colors. The largest group comes first. Later picks balance area with how different they are from the colors already picked."
    : "This example starts with one seed color. A wallpaper can supply up to six.";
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
    const segment = document.createElement("span");
    const coverage = candidate.pixels / (sampled_pixels || 1);
    segment.style.width = coverage * 100 + "%";
    segment.style.backgroundColor = candidate.color;
    segment.title = "Seed " + (index + 1) + " · " + formatCoverage(coverage);
    return segment;
  });
  const covered = candidates.reduce((total, candidate) => total + candidate.pixels, 0);
  if (covered < sampled_pixels) {
    const other = document.createElement("span");
    const coverage = (sampled_pixels - covered) / sampled_pixels;
    other.style.width = coverage * 100 + "%";
    other.title = "Other sampled colors · " + formatCoverage(coverage);
    segments.push(other);
  }
  byId("candidate-bar").replaceChildren(...segments);
  byId("candidates").replaceChildren(...candidates.map((candidate, index) => {
    const label = index === 0 ? "Seed 1 · Dominant" : "Seed " + (index + 1);
    const size = sampled_pixels ? formatCoverage(candidate.pixels / sampled_pixels) + " of the sample" : "Only input color";
    const separation = candidate.separation == null ? "" : " · distance " + candidate.separation.toFixed(3);
    return colorFlowStep(label, candidate.color, size + separation);
  }));
}

function renderSurfaceAnalysis(analysis) {
  const { palette, candidates, background_match, foreground_match } = analysis;
  const lightness = Math.round(analysis.median_lightness * 100) + "%";
  const source = analysis.sampled_pixels ? "Median sampled lightness" : "Seed lightness";
  byId("surface-note").textContent = "Seed 1 tints both colors. " + source + " is " + lightness +
    " on the OKLab scale and nudges the background lighter or darker within the selected mode and limits.";
  const roles = [["Background", background_match], ["Foreground", foreground_match]];
  byId("surface-matches").replaceChildren(...roles.map(([name, match]) => {
    const group = document.createElement("div");
    const heading = document.createElement("h4");
    heading.textContent = name;
    const flow = document.createElement("ol");
    flow.className = "color-flow";
    flow.append(
      colorFlowStep("Reference", match.anchor, "Starting color"),
      colorFlowStep("Tint source", candidates[match.candidate].color, "Seed " + (match.candidate + 1)),
      colorFlowStep("Result", match.color, match.color === match.anchor ? "Reference retained" : "Within the shift limits"),
    );
    group.append(heading, flow);
    return group;
  }));

  const preview = byId("analysis-text-preview");
  preview.style.setProperty("--walk-bg", palette.background);
  preview.style.setProperty("--walk-fg", palette.foreground);
  preview.textContent = "Foreground on background · " + contrast(palette.foreground, palette.background).toFixed(2) + ":1";
}

function renderAnsiTrace({ candidates, matches, accent }, family) {
  const match = matches[family];
  const influence = match.seed_match;
  const hasBoost = accent.family === family && accent.emphasized;
  const rankedShade = hasBoost ? accent.candidates[accent.selected_seed] : null;
  byId("match-note").textContent = influence
    ? "Seed " + (influence.seed + 1) + " pulls the " + match.family.toLowerCase() + " reference toward its hue with " + formatCoverage(influence.influence) +
      " influence. Tyrian then applies the shift limits and aims for 4.8:1 against the background."
    : "No seed fits " + match.family.toLowerCase() + " closely enough. Tyrian starts from the reference and adjusts it only if it needs more contrast.";
  const steps = [colorFlowStep("Reference", match.anchor, match.family)];
  if (influence) {
    steps.push(
      colorFlowStep("Matching seed", candidates[influence.seed].color, influence.hue_error.toFixed(1) + "° hue difference"),
      colorFlowStep("Mixed target", match.target, "Before limits and contrast"),
    );
  }
  steps.push(
    colorFlowStep("Normal shade", rankedShade?.swatch ?? match.normal,
      (rankedShade?.contrast ?? match.normal_contrast).toFixed(2) + ":1 against the background"),
    colorFlowStep("Bright shade", match.bright, match.bright_contrast.toFixed(2) +
      (hasBoost ? ":1 after accent boost" : ":1 against the background")),
  );
  byId("matches").replaceChildren(...steps);
}

let inspectedFamily;
function renderAnsiAnalysis(analysis) {
  const { matches, accent, limits } = analysis;
  const family = inspectedFamily ?? accent.family;
  const buttons = matches.map((match, index) => {
    const button = document.createElement("button");
    button.type = "button";
    button.setAttribute("aria-controls", "ansi-trace");
    button.setAttribute("aria-pressed", index === family);
    const swatch = document.createElement("i");
    swatch.style.backgroundColor = match.normal;
    button.append(swatch, match.family);
    button.addEventListener("click", () => {
      inspectedFamily = index;
      buttons.forEach((other, slot) => other.setAttribute("aria-pressed", index === slot));
      renderAnsiTrace(analysis, index);
    });
    return button;
  });
  byId("ansi-families").replaceChildren(...buttons);
  renderAnsiTrace(analysis, family);

  const chroma = typeof limits.chroma === "string" ? limits.chroma + " of the reference" : Number(limits.chroma.toFixed(3));
  byId("limit-note").textContent = "Both rows share the same maximum changes from their reference. Hue ±" +
    limits.hue + "°, chroma ±" + chroma + ", lightness ±" + Number(limits.lightness.toFixed(3)) +
    ". The measured shifts below include any accent boost.";
  byId("ansi-measurements").replaceChildren(...matches.map(match => {
    const row = document.createElement("tr");
    const heading = document.createElement("th");
    heading.scope = "row";
    heading.textContent = match.family;
    row.append(heading);
    row.insertCell().append(resultSwatch(match.normal, match.normal_contrast, match.normal_shift));
    row.insertCell().append(resultSwatch(match.bright, match.bright_contrast, match.bright_shift));
    return row;
  }));
}

function renderAccentAnalysis({ accent, candidates, matches }) {
  const { color, selected_seed, emphasized, family } = accent;
  const match = matches[family];
  const winner = accent.candidates[selected_seed];
  if (winner) {
    byId("accent-note").textContent = "Seed " + (selected_seed + 1) + " covers " + formatCoverage(winner.coverage) +
      " and scores highest because of its chroma, its difference from the base tint, and its fit to " + match.family.toLowerCase() +
      ". " + (emphasized ? "The final accent adds a small chroma boost to that ANSI family." : "Tyrian uses the matched shade as the accent.");
    byId("analysis-roles").replaceChildren(
      colorFlowStep("Winning seed", candidates[selected_seed].color, "Seed " + (selected_seed + 1)),
      colorFlowStep("Readable match", winner.swatch, match.family + " · " + winner.contrast.toFixed(2) + ":1"),
      colorFlowStep("Editor accent", color, emphasized ? "Chroma boost applied" : "Matched shade retained"),
    );
  } else if (accent.tinted_fallback) {
    byId("accent-note").textContent = "No seed qualified for an ANSI accent. The dominant seed still gives the editor accent a quiet tint.";
    byId("analysis-roles").replaceChildren(
      colorFlowStep("Tint source", candidates[0].color, "Seed 1"),
      colorFlowStep("Editor accent", color, "Tinted fallback"),
    );
  } else {
    byId("accent-note").textContent = "No seed has enough coverage and chroma to supply a readable hue match. Tyrian uses its " +
      match.family.toLowerCase() + " reference accent.";
    byId("analysis-roles").replaceChildren(colorFlowStep("Reference accent", color, match.family));
  }

  const reasons = {
    too_small: "Too little coverage",
    too_neutral: "Too little chroma",
    no_readable_match: "No readable hue match",
  };
  byId("accent-candidates").replaceChildren(...accent.candidates.map((candidate, index) => {
    const row = document.createElement("tr");
    const eligible = candidate.status === "eligible";
    const seed = document.createElement("th");
    seed.scope = "row";
    seed.append(traceSwatch(candidates[index].color, "Seed " + (index + 1)));
    row.append(seed);
    row.insertCell().textContent = formatCoverage(candidate.coverage) + " coverage · chroma " +
      candidate.chroma.toFixed(3) + " · difference " + candidate.separation.toFixed(3);
    row.insertCell().append(eligible ? traceSwatch(candidate.swatch, matches[candidate.family].family + " · " +
      candidate.hue_error.toFixed(1) + "° · " + candidate.contrast.toFixed(2) + ":1") : "—");
    const decision = row.insertCell();
    decision.textContent = eligible
      ? (index === selected_seed ? "Selected · " : "Score ") + candidate.score.toFixed(3)
      : reasons[candidate.status];
    if (eligible) {
      const bonus = document.createElement("small");
      bonus.textContent = "Hue-group bonus +" + formatCoverage(candidate.hue_group_bonus);
      decision.append(bonus);
    }
    row.classList.toggle("selected-candidate", index === selected_seed);
    return row;
  }));
}

function renderAnalysis({ analysis, pixels }) {
  byId("analysis").hidden = !analysis;
  byId("analysis-link").hidden = !analysis;
  if (!analysis) return;

  byId("analysis-source").textContent = analysis.sampled_pixels ? "Wallpaper" : "Single seed";
  renderSeedAnalysis(analysis, pixels);
  renderSurfaceAnalysis(analysis);
  renderAnsiAnalysis(analysis);
  renderAccentAnalysis(analysis);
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
  for (const role of ["gutter", "panel", "edge"]) {
    const property = "--editor-" + role;
    if (palette.editor?.[role]) preview.style.setProperty(property, palette.editor[role]);
    else preview.style.removeProperty(property);
  }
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
  byId("seed-colors").replaceChildren(...seeds.map((seed, i) =>
    typeof seed === "string"
      ? colorChip("Seed " + (i + 1), seed)
      : colorChip("Seed " + (i + 1) + " · weight " + seed.weight, seed.color)));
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

byId("analysis-link").addEventListener("click", () => { byId("analysis").open = true; });
palettes.forEach(addPaletteButton);
select(sourceData.initial);

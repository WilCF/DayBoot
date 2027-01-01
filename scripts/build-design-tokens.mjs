#!/usr/bin/env node
/**
 * DayBoot Single-Source Design System Generator
 * Implements the design-system-definition procedure:
 * - Deterministic HSV 9-step palettes (step 500 unmutated!)
 * - 1.25x modular type scale (16px base) with fluid clamp() headings
 * - 8pt spacing grid & fixed breakpoints
 * - Light & Dark mode semantic role tokens
 * - Script-computed WCAG 2.2 AA contrast verification matrix
 * - Mechanical single-source export to JSON, CSS, SCSS, Swift, and Markdown manifest
 *
 * Usage:
 *   node scripts/build-design-tokens.mjs          # regenerate all files
 *   node scripts/build-design-tokens.mjs --check  # verify zero drift & all AA checks pass
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");
const CHECK_ONLY = process.argv.includes("--check");

// Intake anchors (spreadsheet-inspired, explicit surplus colors declared)
const INTAKE = {
  primary: "#B6D7A8",   // Sage Green ("You got this." banner) — step 500 unmutated
  secondary: "#E06666", // Coral ("Now Go Own Your Day." banner) — explicit secondary replaces +180° complement
  accent: "#FFF2CC",    // Warm Cream ("important or urgent" fill) — explicit accent
  topFill: "#F4CCCC",   // Soft Rose ("top priority" fill) — explicit surface token override
  smallFill: "#D9EAD3", // Soft Sage ("small task" fill) — explicit surface token override
  inkBlack: "#0A0A0A",  // Header ink black
  preset: "minimal"     // Calm, low-saturation band (skewed gently lower inside 30-62% light steps)
};

// Fixed preset-independent semantic hues
const SEMANTIC_SEEDS = {
  success: "#2E7D32",
  warning: "#B45309",
  error: "#B91C1C",
  info: "#1D4ED8"
};

function hexToRgb(hex) {
  const clean = hex.replace("#", "");
  return {
    r: parseInt(clean.slice(0, 2), 16),
    g: parseInt(clean.slice(2, 4), 16),
    b: parseInt(clean.slice(4, 6), 16)
  };
}

function rgbToHex({ r, g, b }) {
  const toHex = (n) => Math.max(0, Math.min(255, Math.round(n))).toString(16).padStart(2, "0");
  return `#${toHex(r)}${toHex(g)}${toHex(b)}`.toUpperCase();
}

function rgbToHsv({ r, g, b }) {
  const rn = r / 255, gn = g / 255, bn = b / 255;
  const max = Math.max(rn, gn, bn), min = Math.min(rn, gn, bn);
  const d = max - min;
  let h = 0;
  if (d !== 0) {
    if (max === rn) h = ((gn - bn) / d) % 6;
    else if (max === gn) h = (bn - rn) / d + 2;
    else h = (rn - gn) / d + 4;
    h *= 60;
    if (h < 0) h += 360;
  }
  const s = max === 0 ? 0 : (d / max) * 100;
  const v = max * 100;
  return { h, s, v };
}

function hsvToRgb(h, sPct, vPct) {
  const s = Math.max(0, Math.min(100, sPct)) / 100;
  const v = Math.max(0, Math.min(100, vPct)) / 100;
  const c = v * s;
  const hh = ((h % 360) + 360) % 360 / 60;
  const x = c * (1 - Math.abs((hh % 2) - 1));
  let r1 = 0, g1 = 0, b1 = 0;
  if (hh < 1) [r1, g1, b1] = [c, x, 0];
  else if (hh < 2) [r1, g1, b1] = [x, c, 0];
  else if (hh < 3) [r1, g1, b1] = [0, c, x];
  else if (hh < 4) [r1, g1, b1] = [0, x, c];
  else if (hh < 5) [r1, g1, b1] = [x, 0, c];
  else [r1, g1, b1] = [c, 0, x];
  const m = v - c;
  return { r: (r1 + m) * 255, g: (g1 + m) * 255, b: (b1 + m) * 255 };
}

function buildScale(seedHex, { fixedSaturation = null } = {}) {
  const { h, s, v } = rgbToHsv(hexToRgb(seedHex));
  const useS = fixedSaturation !== null ? fixedSaturation : s;
  const steps = {};
  const rules = {};

  // Light steps 50..400: 5 steps (4 intervals), sat 30..62% (or desaturated for neutral)
  const lightKeys = [50, 100, 200, 300, 400];
  for (let i = 0; i < lightKeys.length; i++) {
    const k = lightKeys[i];
    const sat = fixedSaturation !== null
      ? Math.max(1, fixedSaturation * (0.4 + (i / 4) * 0.6))
      : 30 + (i / 4) * 32;
    const bri = fixedSaturation !== null ? 98 - i * 4.5 : 95;
    steps[k] = rgbToHex(hsvToRgb(h, sat, bri));
    rules[k] = `HSV(H=${Math.round(h)}, S=${Math.round(sat)}%, B=${Math.round(bri)}%)`;
  }

  // Step 500: unmutated anchor (for neutral, desaturated seed)
  if (fixedSaturation === null) {
    steps[500] = seedHex.toUpperCase();
    rules[500] = "original brand/seed hex, unmutated";
  } else {
    steps[500] = rgbToHex(hsvToRgb(h, useS, 55));
    rules[500] = `neutral HSV(H=${Math.round(h)}, S=${useS}%, B=55%)`;
  }

  // Dark steps 600..900: multiply step-500 brightness by 0.8 / 0.6 / 0.4 / 0.2
  const baseV = fixedSaturation === null ? v : 55;
  const darkFactors = [[600, 0.8], [700, 0.6], [800, 0.4], [900, 0.2]];
  for (const [k, factor] of darkFactors) {
    const bri = baseV * factor;
    steps[k] = rgbToHex(hsvToRgb(h, useS, bri));
    rules[k] = `step 500 brightness x${factor}`;
  }

  return { h: Math.round(h), s: Math.round(useS), v: Math.round(baseV), steps, rules };
}

// WCAG 2.2 relative luminance & contrast ratio
function linearize(channel) {
  const c = channel / 255;
  return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

function relativeLuminance(hex) {
  const { r, g, b } = hexToRgb(hex);
  return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b);
}

function contrastRatio(fgHex, bgHex) {
  const l1 = relativeLuminance(fgHex);
  const l2 = relativeLuminance(bgHex);
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

const palettes = {
  primary: buildScale(INTAKE.primary),
  secondary: buildScale(INTAKE.secondary),
  accent: buildScale(INTAKE.accent),
  neutral: buildScale(INTAKE.primary, { fixedSaturation: 4 }),
  success: buildScale(SEMANTIC_SEEDS.success),
  warning: buildScale(SEMANTIC_SEEDS.warning),
  error: buildScale(SEMANTIC_SEEDS.error),
  info: buildScale(SEMANTIC_SEEDS.info)
};

// Verify step 500 byte identity for primary, secondary, accent, semantics
for (const [name, expected] of [
  ["primary", INTAKE.primary],
  ["secondary", INTAKE.secondary],
  ["accent", INTAKE.accent],
  ["success", SEMANTIC_SEEDS.success],
  ["warning", SEMANTIC_SEEDS.warning],
  ["error", SEMANTIC_SEEDS.error],
  ["info", SEMANTIC_SEEDS.info]
]) {
  if (palettes[name].steps[500] !== expected.toUpperCase()) {
    throw new Error(`Step 500 mutated for ${name}: got ${palettes[name].steps[500]}, expected ${expected}`);
  }
}

const typeScale = [
  { token: "10", px: 10, clamp: null },
  { token: "13", px: 13, clamp: null },
  { token: "16", px: 16, clamp: null },
  { token: "20", px: 20, clamp: null },
  { token: "25", px: 25, clamp: "clamp(20px, 4vw, 25px)" },
  { token: "31", px: 31, clamp: "clamp(24px, 5vw, 31px)" },
  { token: "39", px: 39, clamp: "clamp(28px, 6vw, 39px)" },
  { token: "49", px: 49, clamp: "clamp(32px, 7vw, 49px)" },
  { token: "61", px: 61, clamp: "clamp(38px, 8vw, 61px)" }
];

const spacing = [4, 8, 16, 24, 32, 48, 64];
const breakpoints = [480, 640, 768, 1024, 1280];

// Explicit semantic role tokens (mapping strictly to atoms or recorded overrides)
const roles = {
  light: {
    backdrop: "#111214",          // override: spreadsheet frame backdrop
    headerBg: INTAKE.inkBlack,    // override: exact spreadsheet black header
    headerFg: "#FFFFFF",
    surface: "#FFFFFF",
    surfaceSubtle: palettes.neutral.steps[50],
    surfaceMuted: "#F3F3F3",      // override: exact spreadsheet gray input cell fill
    border: "#D8DBD6",
    textPrimary: "#181A18",
    textSecondary: "#4B504A",
    railText: "#565B55",
    bannerSageBg: INTAKE.primary,
    bannerSageFg: "#182914",
    bannerCoralBg: INTAKE.secondary,
    bannerCoralFg: "#1D0E0E",
    tierTopBg: INTAKE.topFill,
    tierTopFg: "#631B1B",
    tierImportantBg: INTAKE.accent,
    tierImportantFg: "#5A4409",
    tierSmallBg: INTAKE.smallFill,
    tierSmallFg: "#1F4219",
    primaryText: palettes.primary.steps[800],
    secondaryText: palettes.secondary.steps[700],
    accentText: palettes.accent.steps[800],
    linkText: palettes.info.steps[600],
    successText: palettes.success.steps[600],
    warningText: palettes.warning.steps[600],
    errorText: palettes.error.steps[600],
    disabledText: "#666B65",
    disabledBg: "#ECEEED"
  },
  dark: {
    backdrop: "#0B0C0E",
    headerBg: "#050506",
    headerFg: "#F5F7F4",
    surface: "#15171A",
    surfaceSubtle: "#1D2024",
    surfaceMuted: "#25292E",
    border: "#363B41",
    textPrimary: "#F0F3EF",
    textSecondary: "#C2C8C0",
    railText: "#AEB5AC",
    bannerSageBg: "#2E4A28",
    bannerSageFg: "#E7F4E2",
    bannerCoralBg: "#5B2323",
    bannerCoralFg: "#FCEAEA",
    tierTopBg: "#492121",
    tierTopFg: "#FAD5D5",
    tierImportantBg: "#463914",
    tierImportantFg: "#FFF0BF",
    tierSmallBg: "#253D20",
    tierSmallFg: "#D9F0D3",
    primaryText: "#C7E4BC",
    secondaryText: "#F2A5A5",
    accentText: "#FFE89E",
    linkText: "#93C5FD",
    successText: "#86EFAC",
    warningText: "#FCD34D",
    errorText: "#FCA5A5",
    disabledText: "#9CA3AF",
    disabledBg: "#1F2328"
  }
};

const overrides = [
  { token: "role.light.headerBg", generated: "neutral-900", override: "#0A0A0A", reason: "Exact match to source spreadsheet header bar." },
  { token: "role.light.surfaceMuted", generated: "neutral-100", override: "#F3F3F3", reason: "Exact match to source spreadsheet gray dump/input cells." },
  { token: "role.light.bannerSageFg", generated: "primary-500 text", override: "#182914", reason: "Pastel primary-500 (#B6D7A8) fails AA as text on white; mapped to deep sage ink for WCAG AA on sage banner." },
  { token: "role.light.bannerCoralFg", generated: "secondary-500 text", override: "#1D0E0E", reason: "Coral secondary-500 (#E06666) is a banner fill; deep ink guarantees AA+ contrast." },
  { token: "role.light.tierTopBg / tierSmallBg", generated: "secondary-100 / primary-100", override: "#F4CCCC / #D9EAD3", reason: "Exact priority-tier fills matching source spreadsheet." },
  { token: "role.light.tierTopFg / tierImportantFg / tierSmallFg", generated: "step-600", override: "#631B1B / #5A4409 / #1F4219", reason: "Darkened ink on pastel fills to clear WCAG 2.2 AA (>= 4.5:1)." },
  { token: "role.light.railText / disabledText", generated: "neutral-400", override: "#565B55 / #666B65", reason: "Ensures even secondary metadata and disabled labels meet >= 4.5:1 readability for ADHD scanning." }
];

// Script-computed WCAG 2.2 AA Contrast Gate Matrix
const contrastChecks = [
  ["light", "body textPrimary × surface", roles.light.textPrimary, roles.light.surface, 4.5],
  ["light", "body textPrimary × surfaceSubtle", roles.light.textPrimary, roles.light.surfaceSubtle, 4.5],
  ["light", "body textPrimary × surfaceMuted", roles.light.textPrimary, roles.light.surfaceMuted, 4.5],
  ["light", "textSecondary × surface", roles.light.textSecondary, roles.light.surface, 4.5],
  ["light", "railText × surface", roles.light.railText, roles.light.surface, 4.5],
  ["light", "headerFg × headerBg", roles.light.headerFg, roles.light.headerBg, 4.5],
  ["light", "bannerSageFg × bannerSageBg", roles.light.bannerSageFg, roles.light.bannerSageBg, 4.5],
  ["light", "bannerCoralFg × bannerCoralBg", roles.light.bannerCoralFg, roles.light.bannerCoralBg, 4.5],
  ["light", "tierTopFg × tierTopBg", roles.light.tierTopFg, roles.light.tierTopBg, 4.5],
  ["light", "tierImportantFg × tierImportantBg", roles.light.tierImportantFg, roles.light.tierImportantBg, 4.5],
  ["light", "tierSmallFg × tierSmallBg", roles.light.tierSmallFg, roles.light.tierSmallBg, 4.5],
  ["light", "primary-800 text × white", roles.light.primaryText, "#FFFFFF", 4.5],
  ["light", "secondary-700 text × white", roles.light.secondaryText, "#FFFFFF", 4.5],
  ["light", "accent-800 text × white", roles.light.accentText, "#FFFFFF", 4.5],
  ["light", "linkText × surface", roles.light.linkText, roles.light.surface, 4.5],
  ["light", "successText × surface", roles.light.successText, roles.light.surface, 4.5],
  ["light", "warningText × surface", roles.light.warningText, roles.light.surface, 4.5],
  ["light", "errorText × surface", roles.light.errorText, roles.light.surface, 4.5],
  ["light", "disabledText × disabledBg", roles.light.disabledText, roles.light.disabledBg, 4.5],
  ["dark", "body textPrimary × surface", roles.dark.textPrimary, roles.dark.surface, 4.5],
  ["dark", "textSecondary × surface", roles.dark.textSecondary, roles.dark.surface, 4.5],
  ["dark", "railText × surface", roles.dark.railText, roles.dark.surface, 4.5],
  ["dark", "headerFg × headerBg", roles.dark.headerFg, roles.dark.headerBg, 4.5],
  ["dark", "bannerSageFg × bannerSageBg", roles.dark.bannerSageFg, roles.dark.bannerSageBg, 4.5],
  ["dark", "bannerCoralFg × bannerCoralBg", roles.dark.bannerCoralFg, roles.dark.bannerCoralBg, 4.5],
  ["dark", "tierTopFg × tierTopBg", roles.dark.tierTopFg, roles.dark.tierTopBg, 4.5],
  ["dark", "tierImportantFg × tierImportantBg", roles.dark.tierImportantFg, roles.dark.tierImportantBg, 4.5],
  ["dark", "tierSmallFg × tierSmallBg", roles.dark.tierSmallFg, roles.dark.tierSmallBg, 4.5],
  ["dark", "primaryText × surface", roles.dark.primaryText, roles.dark.surface, 4.5],
  ["dark", "secondaryText × surface", roles.dark.secondaryText, roles.dark.surface, 4.5],
  ["dark", "accentText × surface", roles.dark.accentText, roles.dark.surface, 4.5],
  ["dark", "linkText × surface", roles.dark.linkText, roles.dark.surface, 4.5],
  ["dark", "disabledText × disabledBg", roles.dark.disabledText, roles.dark.disabledBg, 4.5]
];

const computedMatrix = contrastChecks.map(([mode, label, fg, bg, floor]) => {
  const ratio = contrastRatio(fg, bg);
  const pass = ratio >= floor;
  return { mode, label, fg, bg, floor, ratio: Number(ratio.toFixed(2)), pass };
});

const failures = computedMatrix.filter((r) => !r.pass);
if (failures.length > 0) {
  console.error("CONTRAST GATE FAILED:");
  for (const f of failures) {
    console.error(`  [${f.mode}] ${f.label}: ${f.fg} on ${f.bg} = ${f.ratio}:1 (floor ${f.floor}:1)`);
  }
  process.exit(1);
}

// Canonical JSON manifest
const manifest = {
  $schema: "https://dayboot.local/design-tokens.v1",
  name: "DayBoot Design System",
  preset: INTAKE.preset,
  intake: INTAKE,
  palettes: Object.fromEntries(
    Object.entries(palettes).map(([k, v]) => [k, v.steps])
  ),
  typeScale,
  spacing,
  breakpoints,
  roles,
  overrides,
  contrastMatrix: computedMatrix
};

function kebab(str) {
  return str.replace(/([a-z0-9])([A-Z])/g, "$1-$2").toLowerCase();
}

function renderCSS() {
  const lines = [
    "/* GENERATED by scripts/build-design-tokens.mjs — DO NOT EDIT DIRECTLY. */",
    "/* Canonical source: design/tokens.json */",
    ":root {"
  ];
  for (const [palName, pal] of Object.entries(palettes)) {
    for (const [step, hex] of Object.entries(pal.steps)) {
      lines.push(`  --color-${palName}-${step}: ${hex};`);
    }
  }
  for (const t of typeScale) {
    lines.push(`  --font-size-${t.token}: ${t.px}px;`);
    if (t.clamp) lines.push(`  --font-fluid-${t.token}: ${t.clamp};`);
  }
  for (const sp of spacing) {
    lines.push(`  --space-${sp}: ${sp}px;`);
  }
  for (const bp of breakpoints) {
    lines.push(`  --bp-${bp}: ${bp}px;`);
  }
  for (const [k, v] of Object.entries(roles.light)) {
    lines.push(`  --db-${kebab(k)}: ${v};`);
  }
  lines.push("}", "");
  lines.push("@media (prefers-color-scheme: dark) {");
  lines.push("  :root {");
  for (const [k, v] of Object.entries(roles.dark)) {
    lines.push(`    --db-${kebab(k)}: ${v};`);
  }
  lines.push("  }");
  lines.push("}", "");
  lines.push(':root[data-theme="light"] {');
  for (const [k, v] of Object.entries(roles.light)) {
    lines.push(`  --db-${kebab(k)}: ${v};`);
  }
  lines.push("}", "");
  lines.push(':root[data-theme="dark"] {');
  for (const [k, v] of Object.entries(roles.dark)) {
    lines.push(`  --db-${kebab(k)}: ${v};`);
  }
  lines.push("}", "");
  return lines.join("\n");
}

function renderSCSS() {
  const lines = [
    "// GENERATED by scripts/build-design-tokens.mjs — DO NOT EDIT DIRECTLY.",
    "// Canonical source: design/tokens.json",
    ""
  ];
  for (const [palName, pal] of Object.entries(palettes)) {
    for (const [step, hex] of Object.entries(pal.steps)) {
      lines.push(`$color-${palName}-${step}: ${hex};`);
    }
  }
  lines.push("");
  for (const t of typeScale) {
    lines.push(`$font-size-${t.token}: ${t.px}px;`);
  }
  lines.push("");
  for (const sp of spacing) {
    lines.push(`$space-${sp}: ${sp}px;`);
  }
  lines.push("");
  for (const [k, v] of Object.entries(roles.light)) {
    lines.push(`$db-light-${kebab(k)}: ${v};`);
  }
  lines.push("");
  for (const [k, v] of Object.entries(roles.dark)) {
    lines.push(`$db-dark-${kebab(k)}: ${v};`);
  }
  lines.push("");
  return lines.join("\n");
}

function hexLiteral(hex) {
  return `0x${hex.replace("#", "").toUpperCase()}`;
}

function renderSwift() {
  const lines = [
    "// GENERATED by scripts/build-design-tokens.mjs — DO NOT EDIT DIRECTLY.",
    "// Canonical source: design/tokens.json",
    "",
    "import SwiftUI",
    "",
    "enum GeneratedTokens {"
  ];
  for (const [k, v] of Object.entries(roles.light)) {
    lines.push(`    static let ${k} = Color(hex: ${hexLiteral(v)})`);
  }
  lines.push("    enum Dark {");
  for (const [k, v] of Object.entries(roles.dark)) {
    lines.push(`        static let ${k} = Color(hex: ${hexLiteral(v)})`);
  }
  lines.push("    }");
  lines.push("    enum Spacing {");
  for (const sp of spacing) {
    lines.push(`        static let s${sp}: CGFloat = ${sp}`);
  }
  lines.push("    }");
  lines.push("}", "");
  return lines.join("\n");
}

function renderMarkdownManifest() {
  const cssVarCount = Object.keys(palettes).length * 10 + typeScale.length + typeScale.filter(t => t.clamp).length + spacing.length + breakpoints.length + Object.keys(roles.light).length;
  const rows = computedMatrix
    .map((r) => `| ${r.label} | ${r.mode} | ${r.fg} × ${r.bg} | ${r.ratio.toFixed(2)}:1 | ${r.floor}:1 | PASS |`)
    .join("\n");
  const overrideRows = overrides
    .map((o) => `| \`${o.token}\` | ${o.generated} | ${o.override} | ${o.reason} |`)
    .join("\n");
  const paletteTables = Object.entries(palettes)
    .map(([name, pal]) => {
      const pRows = Object.entries(pal.steps)
        .map(([step, hex]) => `| ${step} | \`${hex}\` | ${pal.rules[step]} |`)
        .join("\n");
      return `### ${name} scale\n\n| Step | Hex | Rule |\n| --- | --- | --- |\n${pRows}`;
    })
    .join("\n\n");

  return `# DayBoot Design System

Generated deterministically by \`scripts/build-design-tokens.mjs\` from \`design/tokens.json\`.

## Intake Summary
- **Primary seed (step 500 unmutated):** \`${INTAKE.primary}\` (Sage Green — "You got this." banner)
- **Secondary seed (surplus rule; replaces +180° complement):** \`${INTAKE.secondary}\` (Coral — "Now Go Own Your Day." banner)
- **Accent seed:** \`${INTAKE.accent}\` (Warm Cream — important/urgent fill)
- **Preset:** \`${INTAKE.preset}\`

## Scales

${paletteTables}

## Type Scale (1.25× modular, 16px base)

| Step | Static px | Fluid \`clamp()\` |
| --- | --- | --- |
${typeScale.map((t) => `| ${t.token} | ${t.px}px | ${t.clamp ?? "—"} |`).join("\n")}

- **Spacing (8pt grid):** ${spacing.join(", ")} px
- **Breakpoints:** ${breakpoints.join(", ")} px

## Contrast Gate Results (WCAG 2.2 AA — Script-Computed)

Verified pairs are listed below. Any pairing NOT in this matrix is UNVERIFIED — a token-level PASS is not a page-level PASS. Composition-time contrast review is accessibility-review (#13)'s responsibility.

| Pairing | Mode | Colors | Ratio | Floor | Verdict |
| --- | --- | --- | ---: | ---: | --- |
${rows}

## Recorded Overrides

| Token | Generated | Override | Reason |
| --- | --- | --- | --- |
${overrideRows}

## Single-Source Exports
- \`design/tokens.json\` (canonical manifest)
- \`design/tokens.css\` (${cssVarCount} custom properties + dark mode)
- \`apps/mobile/src/styles/tokens.css\` (identical copy for GitHub Pages deploy)
- \`design/tokens.scss\` (SCSS variables)
- \`apps/macos/Sources/DayBoot/GeneratedTokens.swift\` (SwiftUI tokens)

Verify zero drift anytime with:
\`\`\`bash
node scripts/build-design-tokens.mjs --check
\`\`\`
`;
}

const outputs = [
  ["design/tokens.json", JSON.stringify(manifest, null, 2) + "\n"],
  ["design/tokens.css", renderCSS()],
  ["apps/mobile/src/styles/tokens.css", renderCSS()],
  ["design/tokens.scss", renderSCSS()],
  ["apps/macos/Sources/DayBoot/GeneratedTokens.swift", renderSwift()],
  ["docs/DESIGN_SYSTEM.md", renderMarkdownManifest()]
];

if (CHECK_ONLY) {
  let drift = false;
  for (const [rel, expected] of outputs) {
    const abs = path.join(ROOT, rel);
    if (!fs.existsSync(abs)) {
      console.error(`MISSING: ${rel}`);
      drift = true;
      continue;
    }
    const actual = fs.readFileSync(abs, "utf8").replace(/\r\n/g, "\n");
    if (actual !== expected) {
      console.error(`DRIFT: ${rel} does not match generated output from scripts/build-design-tokens.mjs`);
      drift = true;
    }
  }
  if (drift) process.exit(1);
  console.log(`OK: All ${outputs.length} token outputs match single source; ${computedMatrix.length}/${computedMatrix.length} contrast pairings PASS WCAG 2.2 AA.`);
} else {
  for (const [rel, content] of outputs) {
    const abs = path.join(ROOT, rel);
    fs.mkdirSync(path.dirname(abs), { recursive: true });
    fs.writeFileSync(abs, content, "utf8");
    console.log(`WROTE: ${rel} (${Buffer.byteLength(content, "utf8")} bytes)`);
  }
  console.log(`CONTRAST GATE: ${computedMatrix.length}/${computedMatrix.length} pairings PASS WCAG 2.2 AA.`);
}

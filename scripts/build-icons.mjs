#!/usr/bin/env node
/**
 * Zero-dependency deterministic PNG + SVG icon generator for DayBoot.
 * Draws a crisp sunrise/horizon emblem inside a rounded black square with sage & coral accents
 * matching the spreadsheet design tokens.
 */

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, "ascii");
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

function renderIconPNG(size) {
  const raw = Buffer.alloc((size * 4 + 1) * size);
  const cx = size / 2;
  const cy = size * 0.54;
  const radius = size * 0.22;
  const corner = size * 0.22;
  const horizonY = size * 0.62;

  for (let y = 0; y < size; y++) {
    const rowStart = y * (size * 4 + 1);
    raw[rowStart] = 0; // filter: none
    for (let x = 0; x < size; x++) {
      // Rounded-rect alpha mask
      const dx = Math.max(corner - x, 0, x - (size - 1 - corner));
      const dy = Math.max(corner - y, 0, y - (size - 1 - corner));
      const distCorner = Math.hypot(dx, dy);
      const inside = distCorner <= corner;

      let r = 10, g = 10, b = 10, a = inside ? 255 : 0;

      if (inside) {
        // Subtle sage-tinted bottom horizon band
        if (y >= horizonY && y < horizonY + size * 0.08) {
          r = 182; g = 215; b = 168; // #B6D7A8
        } else if (y >= horizonY + size * 0.08 && y < horizonY + size * 0.14) {
          r = 224; g = 102; b = 102; // #E06666
        }

        // Sun semicircle above horizon
        const sDist = Math.hypot(x - cx, y - cy);
        if (y < horizonY && sDist <= radius) {
          r = 255; g = 242; b = 204; // #FFF2CC
        }

        // Clean hairline horizon divider
        if (Math.abs(y - horizonY) <= Math.max(1, size * 0.012)) {
          r = 10; g = 10; b = 10;
        }
      }

      const idx = rowStart + 1 + x * 4;
      raw[idx] = r;
      raw[idx + 1] = g;
      raw[idx + 2] = b;
      raw[idx + 3] = a;
    }
  }

  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  return Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", zlib.deflateSync(raw)),
    pngChunk("IEND", Buffer.alloc(0))
  ]);
}

const iconDir = path.join(ROOT, "apps/mobile/icons");
fs.mkdirSync(iconDir, { recursive: true });

for (const sz of [180, 192, 512]) {
  const out = path.join(iconDir, `icon-${sz}.png`);
  const buf = renderIconPNG(sz);
  fs.writeFileSync(out, buf);
  console.log(`WROTE: apps/mobile/icons/icon-${sz}.png (${buf.length} bytes)`);
}

const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" role="img" aria-label="DayBoot">
  <rect width="128" height="128" rx="28" fill="#0A0A0A"/>
  <clipPath id="above"><rect x="0" y="0" width="128" height="79"/></clipPath>
  <circle cx="64" cy="70" r="28" fill="#FFF2CC" clip-path="url(#above)"/>
  <rect x="0" y="80" width="128" height="10" fill="#B6D7A8"/>
  <rect x="0" y="90" width="128" height="8" fill="#E06666"/>
</svg>
`;
fs.writeFileSync(path.join(iconDir, "icon.svg"), svg, "utf8");
console.log("WROTE: apps/mobile/icons/icon.svg");

// Write a real Apple ICNS container directly (PNG-backed chunks: ic11..ic14, ic07..ic10).
// Works deterministically on macOS and Linux without requiring iconutil or /var/folders temp dirs.
const icnsEntries = [
  ["ic11", 32],   // 16x16@2x
  ["ic12", 64],   // 32x32@2x
  ["ic07", 128],  // 128x128
  ["ic13", 256],  // 128x128@2x
  ["ic08", 256],  // 256x256
  ["ic14", 512],  // 256x256@2x
  ["ic09", 512],  // 512x512
  ["ic10", 1024]  // 512x512@2x
].map(([tag, sz]) => {
  const png = renderIconPNG(sz);
  const hdr = Buffer.alloc(8);
  hdr.write(tag, 0, "ascii");
  hdr.writeUInt32BE(png.length + 8, 4);
  return Buffer.concat([hdr, png]);
});
const icnsBody = Buffer.concat(icnsEntries);
const icnsHdr = Buffer.alloc(8);
icnsHdr.write("icns", 0, "ascii");
icnsHdr.writeUInt32BE(icnsBody.length + 8, 4);
const icnsOut = path.join(ROOT, "apps/macos/Resources/AppIcon.icns");
fs.mkdirSync(path.dirname(icnsOut), { recursive: true });
fs.writeFileSync(icnsOut, Buffer.concat([icnsHdr, icnsBody]));
console.log(`WROTE: apps/macos/Resources/AppIcon.icns (${icnsBody.length + 8} bytes)`);

// Clean up temporary iconset dir if left from earlier run
const oldIconset = path.join(ROOT, "apps/macos/Resources/AppIcon.iconset");
if (fs.existsSync(oldIconset)) {
  fs.rmSync(oldIconset, { recursive: true, force: true });
}

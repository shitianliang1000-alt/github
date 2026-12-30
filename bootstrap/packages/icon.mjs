// The icon of Osumium (editors/vscode/assets/icon.svg) in the forms that
// Windows and macOS want. It is a heptagon in seven parts with a ball in the
// middle, so it is drawn here, in every size, without any tool:
//
//   ico()                .ico with 16 to 256 points
//   icns()               .icns with 16 to 1024 points
//   png(size)            .png; node bootstrap/packages/icon.mjs writes the one
//                        of the extension for VS Code
//   bmp(width, height)   the picture beside the installer's text

import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { crc32, deflateSync } from "node:zlib";

// All of it in a square of 512 points, whose middle is 0, 0.
const color = (code) => [1, 3, 5].map((at) => parseInt(code.slice(at, at + 2), 16));
const GROUND = color("#101820"), BALL = color("#eaf3fb"), LIGHT = color("#ffffff");
const PARTS = ["#d7e6f2", "#b9d0e4", "#9db8d2", "#7f9fbf", "#6587ab", "#4d6f95", "#37567c"].map(color);
const ROUND = 112;
// Half of a part, as an angle, and how far its outer edge is from the middle.
const HALF = Math.PI / 7;
const EDGE = 214 * Math.cos(HALF);

// The color of a place. The gaps between the parts are `gap` wide.
function colorAt(x, y, gap) {
  if (Math.hypot(x + 19, y + 19) < 17.5) return LIGHT;
  const far = Math.hypot(x, y);
  if (far < 52.5) return BALL;
  // The parts begin at the top and go round with the clock.
  const angle = (Math.atan2(x, -y) + 14 * HALF) % (14 * HALF);
  const part = Math.floor(angle / (2 * HALF));
  const off = angle - (2 * part + 1) * HALF;
  const isGround = far < 52.5 + gap / 2 || far * Math.cos(off) > EDGE
    || far * Math.sin(HALF - Math.abs(off)) < gap / 2;
  return isGround ? GROUND : PARTS[part];
}

const isInside = (x, y) =>
  Math.hypot(Math.max(Math.abs(x) - 256 + ROUND, 0), Math.max(Math.abs(y) - 256 + ROUND, 0)) <= ROUND
  && Math.abs(x) <= 256 && Math.abs(y) <= 256;

// The picture as red, green, blue, alpha. The icon is `size` points wide and
// begins at left, top; around it is nothing, or all is `filled`. A point has
// the color of several places in it. Where the icon is small, its gaps are
// wider, so that they can still be seen.
function draw(width, height, left, top, size, filled = false) {
  const points = Buffer.alloc(4 * width * height);
  const gap = Math.max(12, 460 / size);
  const places = size < 100 ? 8 : 4;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const sum = [0, 0, 0];
      let count = 0;
      for (let i = 0; i < places * places; i++) {
        const u = (x - left + (i % places + 0.5) / places) * 512 / size - 256;
        const v = (y - top + (Math.floor(i / places) + 0.5) / places) * 512 / size - 256;
        if (!filled && !isInside(u, v)) continue;
        colorAt(u, v, gap).forEach((part, k) => { sum[k] += part; });
        count += 1;
      }
      if (count === 0) continue;
      points.set([...sum.map((part) => Math.round(part / count)), Math.round(255 * count / places ** 2)],
        4 * (y * width + x));
    }
  }
  return points;
}

export function png(size, icon = size) {
  const left = (size - icon) / 2;
  const points = draw(size, size, left, left, icon);
  const lines = [];
  for (let y = 0; y < size; y++) {
    lines.push(Buffer.of(0), points.subarray(4 * y * size, 4 * (y + 1) * size));
  }
  const piece = (kind, data) => {
    const body = Buffer.concat([Buffer.from(kind, "latin1"), data]);
    return Buffer.concat([u32(data.length), body, u32(crc32(body))]);
  };
  return Buffer.concat([
    Buffer.from("\x89PNG\r\n\x1a\n", "latin1"),
    piece("IHDR", Buffer.concat([u32(size), u32(size), Buffer.of(8, 6, 0, 0, 0)])),
    piece("IDAT", deflateSync(Buffer.concat(lines), { level: 9 })),
    piece("IEND", Buffer.alloc(0)),
  ]);
}

function u32(n) {
  const b = Buffer.alloc(4);
  b.writeUInt32BE(n);
  return b;
}

// Small sizes as Windows has always known them (points from the bottom up,
// and a mask), the largest as a PNG.
export function ico() {
  const pictures = [16, 20, 24, 32, 40, 48, 64, 256].map((size) => {
    if (size === 256) return [size, png(size)];
    const points = draw(size, size, 0, 0, size);
    const head = Buffer.alloc(40);
    head.writeUInt32LE(40, 0);
    head.writeInt32LE(size, 4);
    head.writeInt32LE(2 * size, 8);
    head.writeUInt16LE(1, 12);
    head.writeUInt16LE(32, 14);
    const body = Buffer.alloc(4 * size * size);
    for (let y = 0; y < size; y++) {
      for (let x = 0; x < size; x++) {
        const [r, g, b, a] = points.subarray(4 * (y * size + x));
        body.set([b, g, r, a], 4 * ((size - 1 - y) * size + x));
      }
    }
    return [size, Buffer.concat([head, body, Buffer.alloc(4 * Math.ceil(size / 32) * size)])];
  });
  const list = Buffer.alloc(6 + 16 * pictures.length);
  list.writeUInt16LE(1, 2);
  list.writeUInt16LE(pictures.length, 4);
  let at = list.length;
  pictures.forEach(([size, data], i) => {
    const one = 6 + 16 * i;
    list.set([size % 256, size % 256, 0, 0, 1, 0, 32, 0], one);
    list.writeUInt32LE(data.length, one + 8);
    list.writeUInt32LE(at, one + 12);
    at += data.length;
  });
  return Buffer.concat([list, ...pictures.map(([, data]) => data)]);
}

// On a Mac an icon has some room around it: 824 of 1024 points.
export function icns() {
  const kinds = {
    icp4: 16, icp5: 32, ic07: 128, ic08: 256, ic09: 512,
    ic11: 32, ic12: 64, ic13: 256, ic14: 512, ic10: 1024,
  };
  const pictures = {};
  const parts = Object.entries(kinds).map(([kind, size]) => {
    pictures[size] ??= png(size, size * 824 / 1024);
    return Buffer.concat([Buffer.from(kind, "latin1"), u32(8 + pictures[size].length), pictures[size]]);
  });
  const body = Buffer.concat(parts);
  return Buffer.concat([Buffer.from("icns", "latin1"), u32(8 + body.length), body]);
}

export function bmp(width, height) {
  const icon = Math.round(width * 0.62);
  const points = draw(width, height, (width - icon) / 2, height * 0.16, icon, true);
  const line = Math.ceil(3 * width / 4) * 4;
  const file = Buffer.alloc(54 + line * height);
  file.write("BM", "latin1");
  file.writeUInt32LE(file.length, 2);
  file.writeUInt32LE(54, 10);
  file.writeUInt32LE(40, 14);
  file.writeInt32LE(width, 18);
  file.writeInt32LE(height, 22);
  file.writeUInt16LE(1, 26);
  file.writeUInt16LE(24, 28);
  file.writeUInt32LE(line * height, 34);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const [r, g, b] = points.subarray(4 * (y * width + x));
      file.set([b, g, r], 54 + (height - 1 - y) * line + 3 * x);
    }
  }
  return file;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  writeFileSync(new URL("../../editors/vscode/assets/icon.png", import.meta.url), png(256));
}

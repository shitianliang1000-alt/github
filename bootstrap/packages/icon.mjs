// The icon of Lang (editors/vscode/assets/icon.svg) in the forms that Windows
// and macOS want: an L between 「 and 」. It is all rectangles, so it is drawn
// here, in every size, without any tool:
//
//   ico()                .ico with 16 to 256 points
//   icns()               .icns with 16 to 1024 points
//   bmp(width, height)   the picture beside the installer's text

import { crc32, deflateSync } from "node:zlib";

const BLUE = [27, 59, 138], ORANGE = [255, 122, 77], WHITE = [255, 255, 255];

// In a square of 128 points: a color, and its rectangles (left, top, right,
// bottom).
const PARTS = [
  [ORANGE, [17, 19, 27, 66], [17, 19, 50, 29], [101, 62, 111, 109], [78, 99, 111, 109]],
  [WHITE, [43.5, 38, 56.5, 96.5], [43.5, 83.5, 82, 96.5]],
];
const ROUND = 28;

// How much of the points x … x + 1, y … y + 1 a rectangle covers.
function covered(x, y, left, top, right, bottom) {
  const wide = Math.min(x + 1, right) - Math.max(x, left);
  const high = Math.min(y + 1, bottom) - Math.max(y, top);
  return wide > 0 && high > 0 ? wide * high : 0;
}

// The same for the square with round corners: looked at in 8 × 8 places where
// a corner is near.
function inside(x, y, left, size, round) {
  const far = left + size;
  const near = (at) => at + 1 > left && at < far;
  if (!near(x) || !near(y)) return 0;
  let count = 0;
  for (let i = 0; i < 64; i++) {
    const at = [x + (i % 8 + 0.5) / 8, y + ((i >> 3) + 0.5) / 8];
    if (at.some((v) => v < left || v > far)) continue;
    const [a, b] = at.map((v) => Math.max(left + round - v, v - (far - round), 0));
    if (a * a + b * b <= round * round) count += 1;
  }
  return count / 64;
}

// The picture as red, green, blue, alpha. The icon is `size` points wide and
// begins at left, top; `ground` is the color around it, or none.
function draw(width, height, left, top, size, ground = null) {
  const points = Buffer.alloc(4 * width * height);
  const scale = size / 128;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const shape = ground ? 1 : inside(x - left, y - top, 0, size, ROUND * scale);
      if (shape === 0) continue;
      const color = [...BLUE];
      for (const [paint, ...rectangles] of PARTS) {
        const part = Math.max(...rectangles.map((edges) =>
          covered(x - left, y - top, ...edges.map((v) => v * scale))));
        for (let i = 0; i < 3; i++) color[i] += (paint[i] - color[i]) * part;
      }
      const at = 4 * (y * width + x);
      for (let i = 0; i < 3; i++) points[at + i] = Math.round(color[i]);
      points[at + 3] = Math.round(255 * shape);
    }
  }
  return points;
}

function png(size, icon = size) {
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
  const points = draw(width, height, (width - icon) / 2, height * 0.16, icon, BLUE);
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

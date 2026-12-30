#!/usr/bin/env node
// tools/gen_environment_fixtures.mjs — deterministic, offline test/demo fixtures
// for S5 environments and textures. Also embeds small binary fixtures and the
// pinned upstream default BRDF PNG bytes into MoonBit generated data files so
// unit tests need no filesystem access (works on both js and wasm-gc targets).
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { spawnSync } from 'node:child_process';

export const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');

function runMoonFmt(relFile, check) {
  const args = check ? ['fmt', '--check', relFile] : ['fmt', relFile];
  const formatted = spawnSync('moon', args, { cwd: root, encoding: 'utf8' });
  if (formatted.error) throw formatted.error;
  if (formatted.status !== 0) {
    throw new Error(`moon fmt ${check ? '--check ' : ''}failed for ${relFile}:\n${formatted.stdout || ''}${formatted.stderr || ''}`);
  }
}

export function formatMoonBit(file) {
  // moon fmt matches workspace packages via relative paths; and a single pass is not
  // always a fixed point (e.g. inserting `///|` between a leading `//` block and `pub let`
  // only separates them with a blank line on the next pass). Iterate to fixpoint, then
  // verify with the exact `moon fmt --check` gate used by tools/ci.sh.
  const absFile = path.resolve(root, file);
  const relFile = path.relative(root, absFile).split(path.sep).join('/');
  let prev = fs.readFileSync(absFile, 'utf8');
  for (let pass = 0; pass < 4; pass++) {
    runMoonFmt(relFile, false);
    const cur = fs.readFileSync(absFile, 'utf8');
    if (cur === prev) {
      runMoonFmt(relFile, true);
      return;
    }
    prev = cur;
  }
  throw new Error(`moon fmt did not converge for ${relFile}`);
}

let fmtCounter = 0;
export function formatMoonBitText(text) {
  // moon fmt formats whole packages (a lone .mbt outside a moon.pkg package is ignored),
  // so format inside a throwaway package directory under moonbaby/ and clean it up.
  const dirName = `gen_fmt_scratch_${process.pid}_${fmtCounter++}`;
  const dir = path.join(root, 'moonbaby', dirName);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'moon.pkg'), 'import {}\n');
  const outPath = path.join(dir, 'out.mbt');
  fs.writeFileSync(outPath, text);
  try {
    formatMoonBit(outPath);
    return fs.readFileSync(outPath, 'utf8');
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}


// ── Minimal PNG encoder (RGBA8, non-interlaced) ───────────────────────────────

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td), 0);
  return Buffer.concat([len, td, crc]);
}

export function encodePngRgba(width, height, rgba) {
  const stride = width * 4;
  if (rgba.length !== stride * height) throw new Error('encodePngRgba: bad data length');
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (stride + 1)] = 0; // filter type 0 (None)
    Buffer.from(rgba.buffer, rgba.byteOffset + y * stride, stride).copy(raw, y * (stride + 1) + 1);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', zlib.deflateSync(raw, { level: 0 })),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

// ── Synthetic RGBE / HDR writers ────────────────────────────────────────────

export function encodeHdrRle(width, height, pixelFn) {
  const header = Buffer.from(`#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\n\n-Y ${height} +X ${width}\n`, 'utf8');
  const rows = [];
  for (let y = 0; y < height; y++) {
    const chans = [Buffer.alloc(width), Buffer.alloc(width), Buffer.alloc(width), Buffer.alloc(width)];
    for (let x = 0; x < width; x++) {
      const p = pixelFn(x, y);
      chans[0][x] = p[0];
      chans[1][x] = p[1];
      chans[2][x] = p[2];
      chans[3][x] = p[3];
    }
    const scan = Buffer.alloc(4 + width * 5 + 64);
    scan[0] = 2;
    scan[1] = 2;
    scan[2] = (width >> 8) & 0x7f;
    scan[3] = width & 0xff;
    let o = 4;
    for (let ch = 0; ch < 4; ch++) {
      let i = 0;
      while (i < width) {
        const chunk = Math.min(128, width - i);
        // Literal packet of `chunk` bytes (simplest valid new-style encoding).
        scan[o++] = chunk;
        for (let k = 0; k < chunk; k++) scan[o++] = chans[ch][i + k];
        i += chunk;
      }
    }
    rows.push(scan.subarray(0, o));
  }
  return Buffer.concat([header, ...rows]);
}

export function encodeHdrFlat(width, height, pixelFn) {
  const header = Buffer.from(`#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y ${height} +X ${width}\n`, 'utf8');
  const body = Buffer.alloc(width * height * 4);
  let o = 0;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const p = pixelFn(x, y);
      body[o++] = p[0];
      body[o++] = p[1];
      body[o++] = p[2];
      body[o++] = p[3];
    }
  }
  return Buffer.concat([header, body]);
}

// ── .env container ──────────────────────────────────────────────────────────

export function buildSyntheticEnv(width = 8) {
  const mipCount = Math.floor(Math.log2(width)) + 1;
  const irrKeys = ['x', 'y', 'z', 'xx', 'yy', 'zz', 'yz', 'zx', 'xy'];
  const irr = {};
  irrKeys.forEach((k, i) => {
    irr[k] = [
      0.18 + i * 0.013,
      0.16 + i * 0.011,
      0.14 + i * 0.009,
    ];
  });
  const mipmaps = [];
  const pngs = [];
  let position = 0;
  const faceColors = [
    [220, 70, 50],
    [50, 70, 220],
    [240, 220, 130],
    [80, 170, 90],
    [210, 140, 60],
    [70, 190, 200],
  ];
  for (let mip = 0; mip < mipCount; mip++) {
    const sz = Math.max(1, width >> mip);
    const scale = 1 / (mip + 1.5);
    for (let face = 0; face < 6; face++) {
      const rgba = new Uint8Array(sz * sz * 4);
      for (let i = 0; i < sz * sz; i++) {
        const shade = 0.75 + 0.25 * (((i % sz) + ((i / sz) | 0)) / Math.max(1, sz));
        rgba[i * 4] = Math.min(255, Math.round(faceColors[face][0] * scale * shade + 24));
        rgba[i * 4 + 1] = Math.min(255, Math.round(faceColors[face][1] * scale * shade + 24));
        rgba[i * 4 + 2] = Math.min(255, Math.round(faceColors[face][2] * scale * shade + 24));
        rgba[i * 4 + 3] = 255;
      }
      const png = encodePngRgba(sz, sz, rgba);
      mipmaps.push({ position, length: png.length });
      pngs.push(png);
      position += png.length;
    }
  }
  const manifest = JSON.stringify({
    width,
    imageType: 'image/png',
    irradiance: irr,
    specular: { mipmaps },
  });
  const manifestBuf = Buffer.from(manifest, 'utf8');
  const magic = Buffer.from([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36]);
  const nul = Buffer.from([0]);
  return Buffer.concat([magic, manifestBuf, nul, ...pngs]);
}

// ── KTX1 BC1 fixture ────────────────────────────────────────────────────────

function bc1SolidBlock(rgb565) {
  const b = Buffer.alloc(8);
  b.writeUInt16LE(rgb565, 0);
  b.writeUInt16LE(rgb565, 2);
  b.writeUInt32LE(0, 4); // all indices select color0
  return b;
}

export function buildKtx1Bc1(width = 16, height = 8) {
  const colors = [0xf800, 0x07e0, 0x001f, 0xffff, 0xffe0, 0x07ff, 0xf81f, 0x8410];
  const header = Buffer.alloc(64);
  Buffer.from([0xab, 0x4b, 0x54, 0x58, 0x20, 0x31, 0x31, 0xbb, 0x0d, 0x0a, 0x1a, 0x0a]).copy(header, 0);
  header.writeUInt32LE(0x04030201, 12);
  header.writeUInt32LE(0, 16); // glType
  header.writeUInt32LE(0x83f0, 24); // glFormat COMPRESSED_RGB_S3TC_DXT1_EXT (upstream writes 0 in glFormat; loader requires glFormat == 0)
  header.writeUInt32LE(0, 24); // glFormat = 0 per loader check
  header.writeUInt32LE(0x83f0, 28); // glInternalFormat = COMPRESSED_RGB_S3TC_DXT1_EXT
  header.writeUInt32LE(width, 36);
  header.writeUInt32LE(height, 40);
  header.writeUInt32LE(0, 44); // pixelDepth
  header.writeUInt32LE(0, 48); // arrayElements
  header.writeUInt32LE(1, 52); // numberOfFaces
  const levels = Math.floor(Math.log2(Math.max(width, height))) + 1;
  header.writeUInt32LE(levels, 56);
  header.writeUInt32LE(0, 60); // bytesOfKeyValueData
  const mips = [];
  for (let m = 0; m < levels; m++) {
    const w = Math.max(1, width >> m);
    const h = Math.max(1, height >> m);
    const bw = Math.ceil(w / 4);
    const bh = Math.ceil(h / 4);
    const data = Buffer.alloc(bw * bh * 8);
    const block = bc1SolidBlock(colors[m % colors.length]);
    for (let i = 0; i < bw * bh; i++) block.copy(data, i * 8);
    const entry = Buffer.alloc(4 + data.length + ((4 - (data.length % 4)) % 4));
    entry.writeUInt32LE(data.length, 0);
    data.copy(entry, 4);
    mips.push(entry);
  }
  return Buffer.concat([header, ...mips]);
}

// ── KTX2 UASTC fixture (exact upstream test fixture bytes) ──────────────────
// Source: packages/babylon-lite tests/lite/integration/fixtures/spec-gloss-occlusion-ktx2.ts
// (Apache-2.0, @babylonjs/lite@1.48.0) — UASTC blocks from Basis Universal 1.16.3.
export function buildKtx2Uastc() {
  const baseBlock = Buffer.alloc(16);
  baseBlock.set([0x97, 0xfb, 0x63, 0x0b, 0x20, 0xeb, 0xa6, 0x01]);
  const lowerBlock = Buffer.alloc(16);
  lowerBlock.set([0xb7, 0x66, 0x75, 0x0b, 0xa0, 0x50, 0xf8, 0x01]);
  const blockSize = 16;
  const baseSize = 4 * blockSize;
  const lowerSize = blockSize;
  const headerSize = 80;
  const levelCount = 2;
  const dfdOffset = headerSize + levelCount * 24;
  const descriptorSize = 24 + 16;
  const dfdSize = 4 + descriptorSize;
  const kvdOffset = dfdOffset + dfdSize;
  const writerEntry = Buffer.from('KTXwriter\0Basis Universal 1.16\0');
  const kvdSize = 4 + Math.ceil(writerEntry.length / 4) * 4;
  const lowerOffset = Math.ceil((kvdOffset + kvdSize) / blockSize) * blockSize;
  const baseOffset = lowerOffset + lowerSize;
  const bytes = Buffer.alloc(baseOffset + baseSize);
  bytes.set([0xab, 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb, 0x0d, 0x0a, 0x1a, 0x0a]);
  bytes.writeUInt32LE(1, 16);
  bytes.writeUInt32LE(8, 20);
  bytes.writeUInt32LE(8, 24);
  bytes.writeUInt32LE(1, 36);
  bytes.writeUInt32LE(levelCount, 40);
  bytes.writeUInt32LE(dfdOffset, 48);
  bytes.writeUInt32LE(dfdSize, 52);
  bytes.writeUInt32LE(kvdOffset, 56);
  bytes.writeUInt32LE(kvdSize, 60);
  for (const [level, offset, size] of [[0, baseOffset, baseSize], [1, lowerOffset, lowerSize]]) {
    const entry = headerSize + level * levelIndexSize();
    bytes.writeBigUInt64LE(BigInt(offset), entry);
    bytes.writeBigUInt64LE(BigInt(size), entry + 8);
    bytes.writeBigUInt64LE(BigInt(size), entry + 16);
  }
  bytes.writeUInt32LE(dfdSize, dfdOffset);
  const descriptor = dfdOffset + 4;
  bytes.writeUInt16LE(2, descriptor + 4);
  bytes.writeUInt16LE(descriptorSize, descriptor + 6);
  bytes.set([166, 1, 1, 0], descriptor + 8);
  bytes.set([3, 3, 0, 0], descriptor + 12);
  bytes[descriptor + 16] = blockSize;
  const sample = descriptor + 24;
  bytes[sample + 2] = blockSize * 8 - 1;
  bytes[sample + 3] = 3;
  bytes.writeUInt32LE(0xffffffff, sample + 12);
  bytes.writeUInt32LE(writerEntry.length, kvdOffset);
  bytes.set(writerEntry, kvdOffset + 4);
  bytes.set(lowerBlock, lowerOffset);
  bytes.fill(baseBlock, baseOffset);
  return bytes;
}
function levelIndexSize() { return 24; }

// ── Default BRDF LUT PNG from pinned upstream npm package ───────────────────

export function defaultBrdfPng() {
  const src = fs.readFileSync(path.join(root, '.repos/@babylonjs/lite/lib/loader-env/default-brdf.js'), 'utf8');
  const m = src.match(/data:image\/png;base64,([A-Za-z0-9+/=]+)/);
  if (!m) throw new Error('default BRDF base64 not found in pinned upstream default-brdf.js');
  return Buffer.from(m[1], 'base64');
}

export function moonbitBytesLiteral(buf) {
  let out = 'b"';
  for (const b of buf) out += '\\x' + b.toString(16).padStart(2, '0');
  return out + '"';
}

function writeFixtureDir() {
  const dir = path.join(root, 'demo/assets/environment');
  const ktxDir = path.join(dir, 'ktx1');
  const cubeDir = path.join(dir, 'cube');
  const ktx2Dir = path.join(dir, 'ktx2');
  for (const d of [dir, ktxDir, cubeDir, ktx2Dir]) fs.mkdirSync(d, { recursive: true });
  for (const legacy of ['px', 'nx', 'py', 'ny', 'pz', 'nz']) {
    fs.rmSync(path.join(cubeDir, `${legacy}.png`), { force: true });
  }

  const hdrFlat = encodeHdrFlat(8, 2, (x, y) => [
    64 + x * 12, 40 + y * 60, 30 + x * 5, x % 3 === 0 ? 0 : 136,
  ]);
  const hdrRle = encodeHdrRle(16, 4, (x, y) => [
    (x * 13 + y * 7) % 256, (x * 5 + y * 31) % 256, (x * 9 + y * 3) % 256, 128 + ((x + y) % 8),
  ]);
  fs.writeFileSync(path.join(dir, 'synthetic-rle.hdr'), hdrRle);
  fs.writeFileSync(path.join(dir, 'synthetic-flat.hdr'), hdrFlat);

  const env = buildSyntheticEnv(8);
  fs.writeFileSync(path.join(dir, 'synthetic.env'), env);
  fs.writeFileSync(path.join(dir, 'brdf-lut.png'), defaultBrdfPng());

  // Six-face directional cube (64x64 PNG, vivid distinct colors + sky gradient).
  const faceSpec = {
    px: [220, 60, 50], nx: [40, 70, 210], py: [235, 230, 215],
    ny: [70, 85, 60], pz: [230, 170, 40], nz: [50, 190, 165],
  };
  for (const [name, col] of Object.entries(faceSpec)) {
    const sz = 64;
    const rgba = new Uint8Array(sz * sz * 4);
    for (let y = 0; y < sz; y++) {
      for (let x = 0; x < sz; x++) {
        const i = (y * sz + x) * 4;
        const band = Math.floor(y / 16) % 2 === 0 ? 1 : 0.72;
        rgba[i] = Math.min(255, Math.round(col[0] * band));
        rgba[i + 1] = Math.min(255, Math.round(col[1] * band));
        rgba[i + 2] = Math.min(255, Math.round(col[2] * band));
        rgba[i + 3] = 255;
      }
    }
    fs.writeFileSync(path.join(cubeDir, `sky_${name}.png`), encodePngRgba(sz, sz, rgba));
  }

  const ktx1 = buildKtx1Bc1(16, 8);
  fs.writeFileSync(path.join(ktxDir, 'color-bc.ktx'), ktx1);
  // Fallback PNG for KTX1 loader tests (red/blue checker).
  const fb = new Uint8Array(16 * 16 * 4);
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const i = (y * 16 + x) * 4;
      const on = ((x >> 2) + (y >> 2)) % 2 === 0;
      fb[i] = on ? 235 : 40;
      fb[i + 1] = on ? 200 : 60;
      fb[i + 2] = on ? 40 : 235;
      fb[i + 3] = 255;
    }
  }
  fs.writeFileSync(path.join(ktxDir, 'color.png'), encodePngRgba(16, 16, fb));

  const ktx2 = buildKtx2Uastc();
  fs.writeFileSync(path.join(ktx2Dir, 'color-uastc.ktx2'), ktx2);

  // Embed small binary fixtures for pure MoonBit unit tests (js + wasm-gc).
  const out = [
    '// Generated by tools/gen_environment_fixtures.mjs — DO NOT EDIT.',
    '// Synthetic test fixtures (self-generated) and upstream Apache-2.0 default BRDF PNG.',
    '',
    'pub let fixture_hdr_rle : Bytes = ' + moonbitBytesLiteral(hdrRle),
    '',
    'pub let fixture_hdr_flat : Bytes = ' + moonbitBytesLiteral(hdrFlat),
    '',
    'pub let fixture_env_bytes : Bytes = ' + moonbitBytesLiteral(env),
    '',
    'pub let fixture_ktx1_bc1 : Bytes = ' + moonbitBytesLiteral(ktx1),
    '',
  ];
  fs.writeFileSync(path.join(root, 'moonbaby/environment/generated_environment_fixtures.mbt'), out.join('\n'));
  formatMoonBit(path.join(root, 'moonbaby/environment/generated_environment_fixtures.mbt'));

  const envDir = path.join(root, 'moonbaby/environment');
  const brdfBytes = defaultBrdfPng();
  const brdfLines = [];
  brdfLines.push('// Generated by tools/gen_environment_fixtures.mjs — DO NOT EDIT.');
  brdfLines.push('// Default BRDF LUT PNG from @babylonjs/lite@1.48.0 assets/brdf-lut.png (Apache-2.0).');
  brdfLines.push('// Embedded as chunk strings so pure code can build a PNG Blob at the browser boundary.');
  brdfLines.push('');
  brdfLines.push('///|');
  brdfLines.push('pub let default_brdf_base64 : String =');
  const b64 = brdfBytes.toString('base64');
  for (let i = 0; i < b64.length; i += 240) {
    const chunk = b64.slice(i, i + 240);
    brdfLines.push('  "' + chunk + (i + 240 < b64.length ? '" +' : '"'));
  }
  fs.writeFileSync(path.join(envDir, 'generated_default_brdf.mbt'), brdfLines.join('\n') + '\n');
  formatMoonBit(path.join(envDir, 'generated_default_brdf.mbt'));

  fs.writeFileSync(path.join(dir, 'SOURCES.md'), `# Environment test & demo asset sources

## \`studio_small_09_1k.hdr\`
- Title: Studio Small 09 (1K HDR)
- Author: Sergej Majboroda
- Source page: https://polyhaven.com/a/studio_small_09
- License: CC0 1.0 Universal (https://polyhaven.com/license)
- Direct URL: https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/studio_small_09_1k.hdr
- Size: 1,615,248 bytes
- MD5: \`d5d7eb9d26d341d6aa4d11c1a54fd97c\`
- SHA-256: \`e7cfda5f4e98e623db12b8bfd0184e048488e4855d9c83e2751fb44a32e80c45\`

## Generated synthetic fixtures
\`synthetic-rle.hdr\`, \`synthetic-flat.hdr\`, \`synthetic.env\`, \`cube/*.png\`, \`ktx1/*\` and \`ktx2/color-uastc.ktx2\`
are generated deterministically offline by \`tools/gen_environment_fixtures.mjs\`.
The UASTC container layout and blocks are taken from upstream
\`@babylonjs/lite@1.48.0\` \`tests/lite/integration/fixtures/spec-gloss-occlusion-ktx2.ts\` (Apache-2.0).

## \`brdf-lut.png\`
Extracted verbatim from pinned \`@babylonjs/lite@1.48.0\` \`assets/brdf-lut.png\` (Apache-2.0).
`);
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  fs.mkdirSync(path.join(root, 'moonbaby/environment'), { recursive: true });
  writeFixtureDir();
  console.log('gen_environment_fixtures: OK');
}

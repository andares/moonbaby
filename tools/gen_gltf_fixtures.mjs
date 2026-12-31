#!/usr/bin/env node
// Deterministic glTF/GLB fixtures for pure tests, browser tests and demo05.
// All geometry is synthetic; BoomBox is fetched separately from Khronos.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import {
  encodePngRgba,
  formatMoonBitText,
  moonbitBytesLiteral,
} from './gen_environment_fixtures.mjs';

export const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');

function align4(n) { return (n + 3) & ~3; }
function u16Array(values) { const b = Buffer.alloc(values.length * 2); values.forEach((v, i) => b.writeUInt16LE(v, i * 2)); return b; }
function f32Array(values) { const b = Buffer.alloc(values.length * 4); values.forEach((v, i) => b.writeFloatLE(v, i * 4)); return b; }
function u8Array(values) { return Buffer.from(values); }

function makeGlb(json, bin) {
  const jsonBuf = Buffer.from(JSON.stringify(json), 'utf8');
  const jsonPad = align4(jsonBuf.length);
  const jsonChunk = Buffer.alloc(jsonPad, 0x20);
  jsonBuf.copy(jsonChunk);
  const binPad = align4(bin.length);
  const binChunk = Buffer.alloc(binPad, 0);
  bin.copy(binChunk);
  const total = 12 + 8 + jsonChunk.length + 8 + binChunk.length;
  const out = Buffer.alloc(total);
  out.writeUInt32LE(0x46546c67, 0);
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(total, 8);
  out.writeUInt32LE(jsonChunk.length, 12);
  out.writeUInt32LE(0x4e4f534a, 16);
  jsonChunk.copy(out, 20);
  const off = 20 + jsonChunk.length;
  out.writeUInt32LE(binChunk.length, off);
  out.writeUInt32LE(0x004e4942, off + 4);
  binChunk.copy(out, off + 8);
  return out;
}

function accessor(bufferView, componentType, count, type, extra = {}) {
  return { bufferView, componentType, count, type, ...extra };
}

function coreTriangle() {
  const positions = f32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]);
  const normals = f32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]);
  const uvs = f32Array([0, 0, 1, 0, 0, 1]);
  const indices = u16Array([0, 1, 2]);
  const parts = [positions, normals, uvs, indices];
  const offsets = [];
  let len = 0;
  for (const p of parts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [{ name: 'TriNode', mesh: 0, translation: [0, 0, 0] }],
    meshes: [{ name: 'TriMesh', primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ name: 'FactorMat', pbrMetallicRoughness: { baseColorFactor: [0.8, 0.6, 0.4, 1], metallicFactor: 0.25, roughnessFactor: 0.75 } }],
    accessors: [
      accessor(0, 5126, 3, 'VEC3'),
      accessor(1, 5126, 3, 'VEC3'),
      accessor(2, 5126, 3, 'VEC2'),
      accessor(3, 5123, 3, 'SCALAR'),
    ],
    bufferViews: parts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

function interleavedQuad() {
  const verts = [
    // pos, normal, uv
    -0.5, 0, -0.5, 0, 1, 0, 0, 0,
    0.5, 0, -0.5, 0, 1, 0, 1, 0,
    0.5, 0, 0.5, 0, 1, 0, 1, 1,
    -0.5, 0, 0.5, 0, 1, 0, 0, 1,
  ];
  const vbuf = f32Array(verts);
  const idx = u16Array([0, 1, 2, 0, 2, 3]);
  const bin = Buffer.alloc(align4(vbuf.length) + align4(idx.length));
  vbuf.copy(bin, 0);
  idx.copy(bin, align4(vbuf.length));
  const json = {
    asset: { version: '2.0' },
    scenes: [{ nodes: [0] }],
    nodes: [{ name: 'InterleavedQuad', mesh: 0 }],
    meshes: [{ name: 'Quad', primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ pbrMetallicRoughness: { baseColorFactor: [0.2, 0.8, 0.3, 1] } }],
    accessors: [
      accessor(0, 5126, 4, 'VEC3', { byteOffset: 0 }),
      accessor(0, 5126, 4, 'VEC3', { byteOffset: 12 }),
      accessor(0, 5126, 4, 'VEC2', { byteOffset: 24 }),
      accessor(1, 5123, 6, 'SCALAR'),
    ],
    bufferViews: [
      { buffer: 0, byteOffset: 0, byteLength: vbuf.length, byteStride: 32 },
      { buffer: 0, byteOffset: align4(vbuf.length), byteLength: idx.length },
    ],
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

function sparseTriangle() {
  const basePos = f32Array(new Array(9).fill(0));
  const sparseIndices = u8Array([0, 1, 2]);
  const sparseValues = f32Array([0, 0, 0, 2, 0, 0, 0, 2, 0]);
  const normals = f32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]);
  const idx = u16Array([0, 1, 2]);
  const parts = [basePos, sparseIndices, sparseValues, normals, idx];
  const offsets = [];
  let len = 0;
  for (const p of parts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0 }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0, NORMAL: 1 }, indices: 2 }] }],
    accessors: [
      { bufferView: 0, componentType: 5126, count: 3, type: 'VEC3', sparse: { count: 3, indices: { bufferView: 1, componentType: 5121 }, values: { bufferView: 2 } } },
      accessor(3, 5126, 3, 'VEC3'),
      accessor(4, 5123, 3, 'SCALAR'),
    ],
    bufferViews: parts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

function externalPair(png) {
  const positions = f32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0]);
  const normals = f32Array([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1]);
  const uvs = f32Array([0, 0, 1, 0, 1, 1, 0, 1]);
  const idx = u16Array([0, 1, 2, 0, 2, 3]);
  const b0Parts = [positions, normals, uvs];
  const b0Offsets = [];
  let b0Len = 0;
  for (const p of b0Parts) { b0Offsets.push(b0Len); b0Len += align4(p.length); }
  const b0 = Buffer.alloc(b0Len);
  b0Parts.forEach((p, i) => p.copy(b0, b0Offsets[i]));
  const b1 = align4(idx.length) === idx.length ? idx : Buffer.concat([idx, Buffer.alloc(4 - (idx.length % 4))]);
  const json = {
    asset: { version: '2.0' },
    scenes: [{ nodes: [0] }],
    nodes: [{ name: 'ExternalQuad', mesh: 0 }],
    meshes: [{ name: 'ExternalQuad', primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ name: 'ExternalMat', pbrMetallicRoughness: { baseColorTexture: { index: 0 }, metallicFactor: 0.1, roughnessFactor: 0.6 } }],
    textures: [{ source: 0 }],
    images: [{ uri: 'external.png', mimeType: 'image/png' }],
    accessors: [
      accessor(0, 5126, 4, 'VEC3'),
      accessor(1, 5126, 4, 'VEC3'),
      accessor(2, 5126, 4, 'VEC2'),
      accessor(3, 5123, 6, 'SCALAR'),
    ],
    bufferViews: [
      ...b0Parts.map((p, i) => ({ buffer: 0, byteOffset: b0Offsets[i], byteLength: p.length })),
      { buffer: 1, byteOffset: 0, byteLength: idx.length },
    ],
    buffers: [
      { uri: 'external0.bin', byteLength: b0.length },
      { uri: 'external1.bin', byteLength: b1.length },
    ],
  };
  return { json: Buffer.from(JSON.stringify(json), 'utf8'), b0, b1, png };
}

function cubeGeometry() {
  const faces = [
    [[1,0,0],[0,0,-1],[0,1,0]],
    [[-1,0,0],[0,0,1],[0,1,0]],
    [[0,1,0],[1,0,0],[0,0,-1]],
    [[0,-1,0],[1,0,0],[0,0,1]],
    [[0,0,1],[1,0,0],[0,1,0]],
    [[0,0,-1],[-1,0,0],[0,1,0]],
  ];
  const pos = [], norm = [], uv = [], idx = [];
  faces.forEach(([n, u, v], f) => {
    const base = f * 4;
    for (const [su, sv] of [[-1,-1],[1,-1],[1,1],[-1,1]]) {
      pos.push(n[0]*0.5 + u[0]*su*0.5 + v[0]*sv*0.5,
               n[1]*0.5 + u[1]*su*0.5 + v[1]*sv*0.5,
               n[2]*0.5 + u[2]*su*0.5 + v[2]*sv*0.5);
      norm.push(n[0], n[1], n[2]);
      uv.push((su + 1) / 2, (sv + 1) / 2);
    }
    idx.push(base, base + 1, base + 2, base, base + 2, base + 3);
  });
  return { pos: f32Array(pos), norm: f32Array(norm), uv: f32Array(uv), idx: u16Array(idx), vertexCount: 24, indexCount: 36 };
}

function instancingGlb() {
  const g = cubeGeometry();
  const trans = [];
  for (let z = -1; z <= 1; z++) for (let x = -1; x <= 1; x++) trans.push(x * 1.5, 0, z * 1.5);
  const translations = f32Array(trans);
  const parts = [g.pos, g.norm, g.uv, g.idx, translations];
  const offsets = [];
  let len = 0;
  for (const p of parts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    extensionsUsed: ['EXT_mesh_gpu_instancing'],
    scenes: [{ nodes: [0] }],
    nodes: [{ name: 'InstancedCubeNode', mesh: 0, extensions: { EXT_mesh_gpu_instancing: { attributes: { TRANSLATION: 4 } } } }],
    meshes: [{ name: 'InstancedCube', primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ pbrMetallicRoughness: { baseColorFactor: [0.3, 0.7, 0.9, 1], metallicFactor: 0.2, roughnessFactor: 0.5 } }],
    accessors: [
      accessor(0, 5126, 24, 'VEC3'),
      accessor(1, 5126, 24, 'VEC3'),
      accessor(2, 5126, 24, 'VEC2'),
      accessor(3, 5123, 36, 'SCALAR'),
      accessor(4, 5126, 9, 'VEC3'),
    ],
    bufferViews: parts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

function textureTransformGlb() {
  const sz = 16;
  const rgba = new Uint8Array(sz * sz * 4);
  for (let y = 0; y < sz; y++) for (let x = 0; x < sz; x++) {
    const i = (y * sz + x) * 4;
    rgba[i] = x < 8 ? 240 : 30;
    rgba[i + 1] = y < 8 ? 220 : 40;
    rgba[i + 2] = 60;
    rgba[i + 3] = 255;
  }
  const png = encodePngRgba(sz, sz, rgba);
  const g = cubeGeometry();
  const uvs2 = f32Array(new Array(24 * 2).fill(0).map((_, i) => (i % 2 === 0 ? 0.5 : 0.25)));
  const parts = [g.pos, g.norm, g.uv, g.idx, uvs2, png];
  const offsets = [];
  let len = 0;
  for (const p of parts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    extensionsUsed: ['KHR_texture_transform'],
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0 }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2, TEXCOORD_1: 4 }, indices: 3, material: 0 }] }],
    materials: [{
      pbrMetallicRoughness: {
        baseColorTexture: { index: 0, extensions: { KHR_texture_transform: { scale: [2, 1], offset: [0.25, 0], rotation: 0.5 } } },
        metallicFactor: 0.0, roughnessFactor: 0.8,
      },
      occlusionTexture: { index: 1, texCoord: 1, strength: 0.5 },
    }],
    textures: [{ source: 0 }, { source: 0 }],
    images: [{ bufferView: 5, mimeType: 'image/png' }],
    accessors: [
      accessor(0, 5126, 24, 'VEC3'),
      accessor(1, 5126, 24, 'VEC3'),
      accessor(2, 5126, 24, 'VEC2'),
      accessor(3, 5123, 36, 'SCALAR'),
      accessor(4, 5126, 24, 'VEC2'),
    ],
    bufferViews: parts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}


// KTX2 container holding a single uncompressed linear R8G8B8A8_UNORM level.
// Decoded losslessly by the pinned babylon.ktx2Decoder.js UncompressedRGBA32Transcoder.
export function buildKtx2Rgba8(width, height, rgba) {
  const pixelBytes = width * height * 4;
  if (rgba.length !== pixelBytes) throw new Error('buildKtx2Rgba8: bad RGBA byte length');
  const headerSize = 80;
  const levelIndexSize = 24;
  const descBlockSize = 24 + 16 * 4;
  const dfdSize = 4 + descBlockSize;
  const dfdOffset = headerSize + levelIndexSize;
  const kvdOffset = dfdOffset + dfdSize;
  const kvdEntry = Buffer.from('KTXwriter\0moonbaby synthetic RGBA8\0', 'utf8');
  const kvdSize = 4 + kvdEntry.length + ((4 - (kvdEntry.length % 4)) % 4);
  const dataOffset = (kvdOffset + kvdSize + 7) & ~7;
  const out = Buffer.alloc(dataOffset + pixelBytes);
  Buffer.from([0xab, 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb, 0x0d, 0x0a, 0x1a, 0x0a]).copy(out, 0);
  out.writeUInt32LE(37, 12); // VK_FORMAT_R8G8B8A8_UNORM
  out.writeUInt32LE(1, 16); // typeSize
  out.writeUInt32LE(width, 20);
  out.writeUInt32LE(height, 24);
  out.writeUInt32LE(0, 28); // pixelDepth
  out.writeUInt32LE(0, 32); // layerCount
  out.writeUInt32LE(1, 36); // faceCount
  out.writeUInt32LE(1, 40); // levelCount
  out.writeUInt32LE(0, 44); // supercompressionScheme = None
  out.writeUInt32LE(dfdOffset, 48);
  out.writeUInt32LE(dfdSize, 52);
  out.writeUInt32LE(kvdOffset, 56);
  out.writeUInt32LE(kvdSize, 60);
  out.writeBigUInt64LE(0n, 64); // sgdByteOffset
  out.writeBigUInt64LE(0n, 72); // sgdByteLength
  out.writeBigUInt64LE(BigInt(dataOffset), 80);
  out.writeBigUInt64LE(BigInt(pixelBytes), 88);
  out.writeBigUInt64LE(BigInt(pixelBytes), 96);

  out.writeUInt32LE(dfdSize, dfdOffset);
  const d = dfdOffset + 4;
  out.writeUInt16LE(0, d); // vendorId
  out.writeUInt16LE(0, d + 2); // descriptorType = KHR_DF_KHR
  out.writeUInt16LE(2, d + 4); // versionNumber = 2
  out.writeUInt16LE(descBlockSize, d + 6);
  out.set([1, 1, 1, 0], d + 8); // RGBSDA, BT709, linear, flags=0
  out.set([0, 0, 0, 0], d + 12); // texelBlockDimension (1x1x1x1 minus 1)
  out.set([4, 0, 0, 0, 0, 0, 0, 0], d + 16); // bytesPlane
  const channels = [0, 1, 2, 15];
  for (let i = 0; i < 4; i++) {
    const s = d + 24 + i * 16;
    out.writeUInt16LE(i * 8, s); // bitOffset
    out.writeUInt8(7, s + 2); // bitLength minus 1 = 7
    out.writeUInt8(channels[i], s + 3); // channelType
    out.writeUInt32LE(0, s + 8); // sampleLower
    out.writeUInt32LE(255, s + 12); // sampleUpper
  }

  out.writeUInt32LE(kvdEntry.length, kvdOffset);
  kvdEntry.copy(out, kvdOffset + 4);
  Buffer.from(rgba.buffer, rgba.byteOffset, rgba.byteLength).copy(out, dataOffset);
  return out;
}

// Distinct 2x2 linear RGBA samples for KTX2 ORM compositing:
// MR G (roughness) != B (metallic) everywhere; occlusion R replaces MR R and
// differs from both composited G and B at every pixel.
export const ORM_MR_RGBA = Object.freeze([
  16, 64, 208, 255, 24, 128, 180, 255,
  32, 192, 96, 255, 40, 230, 40, 255,
]);
export const ORM_OCC_RGBA = Object.freeze([
  210, 11, 222, 255, 150, 22, 233, 255,
  95, 33, 244, 255, 50, 44, 205, 255,
]);

function ormCompositeGlb(ktx2) {
  const g = cubeGeometry();
  const png0 = encodePngRgba(2, 2, new Uint8Array([
    255, 40, 40, 255, 40, 255, 40, 255,
    40, 40, 255, 255, 255, 255, 255, 255,
  ]));
  const png1 = encodePngRgba(2, 2, new Uint8Array([
    40, 255, 40, 255, 255, 40, 40, 255,
    40, 40, 255, 255, 255, 255, 255, 255,
  ]));
  const img0 = ktx2 ? buildKtx2Rgba8(2, 2, Uint8Array.from(ORM_MR_RGBA)) : png0;
  const img1 = ktx2 ? buildKtx2Rgba8(2, 2, Uint8Array.from(ORM_OCC_RGBA)) : png1;
  const parts = [g.pos, g.norm, g.uv, g.idx, img0, img1];
  const offsets = [];
  let len = 0;
  for (const p of parts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    extensionsUsed: ktx2 ? ['KHR_texture_basisu'] : [],
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0 }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ pbrMetallicRoughness: { metallicRoughnessTexture: { index: 0 }, metallicFactor: 0.2, roughnessFactor: 0.6 }, occlusionTexture: { index: 1 } }],
    textures: ktx2
      ? [{ extensions: { KHR_texture_basisu: { source: 0 } } }, { extensions: { KHR_texture_basisu: { source: 1 } } }]
      : [{ source: 0 }, { source: 1 }],
    images: ktx2
      ? [{ bufferView: 4, mimeType: 'image/ktx2' }, { bufferView: 5, mimeType: 'image/ktx2' }]
      : [{ bufferView: 4, mimeType: 'image/png' }, { bufferView: 5, mimeType: 'image/png' }],
    accessors: [
      accessor(0, 5126, 24, 'VEC3'),
      accessor(1, 5126, 24, 'VEC3'),
      accessor(2, 5126, 24, 'VEC2'),
      accessor(3, 5123, 36, 'SCALAR'),
    ],
    bufferViews: parts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

function basisuGlb() {
  const ktxPath = path.join(root, 'demo/assets/environment/ktx2/color-uastc.ktx2');
  if (!fs.existsSync(ktxPath)) return null;
  const ktx2 = fs.readFileSync(ktxPath);
  const g = cubeGeometry();
  const parts = [g.pos, g.norm, g.uv, g.idx, ktx2];
  const offsets = [];
  let len = 0;
  for (const p of parts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    extensionsUsed: ['KHR_texture_basisu'],
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0 }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ pbrMetallicRoughness: { baseColorTexture: { index: 0 }, metallicFactor: 0.0, roughnessFactor: 0.8 } }],
    textures: [{ extensions: { KHR_texture_basisu: { source: 0 } } }],
    images: [{ bufferView: 4, mimeType: 'image/ktx2' }],
    accessors: [
      accessor(0, 5126, 24, 'VEC3'),
      accessor(1, 5126, 24, 'VEC3'),
      accessor(2, 5126, 24, 'VEC2'),
      accessor(3, 5123, 36, 'SCALAR'),
    ],
    bufferViews: parts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

// 4x4 lossless WebP (VP8L) of four 2x2 color quadrants, encoded offline once with
// Pillow/libwebp (lossless=True, method=6, exact=True) and embedded as constant
// bytes so generation never needs Python or network access.
export const WEBP_TEXTURE_BASE64 =
  'UklGRjQAAABXRUJQVlA4TCcAAAAvA8AAAIVAgNjRJNuSCYEAcaJIswRNAgFiQpYmD477HwSRZft+GA4A';
export function webpTextureBytes() {
  const b = Buffer.from(WEBP_TEXTURE_BASE64, 'base64');
  if (b.toString('ascii', 0, 4) !== 'RIFF' || b.toString('ascii', 8, 12) !== 'WEBP' ||
      b.toString('ascii', 12, 16) !== 'VP8L' || b.readUInt32LE(4) + 8 !== b.length) {
    throw new Error('embedded WebP fixture is not a valid RIFF/WEBP VP8L container');
  }
  return b;
}

function cubeGlb({
  parts = [],
  materials,
  textures = [],
  images = [],
  nodes,
  extensionsUsed = [],
  rootJson = {},
  extraAccessors = [],
  meshAttrs = { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 },
}) {
  const g = cubeGeometry();
  const allParts = [g.pos, g.norm, g.uv, g.idx, ...parts];
  const offsets = [];
  let len = 0;
  for (const p of allParts) { offsets.push(len); len += align4(p.length); }
  const bin = Buffer.alloc(len);
  allParts.forEach((p, i) => p.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    ...(extensionsUsed.length ? { extensionsUsed } : {}),
    scene: 0,
    scenes: [{ nodes: nodes.map((_, i) => i) }],
    nodes,
    meshes: [{ primitives: [{ attributes: meshAttrs, indices: 3, material: 0 }] }],
    materials,
    ...(textures.length ? { textures } : {}),
    ...(images.length ? { images } : {}),
    accessors: [
      accessor(0, 5126, 24, 'VEC3'),
      accessor(1, 5126, 24, 'VEC3'),
      accessor(2, 5126, 24, 'VEC2'),
      accessor(3, 5123, 36, 'SCALAR'),
      ...extraAccessors,
    ],
    bufferViews: allParts.map((p, i) => ({ buffer: 0, byteOffset: offsets[i], byteLength: p.length })),
    buffers: [{ byteLength: bin.length }],
    ...rootJson,
  };
  return makeGlb(json, bin);
}

function webpGlb() {
  // Deliberately distinguish the PNG fallback from the WebP source: the
  // browser assertion requires the WebP-specific 4x4 image, never this 2x2 PNG.
  const fallbackPng = encodePngRgba(2, 2, new Uint8Array([
    255, 0, 255, 255, 255, 0, 255, 255,
    255, 0, 255, 255, 255, 0, 255, 255,
  ]));
  return cubeGlb({
    parts: [webpTextureBytes(), fallbackPng],
    extensionsUsed: ['EXT_texture_webp'],
    materials: [{
      name: 'WebpMat',
      pbrMetallicRoughness: { baseColorTexture: { index: 0 }, metallicFactor: 0.0, roughnessFactor: 0.8 },
    }],
    textures: [{ source: 1, extensions: { EXT_texture_webp: { source: 0 } } }],
    images: [{ bufferView: 4, mimeType: 'image/webp' }, { bufferView: 5, mimeType: 'image/png' }],
    nodes: [{ name: 'WebpCube', mesh: 0 }],
  });
}

function emissiveStrengthGlb() {
  const emissivePng = encodePngRgba(4, 4, new Uint8Array([
    255, 40, 220, 255, 40, 230, 255, 255, 255, 40, 220, 255, 40, 230, 255, 255,
    40, 230, 255, 255, 255, 40, 220, 255, 40, 230, 255, 255, 255, 40, 220, 255,
    255, 40, 220, 255, 40, 230, 255, 255, 255, 40, 220, 255, 40, 230, 255, 255,
    40, 230, 255, 255, 255, 40, 220, 255, 40, 230, 255, 255, 255, 40, 220, 255,
  ]));
  return cubeGlb({
    parts: [emissivePng],
    extensionsUsed: ['KHR_materials_emissive_strength'],
    materials: [{
      name: 'EmissiveStrengthMat',
      pbrMetallicRoughness: { baseColorFactor: [0.1, 0.1, 0.12, 1], metallicFactor: 0.0, roughnessFactor: 0.8 },
      emissiveTexture: { index: 0 },
      emissiveFactor: [1.0, 0.75, 0.5],
      extensions: { KHR_materials_emissive_strength: { emissiveStrength: 3.5 } },
    }],
    textures: [{ source: 0 }],
    images: [{ bufferView: 4, mimeType: 'image/png' }],
    nodes: [{ name: 'EmissiveCube', mesh: 0 }],
  });
}

function unlitGlb() {
  return cubeGlb({
    extensionsUsed: ['KHR_materials_unlit'],
    materials: [{
      name: 'UnlitMat',
      pbrMetallicRoughness: { baseColorFactor: [0.2, 0.7, 0.9, 1.0], metallicFactor: 0.0, roughnessFactor: 1.0 },
      extensions: { KHR_materials_unlit: {} },
    }],
    nodes: [{ name: 'UnlitCube', mesh: 0 }],
  });
}

function punctualLightsGlb() {
  return cubeGlb({
    extensionsUsed: ['KHR_lights_punctual'],
    materials: [{
      name: 'LitReceiverMat',
      pbrMetallicRoughness: { baseColorFactor: [0.7, 0.7, 0.72, 1], metallicFactor: 0.1, roughnessFactor: 0.6 },
    }],
    nodes: [
      { name: 'LightRig', translation: [1.0, 2.0, -3.0], rotation: [0, 0.3826834, 0, 0.9238795], children: [1, 2, 3] },
      { name: 'PointNode', translation: [0, 1.5, 0], extensions: { KHR_lights_punctual: { light: 0 } } },
      { name: 'DirectionalNode', rotation: [0.2, 0, 0, 0.9797959], extensions: { KHR_lights_punctual: { light: 1 } } },
      { name: 'SpotNode', translation: [0, 3.0, 2.0], extensions: { KHR_lights_punctual: { light: 2 } } },
      { name: 'ReceiverMesh', mesh: 0, translation: [0, -1.0, 0] },
    ],
    rootJson: {
      scenes: [{ nodes: [0, 4] }],
      extensions: {
        KHR_lights_punctual: {
          lights: [
            { name: 'RigPoint', type: 'point', color: [1.0, 0.5, 0.25], intensity: 8.0, range: 20.0 },
            { name: 'RigDirectional', type: 'directional', color: [0.8, 0.9, 1.0], intensity: 2.0, range: 60.0 },
            {
              name: 'RigSpot',
              type: 'spot',
              color: [0.25, 1.0, 0.4],
              intensity: 15.0,
              range: 30.0,
              spot: { innerConeAngle: 0.25, outerConeAngle: 0.75 },
            },
          ],
        },
      },
    },
  });
}

function nodeVisibilityGlb() {
  return cubeGlb({
    extensionsUsed: ['KHR_node_visibility'],
    materials: [{
      name: 'VisibilityMat',
      pbrMetallicRoughness: { baseColorFactor: [0.5, 0.65, 0.85, 1], metallicFactor: 0.0, roughnessFactor: 0.7 },
    }],
    nodes: [
      { name: 'HiddenParent', children: [1], extensions: { KHR_node_visibility: { visible: false } } },
      { name: 'InheritedChildMesh', mesh: 0, translation: [1.0, 0, 0] },
      { name: 'VisibleSiblingMesh', mesh: 0, translation: [-1.0, 0, 0] },
    ],
    rootJson: { scenes: [{ nodes: [0, 2] }] },
  });
}

function textureTransformUv2Glb() {
  const u0 = cubeGeometry().uv;
  const uv1 = new Float32Array(24 * 2);
  for (let i = 0; i < 24; i++) {
    uv1[i * 2] = u0[i * 2 + 1];
    uv1[i * 2 + 1] = u0[i * 2];
  }
  const basePng = encodePngRgba(4, 4, new Uint8Array([
    240, 40, 30, 255, 40, 220, 30, 255, 240, 40, 30, 255, 40, 220, 30, 255,
    40, 220, 30, 255, 240, 40, 30, 255, 40, 220, 30, 255, 240, 40, 30, 255,
    240, 40, 30, 255, 40, 220, 30, 255, 240, 40, 30, 255, 40, 220, 30, 255,
    40, 220, 30, 255, 240, 40, 30, 255, 40, 220, 30, 255, 240, 40, 30, 255,
  ]));
  const occPng = encodePngRgba(2, 2, new Uint8Array([
    200, 20, 20, 255, 160, 20, 20, 255,
    120, 20, 20, 255, 80, 20, 20, 255,
  ]));
  return cubeGlb({
    parts: [Buffer.from(uv1.buffer), basePng, occPng],
    extensionsUsed: ['KHR_texture_transform'],
    materials: [{
      name: 'TextureTransformUv2Mat',
      pbrMetallicRoughness: {
        baseColorTexture: {
          index: 0,
          texCoord: 0,
          extensions: { KHR_texture_transform: { offset: [0.2, 0.1], scale: [1.5, 0.5], rotation: 0.3, texCoord: 1 } },
        },
        metallicFactor: 0.0,
        roughnessFactor: 0.8,
      },
      occlusionTexture: {
        index: 1,
        texCoord: 1,
        strength: 0.75,
        extensions: { KHR_texture_transform: { offset: [0.1, 0.3], scale: [0.75, 1.25], rotation: -0.25 } },
      },
    }],
    textures: [{ source: 0 }, { source: 1 }],
    images: [{ bufferView: 5, mimeType: 'image/png' }, { bufferView: 6, mimeType: 'image/png' }],
    meshAttrs: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2, TEXCOORD_1: 4 },
    extraAccessors: [accessor(4, 5126, 24, 'VEC2')],
    nodes: [{ name: 'Uv2TransformCube', mesh: 0 }],
  });
}


function normalScaleGlb() {
  const normPng = encodePngRgba(4, 4, Uint8Array.from(Array.from({ length: 16 }, () => [150, 130, 240, 255]).flat()));
  return cubeGlb({
    parts: [normPng],
    materials: [{
      name: 'NormalScaleOnlyMat',
      pbrMetallicRoughness: { baseColorFactor: [0.85, 0.3, 0.2, 1], metallicFactor: 0.0, roughnessFactor: 0.7 },
      normalTexture: { index: 0, scale: 0.35 },
    }],
    textures: [{ source: 0 }],
    images: [{ bufferView: 4, mimeType: 'image/png' }],
    nodes: [{ name: 'NormalScaleCube', mesh: 0 }],
  });
}

function fullInterleaveGlb() {
  const g = cubeGeometry();
  const stride = 72;
  const values = [];
  for (let i = 0; i < g.vertexCount; i++) {
    for (let c = 0; c < 3; c++) values.push(g.pos.readFloatLE(i * 12 + c * 4));
    for (let c = 0; c < 3; c++) values.push(g.norm.readFloatLE(i * 12 + c * 4));
    values.push(1, 0, 0, 1); // tangent vec4
    const u = g.uv.readFloatLE(i * 8);
    const v = g.uv.readFloatLE(i * 8 + 4);
    values.push(u, v, v, u); // UV0 then independent UV1
    values.push(0.85, 0.35 + (i % 4) * 0.05, 0.2 + (i % 3) * 0.1, 1.0);
  }
  if (values.length !== g.vertexCount * 18) throw new Error('fullInterleaveGlb: bad vertex scalar count');
  const vbo = f32Array(values);
  if (vbo.length !== g.vertexCount * stride) throw new Error('fullInterleaveGlb: bad stride');
  const basePng = encodePngRgba(2, 2, Uint8Array.from(Array.from({ length: 4 }, () => [230, 220, 210, 255]).flat()));
  const normalPng = encodePngRgba(2, 2, Uint8Array.from(Array.from({ length: 4 }, () => [128, 128, 255, 255]).flat()));
  const occPng = encodePngRgba(2, 2, Uint8Array.from(Array.from({ length: 4 }, () => [130, 130, 130, 255]).flat()));
  const parts = [vbo, g.idx, basePng, normalPng, occPng];
  const offsets = [];
  let len = 0;
  for (const part of parts) { offsets.push(len); len += align4(part.length); }
  const bin = Buffer.alloc(len);
  parts.forEach((part, i) => part.copy(bin, offsets[i]));
  const json = {
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0, 1] }],
    nodes: [{ name: 'InterleavedA', mesh: 0 }, { name: 'InterleavedB', mesh: 0 }],
    meshes: [{
      name: 'AllAttributeInterleavedMesh',
      primitives: [{
        attributes: { POSITION: 0, NORMAL: 1, TANGENT: 2, TEXCOORD_0: 3, TEXCOORD_1: 4, COLOR_0: 5 },
        indices: 6,
        material: 0,
      }],
    }],
    materials: [{
      name: 'AllAttributeInterleavedMat',
      pbrMetallicRoughness: {
        baseColorTexture: { index: 0 },
        metallicFactor: 0.1,
        roughnessFactor: 0.5,
      },
      normalTexture: { index: 1, scale: 0.8 },
      occlusionTexture: { index: 2, texCoord: 1, strength: 0.6 },
    }],
    textures: [{ source: 0 }, { source: 1 }, { source: 2 }],
    images: [
      { bufferView: 2, mimeType: 'image/png' },
      { bufferView: 3, mimeType: 'image/png' },
      { bufferView: 4, mimeType: 'image/png' },
    ],
    accessors: [
      accessor(0, 5126, g.vertexCount, 'VEC3', { byteOffset: 0 }),
      accessor(0, 5126, g.vertexCount, 'VEC3', { byteOffset: 12 }),
      accessor(0, 5126, g.vertexCount, 'VEC4', { byteOffset: 24 }),
      accessor(0, 5126, g.vertexCount, 'VEC2', { byteOffset: 40 }),
      accessor(0, 5126, g.vertexCount, 'VEC2', { byteOffset: 48 }),
      accessor(0, 5126, g.vertexCount, 'VEC4', { byteOffset: 56 }),
      accessor(1, 5123, g.indexCount, 'SCALAR'),
    ],
    bufferViews: [
      { buffer: 0, byteOffset: offsets[0], byteLength: vbo.length, byteStride: stride },
      { buffer: 0, byteOffset: offsets[1], byteLength: g.idx.length },
      { buffer: 0, byteOffset: offsets[2], byteLength: basePng.length },
      { buffer: 0, byteOffset: offsets[3], byteLength: normalPng.length },
      { buffer: 0, byteOffset: offsets[4], byteLength: occPng.length },
    ],
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}

function badLightGlb() {
  const basePng = encodePngRgba(2, 2, new Uint8Array([
    190, 80, 40, 255, 190, 80, 40, 255,
    190, 80, 40, 255, 190, 80, 40, 255,
  ]));
  return cubeGlb({
    parts: [basePng],
    extensionsUsed: ['KHR_lights_punctual'],
    materials: [{
      name: 'RollbackMat',
      pbrMetallicRoughness: {
        baseColorTexture: { index: 0 },
        baseColorFactor: [0.6, 0.3, 0.2, 1.0],
        metallicFactor: 0.1,
        roughnessFactor: 0.5,
      },
    }],
    textures: [{ source: 0 }],
    images: [{ bufferView: 4, mimeType: 'image/png' }],
    nodes: [
      { name: 'ValidMeshBeforeBadLight', mesh: 0, translation: [0, 0, 0] },
      { name: 'InvalidLightNode', translation: [0, 2, 0], extensions: { KHR_lights_punctual: { light: 0 } } },
    ],
    rootJson: {
      extensions: { KHR_lights_punctual: { lights: [{ name: 'BrokenLight', type: 'area', intensity: 1.0 }] } },
    },
  });
}


function animationRigGlb() {
  const g = cubeGeometry();
  const parts = [];
  const views = [];
  const accessors = [];
  let total = 0;
  function addAccessor(buf, componentType, count, type, extra = {}, viewExtra = {}) {
    const offset = total;
    total += align4(buf.length);
    parts.push({ buf, offset });
    views.push({ buffer: 0, byteOffset: offset, byteLength: buf.length, ...viewExtra });
    accessors.push({ bufferView: views.length - 1, componentType, count, type, ...extra });
    return accessors.length - 1;
  }
  const posAcc = addAccessor(g.pos, 5126, 24, 'VEC3');
  const normAcc = addAccessor(g.norm, 5126, 24, 'VEC3');
  const uvAcc = addAccessor(g.uv, 5126, 24, 'VEC2');
  const idxAcc = addAccessor(g.idx, 5123, 36, 'SCALAR');
  const joints0 = [];
  const joints1 = [];
  const weights0 = [];
  const weights1 = [];
  for (let v = 0; v < 24; v++) {
    joints0.push(v % 2, 1 - (v % 2), 0, 0);
    joints1.push(1, 1, 0, 0);
    weights0.push(0.25, 0.25, 0, 0);
    weights1.push(0.25, 0.25, 0, 0);
  }
  const joints0Acc = addAccessor(u8Array(joints0), 5121, 24, 'VEC4');
  const weights0Acc = addAccessor(f32Array(weights0), 5126, 24, 'VEC4');
  const joints1Acc = addAccessor(u8Array(joints1), 5121, 24, 'VEC4');
  const weights1Acc = addAccessor(f32Array(weights1), 5126, 24, 'VEC4');
  const ibm = f32Array([
    1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1,
    1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1,
  ]);
  const ibmAcc = addAccessor(ibm, 5126, 2, 'MAT4');
  const morphTargets = [];
  for (let t = 0; t < 6; t++) {
    const deltas = [];
    for (let v = 0; v < 24; v++) {
      deltas.push((t + 1) * 0.02, 0, 0);
    }
    const p = addAccessor(f32Array(deltas), 5126, 24, 'VEC3');
    const target = { POSITION: p };
    if (t === 0) {
      const normals = [];
      for (let v = 0; v < 24; v++) normals.push(0, 0, 0.1);
      target.NORMAL = addAccessor(f32Array(normals), 5126, 24, 'VEC3');
    }
    morphTargets.push(target);
  }
  const inputAcc = addAccessor(f32Array([0, 1]), 5126, 2, 'SCALAR');
  const translationAcc = addAccessor(f32Array([0, 0, 0, 2, 0, 0]), 5126, 2, 'VEC3');
  const rotationAcc = addAccessor(f32Array([0, 0, 0, 1, 0, 0, 0.70710678, 0.70710678]), 5126, 2, 'VEC4');
  const weightsAcc = addAccessor(f32Array([
    0, 0, 0, 0, 0, 0,
    0.2, 0.4, 0.1, 0.05, 0.15, 0.1,
  ]), 5126, 12, 'SCALAR');
  const bin = Buffer.alloc(total);
  for (const p of parts) p.buf.copy(bin, p.offset);
  const json = {
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [
      { name: 'RigRoot', children: [1, 2, 4, 5] },
      { name: 'SkinnedNode', mesh: 0, skin: 0 },
      { name: 'Bone0', children: [3] },
      { name: 'Bone1' },
      { name: 'MorphNode', mesh: 1, translation: [0, 2, 0] },
      { name: 'MoveNode', mesh: 2, translation: [0, 0, 0] },
    ],
    meshes: [
      { name: 'SkinnedCube', primitives: [{
        attributes: {
          POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc,
          JOINTS_0: joints0Acc, WEIGHTS_0: weights0Acc,
          JOINTS_1: joints1Acc, WEIGHTS_1: weights1Acc,
        },
        indices: idxAcc, material: 0,
      }] },
      { name: 'MorphCube', primitives: [{
        attributes: { POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc },
        indices: idxAcc, material: 0, targets: morphTargets,
      }], weights: [0, 0, 0, 0, 0, 0], extras: { targetNames: ['smile', 'frown', 'wide', 'tall', 'puff', 'twist'] } },
      { name: 'MoveCube', primitives: [{
        attributes: { POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc },
        indices: idxAcc, material: 0,
      }] },
    ],
    materials: [{ name: 'RigMat', pbrMetallicRoughness: { baseColorFactor: [0.55, 0.65, 0.9, 1], metallicFactor: 0.1, roughnessFactor: 0.55 } }],
    skins: [{ joints: [2, 3], inverseBindMatrices: ibmAcc }],
    animations: [
      { name: 'MoveRight', samplers: [{ input: inputAcc, output: translationAcc, interpolation: 'LINEAR' }], channels: [{ sampler: 0, target: { node: 5, path: 'translation' } }] },
      { name: 'BoneMove', samplers: [{ input: inputAcc, output: rotationAcc, interpolation: 'LINEAR' }], channels: [{ sampler: 0, target: { node: 3, path: 'rotation' } }] },
      { name: 'MorphPulse', samplers: [{ input: inputAcc, output: weightsAcc, interpolation: 'LINEAR' }], channels: [{ sampler: 0, target: { node: 4, path: 'weights' } }] },
    ],
    accessors,
    bufferViews: views,
    buffers: [{ byteLength: bin.length }],
  };
  return makeGlb(json, bin);
}


function quatAxisZ(angle) {
  return [0, 0, Math.sin(angle * 0.5), Math.cos(angle * 0.5)];
}

function quatMul(a, b) {
  return [
    a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
    a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
    a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
    a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
  ];
}

function makeRigBinaryBuilder() {
  const parts = [];
  const views = [];
  const accessors = [];
  let total = 0;
  function addAccessor(buf, componentType, count, type, extra = {}, viewExtra = {}) {
    const offset = total;
    total += align4(buf.length);
    parts.push({ buf, offset });
    views.push({ buffer: 0, byteOffset: offset, byteLength: buf.length, ...viewExtra });
    accessors.push({ bufferView: views.length - 1, componentType, count, type, ...extra });
    return accessors.length - 1;
  }
  function addInterleavedView(interleavedBuf, stride, viewOffsetInBuf = 0) {
    const offset = total;
    total += align4(interleavedBuf.length);
    parts.push({ buf: interleavedBuf, offset });
    // view starts after prefix bytes inside interleavedBuf so both view.byteOffset
    // and accessor.byteOffset are non-zero and independently exercised.
    views.push({
      buffer: 0,
      byteOffset: offset + viewOffsetInBuf,
      byteLength: interleavedBuf.length - viewOffsetInBuf,
      byteStride: stride,
    });
    return { viewIndex: views.length - 1, viewOffsetInBin: offset };
  }
  function addViewAccessor(viewIndex, byteOffset, componentType, count, type, extra = {}) {
    accessors.push({ bufferView: viewIndex, byteOffset, componentType, count, type, ...extra });
    return accessors.length - 1;
  }
  function finish(jsonExtra) {
    const bin = Buffer.alloc(total);
    for (const part of parts) part.buf.copy(bin, part.offset);
    return makeGlb({ accessors, bufferViews: views, buffers: [{ byteLength: bin.length }], ...jsonExtra }, bin);
  }
  return { addAccessor, addInterleavedView, addViewAccessor, finish };
}

function skin4NormalizedGlb() {
  const g = cubeGeometry();
  const b = makeRigBinaryBuilder();
  const posAcc = b.addAccessor(g.pos, 5126, 24, 'VEC3');
  const normAcc = b.addAccessor(g.norm, 5126, 24, 'VEC3');
  const uvAcc = b.addAccessor(g.uv, 5126, 24, 'VEC2');
  const idxAcc = b.addAccessor(g.idx, 5123, 36, 'SCALAR');
  const joints0 = [];
  const weights0 = [];
  const wRows = [[128, 64, 32, 31], [112, 72, 32, 39], [96, 80, 32, 47], [80, 88, 32, 55]];
  wRows[0] = [255, 0, 0, 0];
  for (let v = 0; v < 24; v++) {
    const baseJ = v % 4;
    joints0.push(baseJ, (baseJ + 1) % 4, (baseJ + 2) % 4, (baseJ + 3) % 4);
    const row = wRows[v % 4];
    weights0.push(row[0], row[1], row[2], row[3]);
  }
  const joints0Acc = b.addAccessor(u16Array(joints0), 5123, 24, 'VEC4');
  const weights0Acc = b.addAccessor(u8Array(weights0), 5121, 24, 'VEC4', { normalized: true });
  const morphTargets = [];
  for (let t = 0; t < 3; t++) {
    const dp = [];
    const dn = [];
    for (let v = 0; v < 24; v++) {
      dp.push((t + 1) * 0.03 * (1 + (v % 3) * 0.25), t * 0.02, -0.01 * t);
      dn.push(0, 0.05 * (t + 1), 0.1);
    }
    const target = { POSITION: b.addAccessor(f32Array(dp), 5126, 24, 'VEC3') };
    if (t !== 1) target.NORMAL = b.addAccessor(f32Array(dn), 5126, 24, 'VEC3');
    morphTargets.push(target);
  }
  const in3 = b.addAccessor(f32Array([0, 0.5, 1]), 5126, 3, 'SCALAR');
  const tLin = b.addAccessor(f32Array([0, 0, 0, 0.25, 0.1, 0, -0.1, 0.2, 0]), 5126, 3, 'VEC3');
  const rotKeys = [0, 0.45, -0.35];
  const cubicOut = [];
  for (let k = 0; k < 3; k++) {
    const q = quatAxisZ(rotKeys[k]);
    const qNext = quatAxisZ(rotKeys[Math.min(2, k + 1)]);
    const qPrev = quatAxisZ(rotKeys[Math.max(0, k - 1)]);
    // Finite-difference style cubic tangents scaled by dt/3.
    const m = [0, 0, 0, 0];
    for (let c = 0; c < 4; c++) m[c] = ((qNext[c] - qPrev[c]) * 0.25) / 3;
    cubicOut.push(...m, ...q, ...m);
  }
  const rCubic = b.addAccessor(f32Array(cubicOut), 5126, 3 * 3, 'VEC4');
  const wLin = b.addAccessor(f32Array([
    0.1, 0.2, 0.3,
    0.5, -0.25, 0.1,
    0.0, 0.75, 0.4,
  ]), 5126, 9, 'SCALAR');
  const inStep = b.addAccessor(f32Array([0.25, 1.25]), 5126, 2, 'SCALAR');
  const rStep = b.addAccessor(f32Array([
    ...quatAxisZ(0), ...quatAxisZ(1.2),
  ]), 5126, 2, 'VEC4');
  return b.finish({
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [
      { name: 'Root4', children: [1, 2, 6] },
      { name: 'Skin4Mesh', mesh: 0, skin: 0 },
      { name: 'J0', translation: [0, 0.4, 0], children: [3] },
      { name: 'J1', translation: [0, 0.3, 0], rotation: quatAxisZ(0.26), children: [4] },
      { name: 'J2', translation: [0, 0.3, 0], children: [5] },
      { name: 'J3', translation: [0, 0.3, 0] },
      { name: 'Spin4Node', mesh: 1, translation: [1.5, 0, 0] },
    ],
    meshes: [
      {
        name: 'Skin4MorphCube',
        weights: [0.25, -0.5, 0.75],
        extras: { targetNames: ['squash4', 'twist4', 'lift4'] },
        primitives: [{
          attributes: {
            POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc,
            JOINTS_0: joints0Acc, WEIGHTS_0: weights0Acc,
          },
          indices: idxAcc, material: 0, targets: morphTargets,
        }],
      },
      {
        name: 'Spin4Cube',
        primitives: [{ attributes: { POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc }, indices: idxAcc, material: 0 }],
      },
    ],
    materials: [{ name: 'Skin4Mat', pbrMetallicRoughness: { baseColorFactor: [0.8, 0.5, 0.3, 1], metallicFactor: 0.2, roughnessFactor: 0.4 } }],
    skins: [{ joints: [2, 3, 4, 5] }], // no inverseBindMatrices: identity IBM default path
    animations: [
      {
        name: 'Skin4Wave',
        samplers: [
          { input: in3, output: tLin, interpolation: 'LINEAR' },
          { input: in3, output: rCubic, interpolation: 'CUBICSPLINE' },
          { input: in3, output: wLin, interpolation: 'LINEAR' },
        ],
        channels: [
          { sampler: 0, target: { node: 2, path: 'translation' } },
          { sampler: 1, target: { node: 3, path: 'rotation' } },
          { sampler: 2, target: { node: 1, path: 'weights' } },
        ],
      },
      {
        name: 'Spin4Step',
        samplers: [{ input: inStep, output: rStep, interpolation: 'STEP' }],
        channels: [{ sampler: 0, target: { node: 6, path: 'rotation' } }],
      },
    ],
  });
}

function skin8InterleavedGlb() {
  const g = cubeGeometry();
  const b = makeRigBinaryBuilder();
  const inter = Buffer.alloc(64 + 24 * 48, 0);
  for (let v = 0; v < 24; v++) {
    const row = 64 + v * 48;
    for (let c = 0; c < 3; c++) {
      inter.writeFloatLE(g.pos.readFloatLE((v * 3 + c) * 4), row + c * 4);
      inter.writeFloatLE(g.norm.readFloatLE((v * 3 + c) * 4), row + 12 + c * 4);
    }
    const j0 = [v % 8, (v + 1) % 8, (v + 2) % 8, (v + 3) % 8];
    const j1 = [(v + 4) % 8, (v + 5) % 8, (v + 6) % 8, (v + 7) % 8];
    for (let c = 0; c < 4; c++) {
      inter.writeUInt8(j0[c], row + 24 + c);
      inter.writeUInt8(j1[c], row + 28 + c);
    }
    const w0 = v % 2 === 0
      ? [30000 - (v % 4) * 1000, 20000, 10000, 5535 + (v % 4) * 1000]
      : [20000, 10000, 5000, 535];
    const w1 = v % 2 === 0
      ? [0, 0, 0, 0]
      : [5000, 10000, 15000, 20000];
    for (let c = 0; c < 4; c++) {
      inter.writeUInt16LE(w0[c], row + 32 + c * 2);
      inter.writeUInt16LE(w1[c], row + 40 + c * 2);
    }
  }
  const iv = b.addInterleavedView(inter, 48, 64);
  const vi = iv.viewIndex;
  const posAcc = b.addViewAccessor(vi, 0, 5126, 24, 'VEC3');
  const normAcc = b.addViewAccessor(vi, 12, 5126, 24, 'VEC3');
  const joints0Acc = b.addViewAccessor(vi, 24, 5121, 24, 'VEC4');
  const joints1Acc = b.addViewAccessor(vi, 28, 5121, 24, 'VEC4');
  const weights0Acc = b.addViewAccessor(vi, 32, 5123, 24, 'VEC4', { normalized: true });
  const weights1Acc = b.addViewAccessor(vi, 40, 5123, 24, 'VEC4', { normalized: true });
  const uvAcc = b.addAccessor(g.uv, 5126, 24, 'VEC2');
  const idxAcc = b.addAccessor(g.idx, 5123, 36, 'SCALAR');
  const ibmBuf = [];
  // Rest joint positions (pure translations along two chains) -> IBM = inverse translation.
  const restJ = [
    [0, 0.3, 0], [0, 0.5, 0], [0, 0.7, 0], [0, 0.9, 0],
    [0.4, 0, 0], [0.6, 0, 0], [0.8, 0, 0], [1.0, 0, 0],
  ];
  for (const [x, y, z] of restJ) ibmBuf.push(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -x, -y, -z, 1);
  const ibmAcc = b.addAccessor(f32Array(ibmBuf), 5126, 8, 'MAT4');
  const morphTargets = [];
  for (let t = 0; t < 2; t++) {
    const dp = [];
    const dn = [];
    for (let v = 0; v < 24; v++) {
      dp.push(0, (t + 1) * 0.06, 0.03 * t);
      dn.push(0.05, 0, 0.02);
    }
    morphTargets.push({
      POSITION: b.addAccessor(f32Array(dp), 5126, 24, 'VEC3'),
      NORMAL: b.addAccessor(f32Array(dn), 5126, 24, 'VEC3'),
    });
  }
  const in2 = b.addAccessor(f32Array([0, 1]), 5126, 2, 'SCALAR');
  const in3 = b.addAccessor(f32Array([0, 0.5, 1]), 5126, 3, 'SCALAR');
  const rotA = b.addAccessor(f32Array([...quatAxisZ(0.2), ...quatAxisZ(1.1)]), 5126, 2, 'VEC4');
  const rotB = b.addAccessor(f32Array([...quatMul(quatAxisZ(0.1), [0.70710678, 0, 0, 0.70710678]), ...quatMul(quatAxisZ(0.9), [0.70710678, 0, 0, 0.70710678])]), 5126, 2, 'VEC4');
  const scaleCubic = [];
  for (let k = 0; k < 3; k++) scaleCubic.push(0.1, 0, 0, 1 + k * 0.25, 1 + k * 0.1, 1, 0.1, 0, 0);
  const scaleOut = b.addAccessor(f32Array(scaleCubic), 5126, 9, 'VEC3');
  const trOut = b.addAccessor(f32Array([0, 0, 0, -1.25, 0.5, 0]), 5126, 2, 'VEC3');
  return b.finish({
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [
      { name: 'Root8', children: [1, 2, 6, 10] },
      { name: 'Skin8Mesh', mesh: 0, skin: 0 },
      { name: 'A0', translation: [0, 0.3, 0], children: [3] },
      { name: 'A1', translation: [0, 0.2, 0], children: [4] },
      { name: 'A2', translation: [0, 0.2, 0], children: [5] },
      { name: 'A3', translation: [0, 0.2, 0] },
      { name: 'B0', translation: [0.4, 0, 0], children: [7] },
      { name: 'B1', translation: [0.2, 0, 0], children: [8] },
      { name: 'B2', translation: [0.2, 0, 0], children: [9] },
      { name: 'B3', translation: [0.2, 0, 0] },
      { name: 'Prop8Node', mesh: 1, translation: [0, -1, 0] },
    ],
    meshes: [
      {
        name: 'Skin8InterleaveCube',
        weights: [0, 0.5],
        extras: { targetNames: ['inflate8', 'rise8'] },
        primitives: [{
          attributes: {
            POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc,
            JOINTS_0: joints0Acc, WEIGHTS_0: weights0Acc,
            JOINTS_1: joints1Acc, WEIGHTS_1: weights1Acc,
          },
          indices: idxAcc, material: 0, targets: morphTargets,
        }],
      },
      {
        name: 'Prop8Cube',
        primitives: [{ attributes: { POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc }, indices: idxAcc, material: 0 }],
      },
    ],
    materials: [{ name: 'Skin8Mat', pbrMetallicRoughness: { baseColorFactor: [0.3, 0.75, 0.55, 1], metallicFactor: 0.15, roughnessFactor: 0.5 } }],
    skins: [{ joints: [2, 3, 4, 5, 6, 7, 8, 9], inverseBindMatrices: ibmAcc }],
    animations: [
      {
        name: 'EightBlend',
        samplers: [
          { input: in2, output: rotA, interpolation: 'LINEAR' },
          { input: in2, output: rotB, interpolation: 'STEP' },
          { input: in3, output: scaleOut, interpolation: 'CUBICSPLINE' },
          { input: in2, output: trOut, interpolation: 'LINEAR' },
        ],
        channels: [
          { sampler: 0, target: { node: 2, path: 'rotation' } },
          { sampler: 1, target: { node: 6, path: 'rotation' } },
          { sampler: 2, target: { node: 3, path: 'scale' } },
          { sampler: 3, target: { node: 10, path: 'translation' } },
        ],
      },
    ],
  });
}

function animErrorGlb(kind) {
  const g = cubeGeometry();
  const b = makeRigBinaryBuilder();
  const posAcc = b.addAccessor(g.pos, 5126, 24, 'VEC3');
  const normAcc = b.addAccessor(g.norm, 5126, 24, 'VEC3');
  const jointsAcc = b.addAccessor(u8Array(Array.from({ length: 96 }, (_, i) => i % 4)), 5121, 24, 'VEC4');
  const weightsAcc = b.addAccessor(f32Array(Array.from({ length: 96 }, (_, i) => (i % 4 === 0 ? 1 : 0))), 5126, 24, 'VEC4');
  const ibmAcc = b.addAccessor(f32Array([
    1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1,
  ]), 5126, 1, 'MAT4');
  const idxAcc = b.addAccessor(g.idx, 5123, 36, 'SCALAR');
  const t0 = b.addAccessor(f32Array(Array.from({ length: 72 }, (_, i) => (i % 3 === 0 ? 0.1 : 0))), 5126, 24, 'VEC3');
  const t1 = b.addAccessor(f32Array(Array.from({ length: 72 }, (_, i) => (i % 3 === 1 ? 0.1 : 0))), 5126, 24, 'VEC3');
  const inputTimes = kind === 'nonmonotonic_input' ? [0, 1, 0.5] : [0, 1];
  const inAcc = b.addAccessor(f32Array(inputTimes), 5126, inputTimes.length, 'SCALAR');
  let outAcc;
  let target;
  let interpolation = 'LINEAR';
  if (kind === 'rotation_arity') {
    outAcc = b.addAccessor(f32Array([0, 0, 0, 0, 0, 1]), 5126, 2, 'VEC3');
    target = { node: 2, path: 'rotation' };
  } else if (kind === 'cubic_layout') {
    outAcc = b.addAccessor(f32Array([0, 0, 0, 1, 0, 0, 0.70710678, 0.70710678]), 5126, 2, 'VEC4');
    target = { node: 2, path: 'rotation' };
    interpolation = 'CUBICSPLINE';
  } else if (kind === 'nonmonotonic_input') {
    outAcc = b.addAccessor(f32Array([0, 0, 0, 1, 0, 0, 2, 0, 0]), 5126, 3, 'VEC3');
    target = { node: 2, path: 'translation' };
  } else if (kind === 'weights_arity') {
    outAcc = b.addAccessor(f32Array([0, 0, 0, 1, 0, 0]), 5126, 2, 'VEC3');
    target = { node: 1, path: 'weights' };
  } else {
    throw new Error('unknown anim error kind ' + kind);
  }
  return b.finish({
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [
      { name: 'ErrRoot', children: [1, 2] },
      { name: 'ErrMeshNode', mesh: 0, skin: 0 },
      { name: 'ErrBone' },
    ],
    meshes: [{
      name: 'ErrMesh',
      primitives: [{
        attributes: { POSITION: posAcc, NORMAL: normAcc, JOINTS_0: jointsAcc, WEIGHTS_0: weightsAcc },
        indices: idxAcc, material: 0, targets: [{ POSITION: t0 }, { POSITION: t1 }],
      }],
    }],
    materials: [{ name: 'ErrMat', pbrMetallicRoughness: { baseColorFactor: [0.6, 0.6, 0.6, 1] } }],
    skins: [{ joints: [2], inverseBindMatrices: ibmAcc }],
    animations: [{
      name: 'BrokenClip',
      samplers: [{ input: inAcc, output: outAcc, interpolation }],
      channels: [{ sampler: 0, target }],
    }],
  });
}

export const FIXTURE_SPECS = [
  { key: 'core_triangle', file: 'core-triangle.glb', constName: 'fixture_core_triangle', kind: 'glb', note: 'minimal indexed triangle with PBR factors' },
  { key: 'interleaved_quad', file: 'interleaved-quad.glb', constName: 'fixture_interleaved_quad', kind: 'glb', note: 'interleaved vertex buffer quad' },
  { key: 'sparse_triangle', file: 'sparse-triangle.glb', constName: 'fixture_sparse_triangle', kind: 'glb', note: 'sparse accessor position overrides' },
  { key: 'instancing', file: 'instancing.glb', constName: 'fixture_instancing', kind: 'glb', note: '`EXT_mesh_gpu_instancing` 3x3 cube translations' },
  { key: 'texture_transform', file: 'texture-transform.glb', constName: 'fixture_texture_transform', kind: 'glb', note: '`KHR_texture_transform` on baseColor + UV2 occlusion' },
  { key: 'basisu', file: 'basisu.glb', constName: 'fixture_basisu', kind: 'glb', note: 'embeds S5 UASTC KTX2 bytes (`demo/assets/environment/ktx2/color-uastc.ktx2`)' },
  { key: 'orm_composite', file: 'orm-composite.glb', constName: 'fixture_orm_composite', kind: 'glb', note: 'PNG metallic-roughness + occlusion ORM composite pair' },
  { key: 'orm_composite_ktx2', file: 'orm-composite-ktx2.glb', constName: 'fixture_orm_composite_ktx2', kind: 'glb', note: 'KTX2 (`KHR_texture_basisu`) ORM composite pair; two distinct uncompressed RGBA8 KTX2 containers verified against pinned `babylon.ktx2Decoder.js`' },
  { key: 'external_gltf', file: 'external.gltf', constName: 'fixture_external_gltf', kind: 'json', note: 'external `.gltf` JSON referencing `external0.bin`, `external1.bin` and `external.png`' },
  { key: 'external0_bin', file: 'external0.bin', constName: 'fixture_external0_bin', kind: 'bin', note: 'first external vertex buffer' },
  { key: 'external1_bin', file: 'external1.bin', constName: 'fixture_external1_bin', kind: 'bin', note: 'second external index buffer' },
  { key: 'external_png', file: 'external.png', constName: 'fixture_external_png', kind: 'png', note: 'external baseColor PNG texture' },
  { key: 'texture_webp', file: 'texture.webp', constName: 'fixture_texture_webp', kind: 'webp', note: '4x4 lossless WebP (VP8L) quadrant pattern' },
  { key: 'webp', file: 'webp.glb', constName: 'fixture_webp', kind: 'glb', note: '`EXT_texture_webp` baseColor texture (WebP image 0 + PNG fallback image 1)' },
  { key: 'emissive_strength', file: 'emissive-strength.glb', constName: 'fixture_emissive_strength', kind: 'glb', note: '`emissiveTexture` + `emissiveFactor` + `KHR_materials_emissive_strength` (strength 3.5)' },
  { key: 'unlit', file: 'unlit.glb', constName: 'fixture_unlit', kind: 'glb', note: '`KHR_materials_unlit` with `baseColorFactor`' },
  { key: 'punctual_lights', file: 'punctual-lights.glb', constName: 'fixture_punctual_lights', kind: 'glb', note: '`KHR_lights_punctual` point/directional/spot lights under a parent node with `KHR_lights_punctual` light references' },
  { key: 'node_visibility', file: 'node-visibility.glb', constName: 'fixture_node_visibility', kind: 'glb', note: 'parent `KHR_node_visibility` `visible:false` with inheriting child mesh plus visible sibling mesh' },
  { key: 'texture_transform_uv2', file: 'texture-transform-uv2.glb', constName: 'fixture_texture_transform_uv2', kind: 'glb', note: '`KHR_texture_transform` `texCoord` override to UV1 on baseColor plus UV1 occlusion transform' },
  { key: 'normal_scale', file: 'normal-scale.glb', constName: 'fixture_normal_scale', kind: 'glb', note: '`normalTexture.scale` 0.35 without UV transform/UV2/vertex color (S6 spec normal scale path)' },
  { key: 'interleaved_attributes', file: 'interleaved-attributes.glb', constName: 'fixture_interleaved_attributes', kind: 'glb', note: 'all six float32 vertex attributes (position/normal/tangent/UV0/UV1/VEC4 color) in one 72-byte-stride bufferView shared by two glTF nodes' },
  { key: 'bad_light', file: 'bad-light.glb', constName: 'fixture_bad_light', kind: 'glb', note: 'intentional error fixture: valid mesh/material before an invalid punctual light `type:"area"` (rollback test)' },
  { key: 'animation_rig', file: 'animation/animation-rig.glb', constName: 'fixture_animation_rig', kind: 'glb', note: 'S8 synthetic rig: 2-joint 8-influence skinned cube, 6-target morph cube and TRS-animated node with three clips' },
  { key: 'skin4_normalized', file: 'animation/skin4-normalized.glb', constName: 'fixture_skin4_normalized', kind: 'glb', note: 'S8 independent 4-joint skin (u16 JOINTS_0, normalized u8 WEIGHTS_0, no JOINTS_1, default identity IBM) + 3 morph targets + CUBICSPLINE/non-zero-time-domain clips' },
  { key: 'skin8_interleaved', file: 'animation/skin8-interleaved.glb', constName: 'fixture_skin8_interleaved', kind: 'glb', note: 'S8 independent 8-joint skin with POSITION/NORMAL/JOINTS_0/JOINTS_1 and normalized u16 WEIGHTS_0/1 interleaved in one 48-byte-stride bufferView + non-identity IBM' },
  { key: 'anim_error_rotation_arity', file: 'animation/anim-error-rotation-arity.glb', constName: 'fixture_anim_error_rotation_arity', kind: 'glb', note: 'S8 intentional animation error fixture: rotation channel output is VEC3 instead of VEC4 (loader rollback)' },
  { key: 'anim_error_cubic_layout', file: 'animation/anim-error-cubic-layout.glb', constName: 'fixture_anim_error_cubic_layout', kind: 'glb', note: 'S8 intentional animation error fixture: CUBICSPLINE output length misses tangent triplets (loader rollback)' },
  { key: 'anim_error_nonmonotonic_input', file: 'animation/anim-error-nonmonotonic-input.glb', constName: 'fixture_anim_error_nonmonotonic_input', kind: 'glb', note: 'S8 intentional animation error fixture: sampler input times [0, 1, 0.5] not monotonic (loader rollback)' },
  { key: 'anim_error_weights_arity', file: 'animation/anim-error-weights-arity.glb', constName: 'fixture_anim_error_weights_arity', kind: 'glb', note: 'S8 intentional animation error fixture: morph weights channel output is VEC3 instead of SCALAR (loader rollback)' },
];

export function buildGltfFixtures() {
  const ext = externalPair(encodePngRgba(2, 2, new Uint8Array([
    255, 40, 40, 255, 40, 255, 40, 255,
    40, 40, 255, 255, 255, 255, 255, 255,
  ])));
  return {
    core_triangle: coreTriangle(),
    interleaved_quad: interleavedQuad(),
    sparse_triangle: sparseTriangle(),
    instancing: instancingGlb(),
    texture_transform: textureTransformGlb(),
    basisu: basisuGlb(),
    orm_composite: ormCompositeGlb(false),
    orm_composite_ktx2: ormCompositeGlb(true),
    external_gltf: ext.json,
    external0_bin: ext.b0,
    external1_bin: ext.b1,
    external_png: ext.png,
    texture_webp: webpTextureBytes(),
    webp: webpGlb(),
    emissive_strength: emissiveStrengthGlb(),
    unlit: unlitGlb(),
    punctual_lights: punctualLightsGlb(),
    node_visibility: nodeVisibilityGlb(),
    texture_transform_uv2: textureTransformUv2Glb(),
    normal_scale: normalScaleGlb(),
    interleaved_attributes: fullInterleaveGlb(),
    bad_light: badLightGlb(),
    animation_rig: animationRigGlb(),
    skin4_normalized: skin4NormalizedGlb(),
    skin8_interleaved: skin8InterleavedGlb(),
    anim_error_rotation_arity: animErrorGlb('rotation_arity'),
    anim_error_cubic_layout: animErrorGlb('cubic_layout'),
    anim_error_nonmonotonic_input: animErrorGlb('nonmonotonic_input'),
    anim_error_weights_arity: animErrorGlb('weights_arity'),
  };
}

export function readGlbChunks(glb) {
  const b = Buffer.from(glb);
  if (b.length < 20 || b.readUInt32LE(0) !== 0x46546c67 || b.readUInt32LE(4) !== 2 || b.readUInt32LE(8) !== b.length) {
    throw new Error('readGlbChunks: invalid GLB header or length');
  }
  const jsonLen = b.readUInt32LE(12);
  if (b.readUInt32LE(16) !== 0x4e4f534a) throw new Error('readGlbChunks: missing JSON chunk');
  const json = JSON.parse(b.subarray(20, 20 + jsonLen).toString('utf8'));
  const binOff = 20 + jsonLen;
  const binLen = b.readUInt32LE(binOff);
  if (b.readUInt32LE(binOff + 4) !== 0x004e4942 || binOff + 8 + binLen > b.length) {
    throw new Error('readGlbChunks: invalid BIN chunk');
  }
  return { json, bin: b.subarray(binOff + 8, binOff + 8 + binLen) };
}

export function glbImageBytes(glb, imageIndex) {
  const { json, bin } = readGlbChunks(glb);
  const view = json.bufferViews[json.images[imageIndex].bufferView];
  const start = view.byteOffset || 0;
  return Buffer.from(bin.subarray(start, start + view.byteLength));
}

function assertKtx2DecodedExact(label, dec, expected) {
  const okMeta = !dec.errors && dec.width === 2 && dec.height === 2 && dec.transcodedFormat === 32856;
  const pixels = dec.mipmaps.length === 1 ? Buffer.from(dec.mipmaps[0].data) : null;
  if (!okMeta || !pixels || !pixels.equals(Buffer.from(expected))) {
    throw new Error(`real KTX2 decoder ${label} mismatch: ${JSON.stringify({ w: dec.width, h: dec.height, fmt: dec.transcodedFormat, errors: dec.errors })}`);
  }
}

// Verifies both KTX2 images embedded in orm-composite-ktx2.glb with the real,
// pinned Babylon KTX2 decoder (pure-JS UncompressedRGBA32Transcoder path, no WASM
// or network required). Throws on any mismatch.
export async function verifyOrmKtx2Fixture(glbBytes) {
  const require = createRequire(import.meta.url);
  const K = require(path.join(root, 'demo/assets/ktx2-decoder/babylon.ktx2Decoder.js'));
  const { json } = readGlbChunks(glbBytes);
  if (json.images.length !== 2 || json.images.some((img) => img.mimeType !== 'image/ktx2')) {
    throw new Error('orm_composite_ktx2 must contain exactly two image/ktx2 images');
  }
  const ktxA = glbImageBytes(glbBytes, 0);
  const ktxB = glbImageBytes(glbBytes, 1);
  if (Buffer.compare(ktxA, ktxB) === 0) throw new Error('KTX2 MR and occlusion containers must be distinct');
  const decoder = new K.KTX2Decoder();
  const caps = { astc: false, bptc: false, s3tc: false, pvrtc: false, etc2: false, etc1: false };
  const decA = await decoder.decode(new Uint8Array(ktxA), caps, { forceRGBA: true });
  const decB = await decoder.decode(new Uint8Array(ktxB), caps, { forceRGBA: true });
  assertKtx2DecodedExact('MR', decA, ORM_MR_RGBA);
  assertKtx2DecodedExact('occ', decB, ORM_OCC_RGBA);
  for (let p = 0; p < 4; p++) {
    const mrG = decA.mipmaps[0].data[p * 4 + 1];
    const mrB = decA.mipmaps[0].data[p * 4 + 2];
    const compR = decB.mipmaps[0].data[p * 4]; // compositeOrm replaces R with occlusion R
    if (mrG === mrB || compR === mrG || compR === mrB) {
      throw new Error(`ORM channel values not distinct at pixel ${p}: R=${compR} G=${mrG} B=${mrB}`);
    }
  }
  return {
    transcoder: decA.transcoderName,
    transcodedFormat: decA.transcodedFormat,
    width: decA.width,
    height: decA.height,
    ktxBytes: [ktxA.length, ktxB.length],
  };
}

function buildSourcesMd(dir) {
  const boomboxPath = path.join(dir, 'boombox.glb');
  let boomboxSize = 10614184;
  let boomboxSha = 'f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15';
  if (fs.existsSync(boomboxPath)) {
    const b = fs.readFileSync(boomboxPath);
    boomboxSize = b.length;
    boomboxSha = crypto.createHash('sha256').update(b).digest('hex');
  }
  const fileLines = FIXTURE_SPECS
    .filter((s) => s.key !== 'basisu' || fs.existsSync(path.join(dir, 'basisu.glb')))
    .map((s) => `- \`${s.file}\` — ${s.note}.`);
  return [
    '# glTF test & demo asset sources',
    '',
    '## Generated synthetic fixtures',
    '',
    'Every file listed below (and this `SOURCES.md`) is generated deterministically and offline by',
    '`tools/gen_gltf_fixtures.mjs`; the generator never modifies `boombox.glb` or `LICENSE.boombox.md`.',
    'The same fixtures are embedded as MoonBit `Bytes` constants in',
    '`moonbaby/gltf/generated_gltf_fixtures.mbt`. `texture.webp` is a lossless VP8L WebP encoded once',
    'offline (Pillow/libwebp) and embedded as constant bytes; `orm-composite-ktx2.glb` embeds two',
    'uncompressed RGBA8 KTX2 containers verified with the pinned `demo/assets/ktx2-decoder/babylon.ktx2Decoder.js`.',
    '',
    ...fileLines,
    '- `SOURCES.md` — this provenance manifest.',
    '',
    '## BoomBox model (fetched, not generated)',
    '- Files: `boombox.glb` and `LICENSE.boombox.md` (local license file copied from upstream `Models/BoomBox/LICENSE.md`).',
    '- Source: https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox',
    '- License: CC0 1.0 Universal (`LICENSE.boombox.md`; https://github.com/KhronosGroup/glTF-Sample-Assets/blob/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox/LICENSE.md)',
    `- Size: ${boomboxSize} bytes`,
    `- SHA-256: \`${boomboxSha}\``,
    '- Fetched by `tools/fetch_demo_assets.sh`; runtime/CI never accesses the network.',
    '',
  ].join('\n');
}

async function writeAll() {
  const fixtures = buildGltfFixtures();
  const ktxSummary = await verifyOrmKtx2Fixture(fixtures.orm_composite_ktx2);
  const dir = path.join(root, 'demo/assets/gltf');
  fs.mkdirSync(dir, { recursive: true });
  for (const spec of FIXTURE_SPECS) {
    if (fixtures[spec.key]) {
      const outPath = path.join(dir, spec.file);
      fs.mkdirSync(path.dirname(outPath), { recursive: true });
      fs.writeFileSync(outPath, fixtures[spec.key]);
    }
  }
  const lines = [
    '// Generated by tools/gen_gltf_fixtures.mjs — DO NOT EDIT.',
    '// Deterministic synthetic glTF/GLB fixtures for pure wasm-gc/js tests.',
  ];
  for (const spec of FIXTURE_SPECS) {
    if (!fixtures[spec.key]) continue;
    lines.push('');
    lines.push('///|');
    lines.push(`pub let ${spec.constName} : Bytes = ${moonbitBytesLiteral(fixtures[spec.key])}`);
  }
  const formatted = formatMoonBitText(lines.join('\n'));
  const mbtText = formatted.replace(/\s+$/u, '') + '\n';
  fs.writeFileSync(path.join(root, 'moonbaby/gltf/generated_gltf_fixtures.mbt'), mbtText);
  fs.writeFileSync(path.join(dir, 'SOURCES.md'), buildSourcesMd(dir));
  return ktxSummary;
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  const summary = await writeAll();
  console.log('gen_gltf_fixtures: OK (real KTX2 decoder verified:', JSON.stringify(summary) + ')');
}

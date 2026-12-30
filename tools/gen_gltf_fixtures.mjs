#!/usr/bin/env node
// Deterministic glTF/GLB fixtures for pure tests, browser tests and demo05.
// All geometry is synthetic; BoomBox is fetched separately from Khronos.
import fs from 'node:fs';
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
  const img0 = ktx2 ? Buffer.from([0xab, 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb]) : png0;
  const img1 = ktx2 ? Buffer.from([0xab, 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb, 1]) : png1;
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
  };
}

function writeAll() {
  const fixtures = buildGltfFixtures();
  const dir = path.join(root, 'demo/assets/gltf');
  fs.mkdirSync(dir, { recursive: true });
  const fileNames = {
    core_triangle: 'core-triangle.glb',
    interleaved_quad: 'interleaved-quad.glb',
    sparse_triangle: 'sparse-triangle.glb',
    instancing: 'instancing.glb',
    texture_transform: 'texture-transform.glb',
    basisu: 'basisu.glb',
    orm_composite: 'orm-composite.glb',
    orm_composite_ktx2: 'orm-composite-ktx2.glb',
    external_gltf: 'external.gltf',
    external0_bin: 'external0.bin',
    external1_bin: 'external1.bin',
    external_png: 'external.png',
  };
  for (const [key, name] of Object.entries(fileNames)) {
    if (fixtures[key]) fs.writeFileSync(path.join(dir, name), fixtures[key]);
  }
  const lines = [
    '// Generated by tools/gen_gltf_fixtures.mjs — DO NOT EDIT.',
    '// Deterministic synthetic glTF/GLB fixtures for pure wasm-gc/js tests.',
    '',
  ];
  const constNames = {
    core_triangle: 'fixture_core_triangle',
    interleaved_quad: 'fixture_interleaved_quad',
    sparse_triangle: 'fixture_sparse_triangle',
    instancing: 'fixture_instancing',
    texture_transform: 'fixture_texture_transform',
    basisu: 'fixture_basisu',
    orm_composite: 'fixture_orm_composite',
    orm_composite_ktx2: 'fixture_orm_composite_ktx2',
    external_gltf: 'fixture_external_gltf',
    external0_bin: 'fixture_external0_bin',
    external1_bin: 'fixture_external1_bin',
    external_png: 'fixture_external_png',
  };
  for (const [key, name] of Object.entries(constNames)) {
    if (!fixtures[key]) continue;
    lines.push('///|');
    lines.push(`pub let ${name} : Bytes = ${moonbitBytesLiteral(fixtures[key])}`);
    lines.push('');
  }
  fs.writeFileSync(path.join(root, 'moonbaby/gltf/generated_gltf_fixtures.mbt'), formatMoonBitText(lines.join('\n')));
  fs.writeFileSync(path.join(dir, 'SOURCES.md'), `# glTF test & demo asset sources

## Generated synthetic fixtures
\`core-triangle.glb\`, \`interleaved-quad.glb\`, \`sparse-triangle.glb\`, \`instancing.glb\`,
\`texture-transform.glb\`, \`basisu.glb\`, \`external.gltf\`, \`external0.bin\`,
\`external1.bin\` and \`external.png\` are generated deterministically offline by
\`tools/gen_gltf_fixtures.mjs\`. \`basisu.glb\` embeds the S5 UASTC fixture bytes.

## BoomBox.glb
- Source: https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox
- License: CC0 1.0 Universal (https://github.com/KhronosGroup/glTF-Sample-Assets/blob/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox/LICENSE.md)
- Size: 10614184 bytes
- SHA-256: \`f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15\`
- Fetched by \`tools/fetch_demo_assets.sh\`; runtime/CI never accesses the network.
`);
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  writeAll();
  console.log('gen_gltf_fixtures: OK');
}

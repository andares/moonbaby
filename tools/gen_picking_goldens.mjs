#!/usr/bin/env node
// Generates pinned @babylonjs/lite@1.48.0 S7 picking goldens: pick-zoomed VP,
// shader token contract, pipeline descriptors, detailed barycentrics/world
// matrices and helper outputs.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { formatMoonBitText } from './gen_environment_fixtures.mjs';

// Node has no WebGPU globals; provide the standard flag constants.
globalThis.GPUTextureUsage ??= { COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8, RENDER_ATTACHMENT: 16 };
globalThis.GPUBufferUsage ??= { MAP_READ: 1, MAP_WRITE: 2, COPY_SRC: 4, COPY_DST: 8, INDEX: 16, VERTEX: 32, UNIFORM: 64, STORAGE: 128, INDIRECT: 256, QUERY_RESOLVE: 512 };
globalThis.GPUShaderStage ??= { VERTEX: 1, FRAGMENT: 2, COMPUTE: 4 };
globalThis.GPUColorWrite ??= { RED: 1, GREEN: 2, BLUE: 4, ALPHA: 8, ALL: 15 };
globalThis.GPUMapMode ??= { READ: 1, WRITE: 2 };

export const EXPECTED_VERSION = '1.48.0';
const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const upstreamRoot = path.join(root, '.repos', '@babylonjs', 'lite');
const upstreamLib = path.join(upstreamRoot, 'lib');
const outFile = path.join(root, 'moonbaby', 'picking', 'generated_picking_goldens.mbt');

export function assertPinnedVersion(pkg) {
  if (pkg.version !== EXPECTED_VERSION) {
    throw new Error(`pinned upstream version mismatch: expected ${EXPECTED_VERSION}, found ${pkg.version}`);
  }
  return pkg.version;
}

export function moonbitString(value) {
  let out = '';
  for (const ch of value) {
    const code = ch.codePointAt(0);
    if (ch === '\\') out += '\\\\';
    else if (ch === '"') out += '\\"';
    else if (ch === '\n') out += '\\n';
    else if (ch === '\r') out += '\\r';
    else if (ch === '\t') out += '\\t';
    else if (code < 0x20 || code === 0x7f) {
      throw new Error(`control character U+${code.toString(16)} in golden string`);
    } else out += ch;
  }
  return `"${out}"`;
}

function fmt(v) {
  if (!Number.isFinite(v)) throw new Error(`non-finite golden value: ${v}`);
  return Object.is(v, -0) ? '0' : Number(v).toString();
}

// Port of upstream gpu-picker.ts computePickVP (pinned source).
export function computePickVP(vp, sampleX, sampleY, w, h) {
  const out = new Array(16);
  const ndcX = (2 * sampleX) / w - 1;
  const ndcY = 1 - (2 * sampleY) / h;
  for (let c = 0; c < 4; c++) {
    const base = c * 4;
    const w3 = vp[base + 3];
    out[base] = w * (vp[base] - ndcX * w3);
    out[base + 1] = h * (vp[base + 1] - ndcY * w3);
    out[base + 2] = vp[base + 2];
    out[base + 3] = w3;
  }
  return out;
}

function makeFakeEngine() {
  const rec = { shaderModules: [], bindGroupLayouts: [], pipelineLayouts: [], renderPipelines: [] };
  const device = {
    features: new Set(),
    createBindGroupLayout(desc) { rec.bindGroupLayouts.push(desc); return { desc }; },
    createPipelineLayout(desc) { rec.pipelineLayouts.push(desc); return { desc }; },
    createShaderModule(desc) { rec.shaderModules.push(desc); return { desc }; },
    createRenderPipeline(desc) { rec.renderPipelines.push(desc); return { desc }; },
    createTexture(desc) { return { desc, createView() { return {}; }, destroy() {} }; },
    createBuffer(desc) { return { desc, destroy() {} }; },
  };
  return { engine: { _device: device, _rec: rec }, rec };
}

function describePipeline(desc) {
  const targets = (desc.fragment?.targets ?? []).map((t) => t.format).join(',');
  const ds = desc.depthStencil;
  const depth = ds ? `${ds.format}:${ds.depthCompare}:${!!ds.depthWriteEnabled}` : 'none';
  const prim = desc.primitive ?? {};
  const ms = desc.multisample ?? {};
  const vb = (desc.vertex?.buffers ?? []).map((b) => {
    const attrs = (b.attributes ?? []).map((a) => `${a.shaderLocation}:${a.offset}:${a.format}`).join(',');
    return `stride=${b.arrayStride}|step=${b.stepMode ?? 'vertex'}|attrs=${attrs}`;
  }).join(';');
  return `targets=${targets}\ndepth=${depth}\nprimitive=${prim.topology ?? 'triangle-list'},cull=${prim.cullMode ?? 'none'}\nmultisample=${ms.count ?? 1}\nvertex=${vb}`;
}

async function loadUpstream() {
  const pkg = JSON.parse(fs.readFileSync(path.join(upstreamRoot, 'package.json'), 'utf8'));
  assertPinnedVersion(pkg);
  async function imp(rel) { return import(pathToFileURL(path.join(upstreamLib, rel)).href); }
  return {
    pkg,
    pickingShader: await imp('picking/picking-shader.js'),
    pipeline: await imp('picking/picking-pipeline.js'),
    detailedPipeline: await imp('picking/picking-detailed-pipeline.js'),
    helpers: await imp('picking/picking-helpers.js'),
    detailed: await imp('picking/detailed-picking.js'),
    info: await imp('picking/picking-info.js'),
  };
}

export async function buildPickingGoldens() {
  const up = await loadUpstream();
  const entries = [];
  const pushNumbers = (id, numbers) => entries.push({ id, numbers: numbers.map(Number), text: '' });
  const pushText = (id, text) => entries.push({ id, numbers: [], text });

  const vp = [
    1.299038105676658, 0, 0, 0,
    0, 1.7320508075688772, 0, 0,
    0, 0, -1.000100010001, -1,
    0, 0, -0.1000100010001, 0,
  ];
  pushNumbers('pick_vp_center', computePickVP(vp, 4, 4, 8, 8));
  pushNumbers('pick_vp_edge', computePickVP(vp, 0.5, 7.5, 8, 8));

  // Capture upstream basic and detailed shaders via fake pipeline creation.
  let basicShader = '';
  let detailedShader = '';
  {
    const { engine, rec } = makeFakeEngine();
    up.pipeline.getPickingPipelineSet(engine, null, null);
    const desc = rec.renderPipelines[0];
    basicShader = rec.shaderModules[0].code;
    pushText('pipeline_basic', describePipeline(desc));
  }
  {
    const { engine, rec } = makeFakeEngine();
    up.detailedPipeline.getPickingPipelineSet(engine, null, null);
    const desc = rec.renderPipelines[0];
    detailedShader = rec.shaderModules[0].code;
    pushText('pipeline_detailed', describePipeline(desc));
  }
  // Upstream shader token contract consumed by our simplified shaders.
  const basicTokens = ['viewProjection', 'mat4x4f', 'pickId:u32', 'color:vec4f', 'depth:f32', 'pickId', 'input.p.z'];
  for (const t of ['>>16u', '>>8u', '&0xFFu', '/255.0']) {
    if (!basicShader.includes(t)) throw new Error(`upstream basic picking shader missing token ${t}`);
    basicTokens.push(t);
  }
  pushText('shader_basic_tokens', basicTokens.join(';'));
  const detailTokens = ['enable primitive_index;', 'primitive_index', 'bitcast<u32>', 'detail:vec4u'];
  for (const t of detailTokens) {
    if (!detailedShader.includes(t.replace(' ', ' '))) throw new Error(`upstream detailed picking shader missing token ${t}`);
  }
  pushText('shader_detail_tokens', detailTokens.join(';'));
  // Upstream full shader strings retained as reference text.
  pushText('shader_basic_reference', basicShader);
  pushText('shader_detailed_reference', detailedShader);

  // Detailed world matrix from upstream detailedWorldMatrix.
  const baseWorld = new Float32Array([
    1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 10, 0, 0, 1,
  ]);
  const inst = new Float32Array([
    0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 2, 3, 4, 1,
  ]);
  const matrices = new Float32Array(32);
  matrices.set(inst, 16);
  const meshForWorld = { thinInstances: { matrices, _version: 0 } };
  pushNumbers('detailed_world', Array.from(up.detailed.detailedWorldMatrix(baseWorld, meshForWorld, 1)));

  // Detailed barycentric + normals + UV + helper outputs.
  const positions = new Float32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]);
  const normals = new Float32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]);
  const uvs = new Float32Array([0, 0, 1, 0, 0, 1]);
  const indices = new Uint16Array([0, 1, 2]);
  const world = new Float32Array([
    1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1,
  ]);
  const mesh = {
    _cpuIndices: indices,
    _cpuNormals: normals,
    _cpuUvs: uvs,
    worldMatrix: world,
  };
  const info = up.info.createEmptyPickingInfo();
  info.hit = true;
  info.pickedMesh = mesh;
  const localPoint = [0.25, 0.25, 0];
  up.detailed.populateDetailedMeshInfo(info, mesh, 0, localPoint, positions, normals, world, true, null);
  pushNumbers('detailed_barycentric', [
    info.bu, info.bv,
    ...info.pickedNormal, ...info.pickedNormalWorld,
    ...info.pickedFaceNormal, ...info.pickedFaceNormalWorld,
  ]);
  const nLocal = up.helpers.getPickedNormal(info, false);
  const nWorld = up.helpers.getPickedNormal(info, true);
  const uv = up.helpers.getPickedUV(info);
  pushNumbers('helpers_normal_uv', [
    ...nLocal, ...nWorld, uv[0], uv[1],
  ]);
  // Flipped ray variant.
  const infoFlip = up.info.createEmptyPickingInfo();
  infoFlip.hit = true;
  infoFlip.pickedMesh = mesh;
  infoFlip.ray = { origin: [0, 0, -1], direction: [0, 0, 1], length: 1 };
  up.detailed.populateDetailedMeshInfo(infoFlip, mesh, 0, localPoint, positions, normals, world, true, null);
  pushNumbers('detailed_barycentric_flip', [
    infoFlip.bu, infoFlip.bv,
    ...infoFlip.pickedNormal, ...infoFlip.pickedNormalWorld,
    ...infoFlip.pickedFaceNormal, ...infoFlip.pickedFaceNormalWorld,
  ]);
  const fnFlip = up.helpers.getPickedNormal(infoFlip, false);
  const fnFlipW = up.helpers.getPickedNormal(infoFlip, true);
  const uvFlip = up.helpers.getPickedUV(infoFlip);
  pushNumbers('helpers_normal_uv_flip', [
    ...fnFlip, ...fnFlipW, uvFlip[0], uvFlip[1],
  ]);

  // ID encoding values 24-bit roundtrip.
  pushNumbers('pick_id_values', [1, 255, 256, 4096, 65535, 16777215]);

  const ids = new Set();
  for (const e of entries) {
    if (ids.has(e.id)) throw new Error(`duplicate golden case id: ${e.id}`);
    ids.add(e.id);
  }
  return entries;
}

export function renderPickingGoldens(entries) {
  const lines = [
    '// Generated by tools/gen_picking_goldens.mjs — DO NOT EDIT.',
    '// Pinned @babylonjs/lite@1.48.0 GPU picking goldens.',
    '',
    '///|',
    'pub(all) struct PickingGolden {',
    '  id : String',
    '  numbers : FixedArray[Double]',
    '  text : String',
    '}',
    '',
    '///|',
    'pub let picking_goldens : Array[PickingGolden] = [',
  ];
  for (const e of entries) {
    lines.push(
      `  { id: ${moonbitString(e.id)}, numbers: [${e.numbers.map(fmt).join(', ')}], text: ${moonbitString(e.text)}, },`,
    );
  }
  lines.push(']');
  lines.push('');
  return formatMoonBitText(lines.join('\n'));
}

export async function generate({ write = true } = {}) {
  const entries = await buildPickingGoldens();
  const text = renderPickingGoldens(entries);
  if (write) fs.writeFileSync(outFile, text);
  return { entries, text };
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  const result = await generate();
  console.log(`gen_picking_goldens: OK (${result.entries.length} entries)`);
}

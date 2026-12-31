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
  const rec = { shaderModules: [], bindGroupLayouts: [], pipelineLayouts: [], renderPipelines: [], bindGroups: [], passCalls: [] };
  const device = {
    features: new Set(['primitive-index']),
    createBindGroupLayout(desc) { rec.bindGroupLayouts.push(desc); return { desc }; },
    createPipelineLayout(desc) { rec.pipelineLayouts.push(desc); return { desc }; },
    createBindGroup(desc) { rec.bindGroups.push(desc); return { desc, label: desc.label }; },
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
    deformProj: await imp('picking/deform-picking-projection.js'),
    advShader: await imp('picking/picking-advanced-shader.js'),
    advPipeline: await imp('picking/picking-advanced-pipeline.js'),
    deformedVertex: await imp('picking/deformed-vertex.js'),
    deformMath: await imp('picking/deformation-math.js'),
  };
}


function describeRawPickBgl(desc) {
  return (desc.entries || []).map((e) => {
    let kind;
    if (e.texture) kind = 'texture:' + e.texture.sampleType;
    else if (e.buffer) kind = 'buffer:' + e.buffer.type;
    else throw new Error('unexpected pick BGL entry');
    return `binding=${e.binding}|visibility=${e.visibility}|${kind}`;
  }).join(';');
}

function describeRawPickVbl(layouts) {
  return (layouts || []).map((l) => {
    const attrs = (l.attributes || []).map((a) => `${a.shaderLocation}:${a.offset}:${a.format}`).join(',');
    return `stride=${l.arrayStride}|step=${l.stepMode ?? 'vertex'}|attrs=${attrs}`;
  }).join(';');
}

function buildDeformPickingGoldens(up) {
  const out = [];
  const pushText = (id, text) => out.push({ id, numbers: [], text });
  const pushNums = (id, nums) => out.push({ id, numbers: nums.map(Number), text: '' });

  for (const [skelMode, skeleton, has8] of [['skin0', false, false], ['skin4', true, false], ['skin8', true, true]]) {
    for (const [morphMode, morph] of [['nomorph', false], ['morph', true]]) {
      if (!skeleton && !morph) continue; // affine covered by S7 goldens
      const tag = `${skelMode}_${morphMode}`;
      const skelObj = skeleton ? {
        jointsBuffer: { name: 'joints' },
        weightsBuffer: { name: 'weights' },
        joints1Buffer: has8 ? { name: 'joints1' } : null,
        weights1Buffer: has8 ? { name: 'weights1' } : null,
        boneTexture: { createView() { return { view: true }; } },
      } : null;
      const morphObj = morph ? { deltasBuffer: { name: 'deltas' }, weightsBuffer: { name: 'mweights' } } : null;
      const mesh = { skeleton: skelObj, morphTargets: morphObj };

      const { engine: e0 } = makeFakeEngine();
      const proj = up.deformProj.getDeformPickingProjection(e0, mesh);
      if (!proj) throw new Error(`expected deform projection for ${tag}`);

      for (const thin of [false, true]) {
        for (const detailed of [false, true]) {
          const { engine: e2, rec: r2 } = makeFakeEngine();
          const proj2 = up.deformProj.getDeformPickingProjection(e2, mesh);
          up.advPipeline.getPickingPipelineSet(e2, null, detailed, proj2);
          const desc = r2.renderPipelines[thin ? 1 : 0];
          const expectedCode = up.advShader.pickingShaderVariantSource(thin, { detailed, _vertexProjection: proj2.shader });
          if (desc.vertex.module.desc.code !== expectedCode) {
            throw new Error(`pipeline WGSL mismatch for ${tag} thin=${thin} detailed=${detailed}`);
          }
          const idSuffix = `${tag}_${thin ? 'ti' : 'reg'}_${detailed ? 'd' : 'b'}`;
          pushText(`s8_pick_wgsl_${idSuffix}`, desc.vertex.module.desc.code);
          // Pipeline descriptor summary (vertex layouts, targets, depth, primitive).
          pushText(`s8_pick_pipe_${idSuffix}`, describePipeline(desc));
          if (thin === false && detailed === false) {
            // Bind group layouts used by the pipeline layout (length and labels/counts).
            const layouts = desc.layout.bindGroupLayouts || r2.pipelineLayouts[r2.pipelineLayouts.length - 1].bindGroupLayouts;
            pushNums(`s8_pick_layout_counts_${tag}`, [
              layouts.length,
              proj2.regularBGL.desc.entries.length,
            ]);
          }
        }
      }
      // BGL + vertex layouts strings (shared by thin/regular deform projections).
      pushText(`s8_pick_bgl_${tag}`, describeRawPickBgl(proj.regularBGL.desc));
      pushText(`s8_pick_vbl_${tag}`, describeRawPickVbl(proj._buffers));

      // bindDeformPickingProjection call sequence recorded by a fake pass.
      for (const discardBound of [false, true]) {
        const { engine: eb, rec: rb } = makeFakeEngine();
        const pass = {
          setBindGroup(index, bg) { void bg; rb.passCalls.push(`bg:${index}`); },
          setVertexBuffer(slot, buf) { rb.passCalls.push(`vb:${slot}:${buf.name}`); },
        };
        const pipeline = { getBindGroupLayout(g) { return { group: g }; } };
        up.deformProj.bindDeformPickingProjection(eb, pass, pipeline, mesh, 1, discardBound);
        pushText(`s8_pick_bindseq_${tag}_${discardBound ? 'd1' : 'd0'}`, rb.passCalls.join(';'));
        const createdBg = rb.bindGroups[rb.bindGroups.length - 1];
        pushNums(`s8_pick_bg_entries_${tag}_${discardBound ? 'd1' : 'd0'}`, [createdBg.entries.length, rb.passCalls.length]);
      }
    }
  }

  // CPU deformed position and snapshot triangle / detailed info goldens.
  const positions = new Float32Array([
    0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1,
  ]);
  const normals = new Float32Array([
    0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1,
  ]);
  const indices = new Uint16Array([0, 1, 2]);
  const t0pos = new Float32Array([
    0.2, 0, 0, 0.1, 0.3, 0, -0.1, 0.1, 0.05, 0.05, -0.1, 0.2,
  ]);
  const t1pos = new Float32Array([
    -0.15, 0.1, 0.05, 0.05, -0.2, 0.1, 0.2, 0.05, -0.15, 0.1, 0.1, 0,
  ]);
  const makeBones = (offset) => {
    const b = new Float32Array(8 * 16);
    for (let bone = 0; bone < 8; bone++) {
      const o = bone * 16;
      b[o] = 1; b[o + 5] = 1; b[o + 10] = 1; b[o + 15] = 1;
      b[o + 12] = offset + bone * 0.3;
      b[o + 13] = bone * 0.125 - offset * 0.5;
      b[o + 14] = bone * -0.2;
    }
    return b;
  };
  const boneMatA = makeBones(0.25);
  const boneMatB = makeBones(1.5); // N+1 live pose diverged from captured N pose

  for (const variant of ['skin4morph', 'skin8morph', 'morphonly', 'skin8only']) {
    const hasSk = variant !== 'morphonly';
    const hasM = variant !== 'skin8only';
    const has8 = variant.startsWith('skin8');
    const joints = new Uint16Array(4 * 4);
    const weights = new Float32Array(4 * 4);
    const joints1 = has8 ? new Uint16Array(4 * 4) : null;
    const weights1 = has8 ? new Float32Array(4 * 4) : null;
    for (let v = 0; v < 4; v++) {
      joints.set([v % 4, (v + 1) % 4, (v + 2) % 4, (v + 3) % 4], v * 4);
      weights.set([0.5, 0.25, 0.125, 0.125], v * 4);
      if (has8) {
        joints1.set([(v + 4) % 8, (v + 5) % 8, (v + 6) % 8, (v + 7) % 8], v * 4);
        weights1.set([0.1, -0.05, 0.2, 0], v * 4); // includes negative weight -> exercised exact math
      }
    }
    const mkMesh = (bonesArr, mWeights) => ({
      _cpuPositions: positions,
      _cpuNormals: normals,
      _cpuIndices: indices,
      skeleton: hasSk ? { boneMatrices: bonesArr, joints, weights, joints1, weights1, boneCount: 8 } : undefined,
      morphTargets: hasM ? { count: 2, weights: Float32Array.from(mWeights), targets: [{ positions: t0pos }, { positions: t1pos }] } : undefined,
      worldMatrix: new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]),
    });
    const meshA = mkMesh(boneMatA, [0.75, -0.35]);
    const queryIndices = [0, 1, 2, 3, -1, 4, 99];
    const cpuNums = [];
    for (const vi of queryIndices) {
      const out = { x: 9, y: 8, z: 7 };
      const ok = up.deformedVertex.computeDeformedPositionToRef(meshA, vi, out);
      cpuNums.push(ok ? 1 : 0, out.x, out.y, out.z);
    }
    const localPoint = Array.from(new Float32Array([0.33, 0.28, 0.02]));
    pushText(`s8_deform_inputs_${variant}`, JSON.stringify({
      positions: Array.from(positions),
      normals: Array.from(normals),
      indices: Array.from(indices),
      t0pos: Array.from(t0pos),
      t1pos: Array.from(t1pos),
      boneMatA: Array.from(boneMatA),
      boneMatB: Array.from(boneMatB),
      joints: Array.from(joints),
      weights: Array.from(weights),
      joints1: joints1 ? Array.from(joints1) : null,
      weights1: weights1 ? Array.from(weights1) : null,
      hasSk, hasM, has8,
      mWeightsA: [0.75, -0.35],
      mWeightsB: [0.1, 0.6],
      localPoint,
      queryIndices,
    }));
    pushNums(`s8_deform_cpu_${variant}`, cpuNums);

    // Captured pose N vs advanced live pose N+1 triangle positions.
    const meshB = mkMesh(boneMatB, [0.1, 0.6]);
    const poses = up.deformedVertex.captureDeformPoses([{ mesh: meshA }]);
    const triN = new Float32Array(9);
    const triLiveOnB = new Float32Array(9);
    up.deformedVertex.deformTriangleToRef(meshA, 0, 1, 2, triN, poses.get(meshA));
    // Apply snapshot N onto meshB (which carries live pose B) -> must equal triN!
    const triSnapshotOnB = new Float32Array(9);
    up.deformedVertex.deformTriangleToRef(meshB, 0, 1, 2, triSnapshotOnB, poses.get(meshA));
    up.deformedVertex.deformTriangleToRef(meshB, 0, 1, 2, triLiveOnB, null);
    pushNums(`s8_deform_tri_n_${variant}`, Array.from(triN));
    pushNums(`s8_deform_tri_snap_on_liveB_${variant}`, Array.from(triSnapshotOnB));
    pushNums(`s8_deform_tri_liveB_${variant}`, Array.from(triLiveOnB));

    // Detailed info using upstream deformerFor(poses, mesh) with localPoint derived from rest triangle centroid.
    const world = new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,2,0,0,1]);
    const meshD = mkMesh(boneMatB, [0.1, 0.6]);
    // Use pose N captured from meshA via deformerFor poses map bound to meshD.
    const posesD = new Map([[meshD, poses.get(meshA)]]);
    const deformTri = up.deformedVertex.deformerFor(posesD, meshD);

    const info = up.info.createEmptyPickingInfo();
    info.hit = true;
    info.pickedMesh = meshD;
    up.detailed.populateDetailedMeshInfo(info, meshD, 0, localPoint, positions, normals, world, true, deformTri);
    pushNums(`s8_deform_detail_${variant}`, [
      info.bu, info.bv,
      ...info.pickedNormal, ...info.pickedNormalWorld,
      ...info.pickedFaceNormal, ...info.pickedFaceNormalWorld,
    ]);
  }
  return out;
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

  const deformEntries = buildDeformPickingGoldens(up);
  for (const e of deformEntries) entries.push(e);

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

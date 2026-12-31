#!/usr/bin/env node
// Generates glTF CPU goldens from the pinned @babylonjs/lite@1.48.0 runtime
// and the deterministic fixtures written by gen_gltf_fixtures.mjs.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { buildGltfFixtures, root } from './gen_gltf_fixtures.mjs';
import { formatMoonBitText } from './gen_environment_fixtures.mjs';

// Node has no WebGPU globals; pinned runtime reads these usage/stage flags.
globalThis.GPUTextureUsage ??= { COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8, RENDER_ATTACHMENT: 16 };
globalThis.GPUBufferUsage ??= { MAP_READ: 1, MAP_WRITE: 2, COPY_SRC: 4, COPY_DST: 8, INDEX: 16, VERTEX: 32, UNIFORM: 64, STORAGE: 128, INDIRECT: 256, QUERY_RESOLVE: 512 };
globalThis.GPUShaderStage ??= { VERTEX: 1, FRAGMENT: 2, COMPUTE: 4 };

export const EXPECTED_VERSION = '1.48.0';

export function assertPinnedVersion(pkg) {
  if (!pkg || pkg.version !== EXPECTED_VERSION) {
    throw new Error(`pinned upstream version mismatch: expected ${EXPECTED_VERSION}, found ${pkg && pkg.version}`);
  }
  return pkg.version;
}

function toArrayBuffer(buf) {
  return buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
}

async function loadUpstream() {
  const pkgPath = path.join(root, '.repos/@babylonjs/lite/package.json');
  const pkg = JSON.parse(fs.readFileSync(pkgPath, 'utf8'));
  assertPinnedVersion(pkg);
  const lib = path.join(root, '.repos/@babylonjs/lite/lib');
  async function imp(rel) { return import(pathToFileURL(path.join(lib, rel)).href); }
  return {
    glbParser: await imp('loader-gltf/gltf-glb-parser.js'),
    parser: await imp('loader-gltf/gltf-parser.js'),
    normals: await imp('loader-gltf/gltf-normals.js'),
    color: await imp('loader-gltf/gltf-color-normalize.js'),
    sparse: await imp('loader-gltf/gltf-feature-sparse.js'),
    interleave: await imp('loader-gltf/gltf-interleave.js'),
    math: await imp('math/mat4.js'),
    gltfAnim: await imp('loader-gltf/gltf-animation.js'),
    skelFeature: (await imp('loader-gltf/gltf-feature-skeleton.js')).default,
    morphFeature: (await imp('loader-gltf/gltf-feature-morph.js')).default,
    groupMod: await imp('animation/animation-group.js'),
    gpuFlags: await imp('engine/gpu-flags.js'),
  };
}

function numbers(typed) {
  return Array.from(typed, (v) => Number(v));
}

function moonString(s) {
  return JSON.stringify(s);
}

export async function buildGltfGoldens() {
  const up = await loadUpstream();
  const fixtures = buildGltfFixtures();
  const entries = [];
  const push = (id, values) => entries.push({ id, values: values.map(Number) });

  const core = up.glbParser.parseGlbContainer(toArrayBuffer(fixtures.core_triangle));
  for (const [id, idx] of [
    ['core_position', 0],
    ['core_normal', 1],
    ['core_uv', 2],
    ['core_indices', 3],
  ]) {
    push(id, numbers(up.parser.resolveAccessor(core.json, core.binChunk, idx)._data));
  }

  const sparseFixture = up.glbParser.parseGlbContainer(toArrayBuffer(fixtures.sparse_triangle));
  const replaced = await up.sparse.default.preParse(sparseFixture.json, sparseFixture.binChunk, '');
  const sparseBin = replaced || sparseFixture.binChunk;
  push('sparse_position', numbers(up.parser.resolveAccessor(sparseFixture.json, sparseBin, 0)._data));

  const inter = up.glbParser.parseGlbContainer(toArrayBuffer(fixtures.interleaved_quad));
  const primitive = inter.json.meshes[0].primitives[0];
  const identity = up.math.createIdentityMat4();
  const partial = await up.interleave.buildInterleavedPartial(
    inter.json,
    inter.binChunk,
    primitive,
    identity,
    0,
  );
  push('interleave_p_stride', [partial._vb._p._stride]);
  push('interleave_p_offset', [partial._vb._p._offset]);
  push('interleave_n_stride', [partial._vb._n._stride]);
  push('interleave_u_offset', [partial._vb._u._offset]);
  push('interleave_vertex_count', [partial._vertexCount]);
  push('interleave_index_count', [partial._indexCount]);

  const smoothPos = new Float32Array([0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0]);
  const smoothIdx = new Uint16Array([0, 1, 2, 0, 2, 3]);
  push('smooth_normals', numbers(up.normals.computeSmoothNormals(smoothPos, smoothIdx, 4)));
  push('sequential_indices_u16', numbers(up.normals.createSequentialIndices(5)));

  push('color_vec3_u8', numbers(up.color.normalizeColorToVec4(new Uint8Array([255, 128, 0, 0, 64, 255]), 2, 3)));
  push('color_vec4_u16', numbers(up.color.normalizeColorToVec4(new Uint16Array([65535, 32768, 0, 16384]), 1, 4)));
  push('uv_u8', numbers(up.color.normalizeUvToVec2(new Uint8Array([255, 128, 0, 64]), 2)));

  const parents = up.parser.buildParentMap(core.json);
  const cache = new Map();
  const world = up.parser.computeNodeWorldMatrix(core.json, 0, parents, cache);
  push('core_node_world', numbers(world));

  const inst = up.glbParser.parseGlbContainer(toArrayBuffer(fixtures.instancing));
  push('instancing_translation', numbers(up.parser.resolveAccessor(inst.json, inst.binChunk, 4)._data));
  push('instancing_primitive_count', [inst.json.meshes[0].primitives.length]);

  const rigEntries = [
    ...await buildUpstreamRigGoldens(up, fixtures, 'rig', 'animation_rig'),
    ...await buildUpstreamRigGoldens(up, fixtures, 'skin4', 'skin4_normalized'),
    ...await buildUpstreamRigGoldens(up, fixtures, 'skin8', 'skin8_interleaved'),
  ];
  for (const e of rigEntries) entries.push({ id: e.id, values: e.values, text: e.text });

  return entries;
}


// Executes pinned upstream skeleton/morph feature applyMesh, extractSkin,
// parseAnimationData and createAnimationGroups against a synthetic fixture.
async function buildUpstreamRigGoldens(up, fixtures, prefix, fixtureKey) {
  const glbBytes = fixtures[fixtureKey];
  const ab = glbBytes.buffer.slice(glbBytes.byteOffset, glbBytes.byteOffset + glbBytes.byteLength);
  const { json, binChunk } = up.glbParser.parseGlbContainer(ab);
  const buffers = [];
  const textureWrites = [];
  const device = {
    createTexture(desc) {
      return { desc, createView() { return { release() {} }; }, destroy() {} };
    },
    createBuffer(desc) {
      const entry = { desc, ab: new ArrayBuffer(desc.size), bytes: null };
      buffers.push(entry);
      return {
        desc,
        getMappedRange() { return entry.ab; },
        unmap() { entry.bytes = new Uint8Array(entry.ab.slice(0)); },
        destroy() {},
      };
    },
    queue: {
      writeBuffer() {},
      writeTexture(dst, data, layout, size) {
        textureWrites.push({ width: size.width, height: size.height, bytesPerRow: layout.bytesPerRow, bytes: data.byteLength });
      },
    },
  };
  const engine = { _device: device };
  const parentMap = up.parser.buildParentMap(json);
  const cache = new Map();
  const meshes = [];
  let skinMesh = null;
  let morphMesh = null;
  let skinNodeIndex = -1;
  let morphPrim = null;
  for (let ni = 0; ni < json.nodes.length; ni++) {
    const node = json.nodes[ni];
    if (node.mesh === undefined) continue;
    const world = up.parser.computeNodeWorldMatrix(json, ni, parentMap, cache);
    const primCount = json.meshes[node.mesh].primitives.length;
    for (let pi = 0; pi < primCount; pi++) {
      const prim = json.meshes[node.mesh].primitives[pi];
      const vertexCount = json.accessors[prim.attributes.POSITION].count;
      const mesh = {};
      const md = { _nodeIndex: ni, _primitive: prim, _decoded: null, _worldMatrix: world, _vertexCount: vertexCount };
      await up.skelFeature.applyMesh(md, mesh, { _json: json, _binChunk: binChunk, _parentMap: parentMap, _worldMatrixCache: cache, _engine: engine });
      await up.morphFeature.applyMesh(md, mesh, { _json: json, _binChunk: binChunk, _engine: engine });
      if (mesh.skeleton && !skinMesh) { skinMesh = mesh; skinNodeIndex = ni; }
      if (mesh.morphTargets && !morphMesh) { morphMesh = mesh; morphPrim = prim; }
      meshes.push(mesh);
    }
  }
  if (!skinMesh || !morphMesh) throw new Error(`${prefix}: expected both skin and morph primitives`);
  const skel = skinMesh.skeleton;
  const morph = morphMesh.morphTargets;
  const skinIdx = json.nodes[skinNodeIndex].skin;
  const skinWorld = up.parser.computeNodeWorldMatrix(json, skinNodeIndex, parentMap, cache);
  const skinInfo = up.gltfAnim.extractSkin(json, binChunk, skinIdx, skinWorld, parentMap, cache);

  const out = [];
  const pushNum = (suffix, values) => out.push({ id: `${prefix}_${suffix}`, values: Array.from(values, Number), text: '' });
  const pushText = (suffix, obj) => out.push({ id: `${prefix}_${suffix}`, values: [], text: JSON.stringify(obj) });

  pushNum('joints', skel.joints);
  pushNum('weights', skel.weights);
  if (skel.joints1) pushNum('joints1', skel.joints1);
  if (skel.weights1) pushNum('weights1', skel.weights1);
  pushNum('bone_matrices', skel.boneMatrices);
  pushNum('ibm', skinInfo.inverseBindMatrices);
  pushNum('morph_weights', morph.weights);
  // Find deltas buffer by exact byte size of packed deltas:
  const vertexCount = json.accessors[morphPrim.attributes.POSITION].count;
  const deltasByteLen = morph.count * vertexCount * 6 * 4;
  const mappedDeltaEntries = buffers.filter((b) => b.bytes && b.bytes.byteLength === align4Js(deltasByteLen));
  const dEntry = mappedDeltaEntries[mappedDeltaEntries.length - 1];
  if (!dEntry) throw new Error(`${prefix}: deltas mapped buffer not found`);
  const dFloats = new Float32Array(dEntry.ab.slice(0, deltasByteLen));
  pushNum('morph_deltas', dFloats);
  // Weights buffer bytes: first mapped buffer with 16 + count*4 bytes after creation.
  const wByteLen = 16 + morph.count * 4;
  const wCandidates = buffers.filter((b) => b.bytes && b.bytes.byteLength === align4Js(wByteLen));
  const wEntry = wCandidates[wCandidates.length - 1];
  if (!wEntry) throw new Error(`${prefix}: weights mapped buffer not found`);
  pushNum('morph_weights_buf_bytes', Array.from(wEntry.bytes.subarray(0, wByteLen)));
  const tw = textureWrites[textureWrites.length - 1];
  const mappedBufSizes = buffers.filter((b) => b.bytes).map((b) => b.desc.size);
  // Vertex buffer sizes from createSkeleton: [joints, weights, (joints1, weights1)] aligned sizes.
  const jSize = Math.max(skel.joints.length * 4, 4);
  const wSize = Math.max(skel.weights.length * 4, 4);
  const j1Size = skel.joints1 ? skel.joints1.length * 4 : 0;
  const w1Size = skel.weights1 ? skel.weights1.length * 4 : 0;
  pushNum('skeleton_gpu_layout', [
    skel.boneCount, skel.boneCount * 4, 1, skel.boneTexture.desc.usage, tw.bytesPerRow, tw.width, tw.height,
    jSize, wSize, j1Size, w1Size, mappedBufSizes.length,
  ]);

  const animData = up.gltfAnim.parseAnimationData(json, binChunk, meshes, parentMap, cache, [], undefined);
  if (!animData) throw new Error(`${prefix}: parseAnimationData returned null`);
  pushNum('clip_durations', animData.clips.map((c) => c.duration));
  pushNum('morph_binding_nodes', animData.morphBindings.flatMap((mb) => [mb.nodeIdx, mb.targetCount]));
  const nodeRestFlat = [];
  for (const n of animData.nodes) {
    nodeRestFlat.push(n.parentIdx, n.tx, n.ty, n.tz, n.rx, n.ry, n.rz, n.rw, n.sx, n.sy, n.sz, n._matrix ? 1 : 0);
  }
  pushNum('node_rest_trs', nodeRestFlat);
  const samplerInputs = [];
  const samplerOutputs = [];
  for (const clip of animData.clips) {
    for (const s of clip.samplers) {
      for (const v of s.input) samplerInputs.push(v);
      for (const v of s.output) samplerOutputs.push(v);
    }
  }
  pushNum('sampler_inputs', samplerInputs);
  pushNum('sampler_outputs', samplerOutputs);

  const groups = up.groupMod.createAnimationGroups(animData);
  pushText('groups', groups.map((g) => ({
    name: g.name,
    isPlaying: g.isPlaying,
    duration: g.duration,
    frameRate: g.frameRate,
    currentTime: g.currentTime,
    weight: g.weight,
    loopAnimation: g.loopAnimation,
    targets: g.targetedAnimations.map((ta) => ({
      targetName: ta.targetName ?? null,
      nodeIndex: ta.nodeIndex ?? null,
      path: ta.path,
    })),
  })));
  pushText('structure', {
    boneCount: skel.boneCount,
    hasJoints1: !!skel.joints1,
    hasWeights1: !!skel.weights1,
    morphCount: morph.count,
    targetNames: morph.names ?? null,
    morphDeltasUsage: dEntry.desc.usage,
    morphWeightsUsage: wEntry.desc.usage,
    boneTextureFormat: skel.boneTexture.desc.format,
    excludedSorted: Array.from(animData.excludedNodeIndices).sort((a, b) => a - b),
    nodeNames: animData.nodeNames,
    samplerInterpolations: animData.clips.map((c) => c.samplers.map((s) => s.interpolation)),
    skeletonBindingCount: animData.skeletons.length,
    skeletonJointNodes: animData.skeletons.map((s) => Array.from(s.jointNodes)),
    skeletonBoneCounts: animData.skeletons.map((s) => s.boneCount),
  });
  return out;
}

function align4Js(n) { return (n + 3) & ~3; }

export function emitGoldens(entries) {
  const lines = [
    '// Generated by tools/gen_gltf_goldens.mjs — DO NOT EDIT.',
    '// CPU goldens produced by the pinned @babylonjs/lite@1.48.0 runtime.',
    '',
    '///|',
    'pub(all) struct GltfNumberGolden {',
    '  id : String',
    '  values : FixedArray[Double]',
    '}',
    '',
    '///|',
    'pub let gltf_number_goldens : Array[GltfNumberGolden] = [',
  ];
  const seenIds = new Set();
  for (const e of entries) {
    if (seenIds.has(e.id)) throw new Error(`duplicate glTF golden id: ${e.id}`);
    seenIds.add(e.id);
  }
  for (const e of entries) {
    if (e.text) continue;
    const vals = e.values.map((v) => {
      if (!Number.isFinite(v)) throw new Error(`non-finite golden value in ${e.id}`);
      return Number(v).toString();
    }).join(', ');
    lines.push(`  { id: ${moonString(e.id)}, values: [${vals}] },`);
  }
  lines.push(']');
  lines.push('');
  lines.push('///|');
  lines.push('pub(all) struct GltfTextGolden {');
  lines.push('  id : String');
  lines.push('  text : String');
  lines.push('}');
  lines.push('');
  lines.push('///|');
  lines.push('pub let gltf_text_goldens : Array[GltfTextGolden] = [');
  for (const e of entries) {
    if (e.text) lines.push(`  { id: ${moonString(e.id)}, text: ${moonString(e.text)} },`);
  }
  lines.push(']');
  lines.push('');
  return formatMoonBitText(lines.join('\n'));
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  const entries = await buildGltfGoldens();
  const out = path.join(root, 'moonbaby/gltf/generated_gltf_goldens.mbt');
  fs.writeFileSync(out, emitGoldens(entries));
  console.log(`gen_gltf_goldens: OK (${entries.length} entries)`);
}

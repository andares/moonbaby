#!/usr/bin/env node
// Generates deterministic S8 animation goldens by executing the pinned
// @babylonjs/lite@1.48.0 runtime modules (easing, evaluate, create-skeleton,
// create-morph-targets, skeleton-updater controller, animation groups/manager,
// weighted glTF mixer, property mixer/fade, curve editing). Numeric expected
// values, upload offsets/layouts/payloads and track snapshots come from those
// upstream runs — never from a MoonBit mirror or hash-only comparison.

import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { formatMoonBitText } from './gen_environment_fixtures.mjs';

// Node has no WebGPU globals; factories read BU/TU constants from gpu-flags.js.
globalThis.GPUTextureUsage ??= { COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8, RENDER_ATTACHMENT: 16 };
globalThis.GPUBufferUsage ??= { MAP_READ: 1, MAP_WRITE: 2, COPY_SRC: 4, COPY_DST: 8, INDEX: 16, VERTEX: 32, UNIFORM: 64, STORAGE: 128, INDIRECT: 256 };
globalThis.GPUShaderStage ??= { VERTEX: 1, FRAGMENT: 2, COMPUTE: 4 };

export const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
export const EXPECTED_VERSION = '1.48.0';
export const OUT_FILE = path.join(root, 'moonbaby/core/generated_animation_goldens.mbt');

export function assertPinnedVersion(pkg) {
  if (!pkg || pkg.version !== EXPECTED_VERSION) {
    throw new Error(`pinned upstream version mismatch: expected ${EXPECTED_VERSION}, found ${pkg && pkg.version}`);
  }
  return pkg.version;
}

function numLit(v) {
  if (Number.isNaN(v)) throw new Error('golden contains NaN');
  if (!Number.isFinite(v)) return v > 0 ? '1.0e300' : '-1.0e300';
  const s = String(v);
  return /[.e]/.test(s) ? s : `${s}.0`;
}
const arr = (xs) => '[' + xs.map(numLit).join(', ') + ']';

export async function loadUpstream() {
  const pkgPath = path.join(root, '.repos/@babylonjs/lite/package.json');
  const pkg = JSON.parse(fs.readFileSync(pkgPath, 'utf8'));
  assertPinnedVersion(pkg);
  const lib = path.join(root, '.repos/@babylonjs/lite/lib');
  const imp = (rel) => import(pathToFileURL(path.join(lib, rel)).href);
  return {
    pkg,
    gpuFlags: await imp('engine/gpu-flags.js'),
    easing: await imp('animation/easing.js'),
    evaluate: await imp('animation/evaluate.js'),
    createSkeletonMod: await imp('skeleton/create-skeleton.js'),
    morphMod: await imp('morph/create-morph-targets.js'),
    updater: await imp('skeleton/skeleton-updater.js'),
    groupMod: await imp('animation/animation-group.js'),
    groupTask: await imp('animation/animation-group-task.js'),
    managerMod: await imp('animation/animation-manager.js'),
    gltfMixer: await imp('animation/weighted-gltf-mixer.js'),
    pointerMixer: await imp('animation/weighted-pointer-mixer.js'),
    weightMod: await imp('animation/animation-weight.js'),
    fadeMod: await imp('animation/animation-weight-fade.js'),
    maskMod: await imp('animation/animation-group-mask.js'),
    propMod: await imp('animation/property-animation.js'),
    curveMod: await imp('animation/animation-curve-editing.js'),
  };
}

// ── Recording fake GPU device ────────────────────────────────────────────────

function writeBufferFloats(data, dataOffset = 0, size) {
  if (data instanceof ArrayBuffer) {
    const byteOffset = Number(dataOffset || 0);
    const byteLength = size !== undefined && size !== null ? Number(size) : data.byteLength - byteOffset;
    return Array.from(new Float32Array(data.slice(byteOffset, byteOffset + byteLength)));
  }
  if (ArrayBuffer.isView(data)) {
    const bpe = data.BYTES_PER_ELEMENT || 4;
    const elemOffset = Number(dataOffset || 0);
    const byteStart = (data.byteOffset || 0) + elemOffset * bpe;
    const byteLength = size !== undefined && size !== null ? Number(size) : data.byteLength - elemOffset * bpe;
    return Array.from(new Float32Array(data.buffer.slice(byteStart, byteStart + byteLength)));
  }
  throw new Error('unsupported writeBuffer data type');
}

function makeRecordingGpu() {
  let texSeq = 0;
  let bufSeq = 0;
  let uploads = [];
  const buffers = [];
  const textures = [];
  const device = {
    createTexture(desc) {
      const tex = { id: texSeq++, desc, label: desc.label ?? '' };
      textures.push(tex);
      return {
        __id: tex.id,
        desc,
        createView() { return {}; },
        destroy() {},
      };
    },
    createBuffer(desc) {
      const entry = { id: bufSeq++, desc, ab: new ArrayBuffer(desc.size), mapped: null };
      buffers.push(entry);
      return {
        __id: entry.id,
        __entry: entry,
        desc,
        getMappedRange() { return entry.ab; },
        unmap() { entry.mapped = new Uint8Array(entry.ab.slice(0)); },
        destroy() {},
      };
    },
    queue: {
      writeTexture(dst, data, layout, size) {
        uploads.push({
          kind: 0,
          target: dst.texture.__id ?? -1,
          a: size.width,
          b: layout.bytesPerRow ?? 0,
          c: size.height,
          offset: layout.offset ?? 0,
          floats: Array.from(new Float32Array(data.buffer ?? data, data.byteOffset ?? 0, (size.width * (size.height ?? 1) * 16) >> 2).slice(0, (size.width * (size.height ?? 1) * 16) / 4)),
        });
      },
      writeBuffer(buffer, offset, data, dataOffset = 0, size) {
        const floats = writeBufferFloats(data, dataOffset, size);
        uploads.push({
          kind: 1,
          target: buffer.__id ?? -1,
          a: Number(offset),
          b: floats.length * 4,
          c: 0,
          offset: Number(dataOffset || 0),
          floats,
        });
      },
    },
  };
  return {
    engine: { _device: device },
    device,
    textures,
    buffers,
    getUploads: () => uploads,
    clearUploads: () => { uploads = []; },
  };
}

function assertAllFinite(value, label) {
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new Error(`non-finite golden value at ${label}: ${value}`);
    return;
  }
  if (Array.isArray(value)) {
    value.forEach((v, i) => assertAllFinite(v, `${label}[${i}]`));
  } else if (value && typeof value === 'object') {
    for (const [k, v] of Object.entries(value)) assertAllFinite(v, `${label}.${k}`);
  }
}

// ── Shared rig building blocks for controller / mixer cases ──────────────────

function buildClip(spec) {
  return {
    name: spec.name ?? '',
    duration: spec.duration,
    ...(spec.startTime !== undefined ? { _startTime: spec.startTime } : {}),
    ...(spec.frameRate !== undefined ? { frameRate: spec.frameRate } : {}),
    samplers: spec.samplers.map((s) => ({
      input: Float32Array.from(s.input),
      output: Float32Array.from(s.output),
      interpolation: s.interpolation,
    })),
    channels: spec.channels.map((c) => ({
      samplerIdx: c.samplerIdx,
      nodeIdx: c.nodeIdx,
      path: c.path,
    })),
  };
}

function buildNodes(specs) {
  return specs.map((n) => ({
    parentIdx: n.parentIdx ?? -1,
    ...(n.matrix ? { _matrix: Float32Array.from(n.matrix) } : {}),
    tx: n.tx ?? 0,
    ty: n.ty ?? 0,
    tz: n.tz ?? 0,
    rx: n.rx ?? 0,
    ry: n.ry ?? 0,
    rz: n.rz ?? 0,
    rw: n.rw ?? 1,
    sx: n.sx ?? 1,
    sy: n.sy ?? 1,
    sz: n.sz ?? 1,
  }));
}

function buildNodeTargets(nodeSpecs, targetNodes) {
  const state = nodeSpecs.map((n) => [
    n.tx ?? 0, n.ty ?? 0, n.tz ?? 0,
    n.rx ?? 0, n.ry ?? 0, n.rz ?? 0, n.rw ?? 1,
    n.sx ?? 1, n.sy ?? 1, n.sz ?? 1,
  ]);
  const targets = nodeSpecs.map((_, i) => {
    if (!targetNodes.includes(i)) return undefined;
    return {
      position: { set(x, y, z) { state[i][0] = x; state[i][1] = y; state[i][2] = z; } },
      rotationQuaternion: { set(x, y, z, w) { state[i][3] = x; state[i][4] = y; state[i][5] = z; state[i][6] = w; } },
      scaling: { set(x, y, z) { state[i][7] = x; state[i][8] = y; state[i][9] = z; } },
    };
  });
  return { targets, state };
}

function buildControllerInputs(input, gpu) {
  const clip = buildClip(input.clip);
  const nodes = buildNodes(input.nodes);
  const skeletons = input.skeletons.map((s, i) => ({
    jointNodes: s.jointNodes,
    boneCount: s.boneCount,
    invMeshWorld: Float32Array.from(s.invMeshWorld),
    inverseBindMatrices: Float32Array.from(s.ibm),
    boneMatrices: s.initialBoneMatrices ? Float32Array.from(s.initialBoneMatrices) : new Float32Array(s.boneCount * 16),
    boneTexture: gpu.device.createTexture({ label: `skelTex${i}` }),
    runtimeSkeleton: { _disposed: !!s.disposed },
  }));
  const morphBindings = input.morphs.map((m) => {
    const buf = gpu.device.createBuffer({ size: 16 + m.targetCount * 4, usage: 0x80 });
    const weights = new Float32Array(m.targetCount);
    if (m.initialWeights) weights.set(Float32Array.from(m.initialWeights).subarray(0, m.targetCount));
    return {
      nodeIdx: m.nodeIdx,
      targetCount: m.targetCount,
      weights,
      weightsBuffer: buf,
      runtimeMorphTargets: { weightsBuffer: buf, _disposed: !!m.disposed },
    };
  });
  const { targets: nodeTargets, state: targetState } = buildNodeTargets(input.nodes, input.targetNodes ?? []);
  const excluded = new Set(input.excluded ?? []);
  const nodeNames = input.nodeNames ?? input.nodes.map((_, i) => `n${i}`);
  return { clip, nodes, skeletons, morphBindings, nodeTargets, excluded, nodeNames, targetState };
}

// ── Resource goldens: createSkeleton / createMorphTargets / setMorphTargetWeights ──

function buildResourceCases(up) {
  const cases = [];

  for (const has8 of [false, true]) {
    const gpu = makeRecordingGpu();
    const joints = [];
    const weights = [];
    const joints1 = [];
    const weights1 = [];
    for (let v = 0; v < 5; v++) {
      joints.push(v % 4, (v + 1) % 4, (v + 2) % 4, (v + 3) % 4);
      weights.push(0.25, 0.25, 0.25, 0.25);
      joints1.push((v + 4) % 8, (v + 5) % 8, (v + 6) % 8, (v + 7) % 8);
      weights1.push(0.1, 0.2, 0.3, 0.4);
    }
    const boneData = new Float32Array((has8 ? 8 : 4) * 16);
    for (let b = 0; b < (has8 ? 8 : 4); b++) {
      for (let c = 0; c < 16; c++) boneData[b * 16 + c] = (b === c % 4 && (c < 4 || b === (c >> 2))) ? 1 + b * 0.25 : b * 0.125 + c * 0.01;
    }
    // Simple non-identity diagonal bone matrices so f32 values are exact and readable.
    boneData.fill(0);
    for (let b = 0; b < (has8 ? 8 : 4); b++) {
      const o = b * 16;
      boneData[o] = 1 + b * 0.5; boneData[o + 5] = 1; boneData[o + 10] = 1; boneData[o + 15] = 1;
      boneData[o + 12] = b * 1.25; boneData[o + 13] = -b * 0.5; boneData[o + 14] = b * 0.75;
    }
    const skel = up.createSkeletonMod.createSkeleton(
      gpu.engine,
      Uint8Array.from(joints),
      Float32Array.from(weights),
      has8 ? 8 : 4,
      boneData,
      has8 ? Uint8Array.from(joints1) : undefined,
      has8 ? Float32Array.from(weights1) : undefined,
    );
    const boneTexWrite = gpu.getUploads().find((u) => u.kind === 0);
    const expected = {
      boneCount: skel.boneCount,
      tex: { width: skel.boneCount * 4, height: 1, format: skel.boneTexture.desc.format, usage: skel.boneTexture.desc.usage },
      boneTexWrite,
      hasJoints1: !!skel.joints1,
      hasWeights1: !!skel.weights1,
      joints: Array.from(skel.joints),
      weights: Array.from(skel.weights),
      joints1: skel.joints1 ? Array.from(skel.joints1) : null,
      weights1: skel.weights1 ? Array.from(skel.weights1) : null,
      boneMatrices: Array.from(skel.boneMatrices),
      bufferSizes: gpu.buffers.map((b) => b.desc.size),
    };
    assertAllFinite(expected, `res-skel${has8 ? 8 : 4}`);
    cases.push({
      id: has8 ? 'resource:skel8' : 'resource:skel4',
      kind: 'resource',
      inputJson: JSON.stringify({
        kind: 'skeleton',
        joints, weights, joints1: has8 ? joints1 : null, weights1: has8 ? weights1 : null,
        boneCount: has8 ? 8 : 4, boneData: Array.from(boneData),
      }),
      expectedJson: JSON.stringify(expected),
    });
  }

  // Morph create + setMorphTargetWeights full / short / non-f32 inputs.
  {
    const gpu = makeRecordingGpu();
    const targets = [];
    for (let t = 0; t < 6; t++) {
      const positions = new Float32Array(4 * 3);
      for (let v = 0; v < 4; v++) {
        positions[v * 3] = (t + 1) * 0.1 + v * 0.25;
        positions[v * 3 + 1] = -t * 0.05 + v * 0.125;
        positions[v * 3 + 2] = v * 0.5;
      }
      const normals = t === 1 || t === 4 ? null : Float32Array.from(Array.from({ length: 12 }, (_, i) => (i % 3 === 2 ? 1 : 0)));
      targets.push({ positions, normals });
    }
    const initialWeights = [0.1, 0.2, 0.3, 0.4, -0.5, 0.6];
    const mt = up.morphMod.createMorphTargets(gpu.engine, targets, 4, initialWeights, ['a', 'b', 'c', 'd', 'e', 'f']);
    const initWeightsArr = Array.from(mt.weights);
    const deltasEntry = gpu.buffers[0];
    const weightsEntry = gpu.buffers[1];
    const deltasFloats = Array.from(new Float32Array(deltasEntry.ab));
    const weightsInitBytes = Array.from(new Uint8Array(weightsEntry.ab));
    gpu.clearUploads();

    const updates = [
      [0.5], // short array clears missing slots to 0
      [0, 1, 0.25, -0.5, 0.125, 0.75],
    ];
    const updateSteps = [];
    for (const w of updates) {
      up.morphMod.setMorphTargetWeights(gpu.engine, mt, Float32Array.from(w));
      updateSteps.push({
        weights: Array.from(mt.weights),
        uploads: gpu.getUploads().map((u) => ({ kind: u.kind, a: u.a, b: u.b, floats: u.floats })),
      });
      gpu.clearUploads();
    }
    const expected = {
      count: mt.count,
      initialWeightsNormalized: initWeightsArr,
      names: mt.names ?? null,
      deltasFloats,
      weightsInitBytes,
      headerBytes: 16,
      deltaBufferSize: deltasEntry.desc.size,
      weightsBufferSize: weightsEntry.desc.size,
      deltasUsage: deltasEntry.desc.usage,
      weightsUsage: weightsEntry.desc.usage,
      updates: updateSteps,
    };
    assertAllFinite(expected, 'resource:morph6');
    cases.push({
      id: 'resource:morph6',
      kind: 'resource',
      inputJson: JSON.stringify({
        kind: 'morph',
        targets: targets.map((t) => ({ positions: Array.from(t.positions), normals: t.normals ? Array.from(t.normals) : null })),
        vertexCount: 4,
        initialWeights,
        names: ['a', 'b', 'c', 'd', 'e', 'f'],
        updates,
      }),
      expectedJson: JSON.stringify(expected),
    });
  }
  return cases;
}

// ── Controller goldens (createAnimationController from skeleton-updater.js) ──

function ctrlCaseSpecs() {
  const quatZ = (a) => [0, 0, Math.sin(a / 2), Math.cos(a / 2)];
  const baseNodes = [
    { parentIdx: -1, tx: 0.5, ty: 0, tz: 0 },
    { parentIdx: 0, tx: 1, ty: 0.25, tz: 0 },
    { parentIdx: 1, tx: 0, ty: 1, tz: 0, sx: 1.2, sy: 1.2, sz: 1.2 },
    { parentIdx: 1, tx: 0.25, ty: 0, tz: -0.5 },
  ];
  const ibm4 = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const ident = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];

  return [
    {
      id: 'controller:trs-hierarchy-excluded',
      input: {
        clip: {
          duration: 2,
          samplers: [
            { input: [0, 1, 2], output: [0, 0, 0, 2, 1, 0, 4, 3, 0], interpolation: 0 },
            { input: [0, 2], output: [...quatZ(0), ...quatZ(1.2)], interpolation: 0 },
            { input: [0, 2], output: [1, 1, 1, 2, 1.5, 0.5], interpolation: 1 },
          ],
          channels: [
            { samplerIdx: 0, nodeIdx: 1, path: 0 },
            { samplerIdx: 1, nodeIdx: 1, path: 1 },
            { samplerIdx: 2, nodeIdx: 3, path: 2 },
          ],
        },
        nodes: baseNodes,
        targetNodes: [0, 1, 3],
        excluded: [1],
        nodeNames: ['Root', 'BoneA', 'BoneB', 'PropNode'],
        skeletons: [],
        morphs: [],
        steps: [
          { deltaMs: 0, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 700, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: false, loop: true, speedRatio: 1, time: 0.25, mask: null },
        ],
      },
    },
    {
      id: 'controller:quat-slerp-thresholds',
      input: {
        clip: {
          duration: 4,
          samplers: [
            {
              input: [0, 1, 2, 3],
              output: [
                ...quatZ(0), ...quatZ(0.05),
                ...[-quatZ(0.4)[0], -quatZ(0.4)[1], -quatZ(0.4)[2], -quatZ(0.4)[3]],
                ...quatZ(2.5),
              ],
              interpolation: 0,
            },
          ],
          channels: [{ samplerIdx: 0, nodeIdx: 0, path: 1 }],
        },
        nodes: [{ parentIdx: -1 }],
        targetNodes: [0],
        excluded: [],
        nodeNames: ['Q'],
        skeletons: [],
        morphs: [],
        steps: [
          { deltaMs: 0, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 600, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 900, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
        ],
      },
    },
    {
      id: 'controller:negative-speed-nonzero-start-loop-clamp',
      input: {
        clip: {
          duration: 1,
          startTime: 0.5,
          samplers: [{ input: [0.5, 1.5], output: [10, 0, 0, 30, 0, 0], interpolation: 0 }],
          channels: [{ samplerIdx: 0, nodeIdx: 0, path: 0 }],
        },
        nodes: [{ parentIdx: -1 }],
        targetNodes: [0],
        excluded: [],
        nodeNames: ['T'],
        skeletons: [],
        morphs: [],
        steps: [
          { deltaMs: 0, playing: true, loop: true, speedRatio: -2, time: 0.6, mask: null },
          { deltaMs: 300, playing: true, loop: true, speedRatio: -2, time: null, mask: null },
          { deltaMs: 900, playing: true, loop: true, speedRatio: -2, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: false, speedRatio: -2, time: 0.4, mask: null },
          { deltaMs: 5000, playing: true, loop: false, speedRatio: 3, time: 0.7, mask: null },
          { deltaMs: 5000, playing: true, loop: false, speedRatio: 3, time: null, mask: null },
        ],
      },
    },
    {
      id: 'controller:skin2-bone-texture-upload',
      input: {
        clip: {
          duration: 2,
          samplers: [
            { input: [0, 2], output: [...quatZ(0), ...quatZ(1.5707963)], interpolation: 0 },
            { input: [0, 2], output: [0, 0, 0, 1, 0.5, 0], interpolation: 0 },
          ],
          channels: [
            { samplerIdx: 0, nodeIdx: 2, path: 1 },
            { samplerIdx: 1, nodeIdx: 1, path: 0 },
          ],
        },
        nodes: [
          { parentIdx: -1, tx: 2, ty: 0, tz: 0 },
          { parentIdx: 0, tx: 1, ty: 0, tz: 0 },
          { parentIdx: 1, tx: 0, ty: 1, tz: 0 },
          { parentIdx: -1, tx: -0.5, ty: 0.2, tz: 0 }, // unrelated branch excluded by clip filter
        ],
        targetNodes: [],
        excluded: [1, 2],
        nodeNames: ['Rig', 'J0', 'J1', 'Other'],
        skeletons: [
          { jointNodes: [1, 2], boneCount: 2, invMeshWorld: Float32Array.from(ibm4).reverse ? ibm4 : ibm4, ibm: ibm4, initialBoneMatrices: ident.concat(ident) },
          { jointNodes: [3], boneCount: 1, invMeshWorld: ident, ibm: ident, initialBoneMatrices: ident }, // unrelated skeleton must stay untouched
        ],
        morphs: [],
        steps: [
          { deltaMs: 0, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
        ],
      },
    },
    {
      id: 'controller:morph-cubic-5targets-and-disposed-guard',
      input: {
        clip: {
          duration: 1,
          samplers: [
            {
              input: [0, 1],
              output: [
                // k0: inT, value(5), outT ; k1: inT, value(5), outT
                0, 0, 0, 0, 0, 0, 0.1, 0.2, 0.3, 0.4, 0.5, 0, 0, 0, 0, 0,
                0, 0, 0, 0, 0, 0.6, 0.7, 0.8, 0.9, 1.0, 0, 0, 0, 0, 0,
              ],
              interpolation: 2,
            },
          ],
          channels: [{ samplerIdx: 0, nodeIdx: 1, path: 3 }],
        },
        nodes: [{ parentIdx: -1 }, { parentIdx: 0 }],
        targetNodes: [],
        excluded: [1],
        nodeNames: ['Root', 'M'],
        skeletons: [],
        morphs: [
          { nodeIdx: 1, targetCount: 5, initialWeights: [0.1, 0, 0, 0, 0] },
          { nodeIdx: 1, targetCount: 5, initialWeights: [0, 0, 0, 0, 0], disposed: true },
        ],
        steps: [
          { deltaMs: 0, playing: true, loop: true, speedRatio: 1, time: 0.25, mask: null },
          { deltaMs: 250, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: null },
        ],
      },
    },
    {
      id: 'controller:mask-include-exclude-cache-and-disabled',
      input: {
        clip: {
          duration: 2,
          samplers: [{ input: [0, 2], output: [0, 0, 0, 10, 20, 0], interpolation: 0 }],
          channels: [
            { samplerIdx: 0, nodeIdx: 0, path: 0 },
            { samplerIdx: 0, nodeIdx: 1, path: 0 },
          ],
        },
        nodes: [{ parentIdx: -1, tx: 1 }, { parentIdx: 0, tx: 2 }],
        targetNodes: [0, 1],
        excluded: [],
        nodeNames: ['A', 'B'],
        skeletons: [],
        morphs: [],
        steps: [
          { deltaMs: 1000, playing: true, loop: true, speedRatio: 1, time: null, mask: { names: ['B'], mode: 0, disabled: false } },
          { deltaMs: 500, playing: true, loop: true, speedRatio: 1, time: null, mask: { names: ['A'], mode: 1, disabled: false } },
          { deltaMs: 250, playing: true, loop: true, speedRatio: 1, time: null, mask: { names: ['B'], mode: 1, disabled: true } },
        ],
      },
    },
  ];
}

function runControllerCase(up, spec) {
  const gpu = makeRecordingGpu();
  const ctx = buildControllerInputs(spec.input, gpu);
  const ctrl = up.updater.createAnimationController(
    ctx.clip,
    ctx.nodes,
    ctx.skeletons,
    ctx.morphBindings,
    ctx.nodeTargets,
    ctx.excluded,
    undefined,
    ctx.nodeNames,
  );
  const stepsOut = [];
  let lastMaskObj = null;
  for (const step of spec.input.steps) {
    ctrl.playing = step.playing;
    ctrl.loop = step.loop;
    ctrl.speedRatio = step.speedRatio;
    if (step.time !== null && step.time !== undefined) ctrl.time = step.time;
    if (step.mask) {
      const m = up.maskMod.createAnimationGroupMask(step.mask.names, step.mask.mode);
      m.disabled = !!step.mask.disabled;
      lastMaskObj = m;
      ctrl._setMask(lastMaskObj);
    } else if (lastMaskObj !== null || step.clearMask) {
      lastMaskObj = null;
      ctrl._setMask(null);
    }
    gpu.clearUploads();
    ctrl.tick(step.deltaMs, gpu.engine);
    stepsOut.push({
      time: ctrl.time,
      targets: ctx.targetState.map((row) => row.slice()),
      bones: ctx.skeletons.map((s) => Array.from(s.boneMatrices)),
      morphs: ctx.morphBindings.map((m) => Array.from(m.weights)),
      texUploads: gpu.getUploads().filter((u) => u.kind === 0).map((u) => ({ a: u.a, b: u.b, c: u.c, floats: u.floats })),
      bufUploads: gpu.getUploads().filter((u) => u.kind === 1).map((u) => ({ a: u.a, b: u.b, floats: u.floats })),
    });
  }
  const expected = { steps: stepsOut };
  assertAllFinite(expected, spec.id);
  return { id: spec.id, kind: 'controller', inputJson: JSON.stringify(spec.input), expectedJson: JSON.stringify(expected) };
}

// ── glTF weighted mixer / fade / crossfade / additive / mask goldens ─────────

function mixerCaseSpecs() {
  const quatZ = (a) => [0, 0, Math.sin(a / 2), Math.cos(a / 2)];
  const baseNodes = [
    { parentIdx: -1, tx: 0, ty: 0, tz: 0 },
    { parentIdx: 0, tx: 1, ty: 0, tz: 0 },
    { parentIdx: 1, tx: 0, ty: 0.5, tz: 0 },
  ];
  const ident = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const clipA = {
    name: 'MoveA',
    duration: 2,
    samplers: [
      { input: [0, 2], output: [0, 0, 0, 4, 0, 0], interpolation: 0 },
      { input: [0, 2], output: [...quatZ(0), ...quatZ(1.2)], interpolation: 0 },
      { input: [0, 2], output: [1, 1, 1, 1.5, 2, 1.25], interpolation: 0 },
    ],
    channels: [
      { samplerIdx: 0, nodeIdx: 1, path: 0 },
      { samplerIdx: 1, nodeIdx: 1, path: 1 },
      { samplerIdx: 2, nodeIdx: 1, path: 2 },
    ],
  };
  const clipB = {
    name: 'MoveB',
    duration: 2,
    samplers: [
      { input: [0, 2], output: [0, 0, 0, 0, 6, 2], interpolation: 0 },
      { input: [0, 2], output: [...quatZ(0), ...quatZ(-1.0)], interpolation: 0 },
    ],
    channels: [
      { samplerIdx: 0, nodeIdx: 1, path: 0 },
      { samplerIdx: 1, nodeIdx: 1, path: 1 },
    ],
  };
  const skelSpec = [{ jointNodes: [1, 2], boneCount: 2, invMeshWorld: ident, ibm: ident.concat(ident), initialBoneMatrices: ident.concat(ident) }];
  const common = { nodes: baseNodes, targetNodes: [], excluded: [1, 2], nodeNames: ['Root', 'J1', 'J2'], skeletons: skelSpec, morphs: [] };

  return [
    {
      id: 'mixer:partial-weight-sum-and-slerp-remainder',
      input: {
        ...common,
        clips: [clipA, clipB],
        enableBlending: true,
        steps: [
          { deltaMs: 500, weights: [[0, 0.25], [1, 0.5]] },
          { deltaMs: 500, weights: [[0, 0.25], [1, 0.75]] },
          { deltaMs: 250, weights: [[0, 0], [1, 1]] },
          { deltaMs: 300, weights: [[0, 1], [1, 1]] }, // both weight 1 -> keys empty -> tick core!
        ],
      },
    },
    {
      id: 'mixer:fade-crossfade-order-and-weights',
      input: {
        ...common,
        clips: [clipA, clipB],
        enableBlending: true,
        steps: [
          { deltaMs: 0, weights: [[0, 0.8], [1, 0.2]] },
          { deltaMs: 250, fades: [{ group: 0, to: 0, from: 0.8, durationMs: 1000 }] },
          { deltaMs: 500, crossFade: { from: 1, to: 0, durationMs: 1000, toWeight: 0.75 } },
          { deltaMs: 250 },
          { deltaMs: 500 },
          { deltaMs: 1000 }, // finishes fades -> exact toWeight endpoint
        ],
      },
    },
    {
      id: 'mixer:additive-reference-frame-and-time',
      input: {
        ...common,
        clips: [clipA, clipB],
        enableBlending: true,
        additive: [
          { group: 1, referenceFrame: 0 },
          { group: 0, referenceTime: 0.25 },
        ],
        steps: [
          { deltaMs: 0, weights: [[0, 0.5], [1, 0.6]], loop: [[0, false], [1, false]] },
          { deltaMs: 400, weights: [[0, 0.75], [1, 0.5]] },
          { deltaMs: 600 },
        ],
      },
    },
    {
      id: 'mixer:mask-mixed-with-unblended-and-fixed-delta',
      input: {
        ...common,
        clips: [clipA, clipB],
        enableBlending: true,
        fixedDeltaMs: 250,
        steps: [
          { deltaMs: 999, weights: [[0, 0.5], [1, 0.5]], masks: [[0, { names: ['J2'], mode: 1, disabled: false }]] },
          { deltaMs: 999, masks: [[0, { names: ['J1'], mode: 0, disabled: false }]] }, // Include J1 excludes J2 rotation
          { deltaMs: -50 }, // negative delta ignored
          { deltaMs: 0, skipDelta: 'nan' }, // non-finite ignored
        ],
      },
    },
    {
      id: 'mixer:seek-play-pause-stop-and-unrelated-skeleton',
      input: {
        ...common,
        clips: [clipA, clipB],
        enableBlending: true,
        extraSkeleton: true,
        steps: [
          { deltaMs: 100, weights: [[0, 0.6], [1, 0.4]] },
          { deltaMs: 0, actions: [{ type: 'seek', group: 0, frame: 60 }] },
          { deltaMs: 200, actions: [{ type: 'pause', group: 1 }] },
          { deltaMs: 100, actions: [{ type: 'play', group: 1 }] },
          { deltaMs: 50, actions: [{ type: 'stop', group: 0 }] },
          { deltaMs: 50 },
        ],
      },
    },
  ];
}

function runMixerCase(up, spec) {
  const gpu = makeRecordingGpu();
  const input = JSON.parse(JSON.stringify(spec.input));
  const skelsSpec = input.skeletons.slice();
  if (input.extraSkeleton) {
    skelsSpec.push({ jointNodes: [0], boneCount: 1, invMeshWorld: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], ibm: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], initialBoneMatrices: [2, 0, 0, 0, 0, 2, 0, 0, 0, 0, 2, 0, 5, 0, 0, 1] });
  }
  // extra skeleton has node index 0 which is joint of second skeleton — check clip filter:
  // node 0 is parent of joint 1 so clip channels on node 1 match joint 0 (ancestor? clip_uses_skeleton checks joint->parent chain:
  // channel on node 1 -> joint 1 in skel1, joint 0 in extra skel is NOT ancestor of node 1, so extra skeleton not used — good!).
  const clips = input.clips.map((c) => buildClip(c));
  const nodes = buildNodes(input.nodes);
  const skeletons = skelsSpec.map((s, i) => ({
    jointNodes: s.jointNodes,
    boneCount: s.boneCount,
    invMeshWorld: Float32Array.from(s.invMeshWorld),
    inverseBindMatrices: Float32Array.from(s.ibm),
    boneMatrices: new Float32Array(s.initialBoneMatrices),
    boneTexture: gpu.device.createTexture({ label: `mixBoneTex${i}` }),
    runtimeSkeleton: { _disposed: false },
  }));
  const morphBindings = [];
  const { targets: nodeTargets, state: targetState } = buildNodeTargets(input.nodes, input.targetNodes ?? []);
  const excluded = new Set(input.excluded ?? []);
  const nodeNames = input.nodeNames ?? input.nodes.map((_, i) => `n${i}`);
  const animData = { clips, nodes, skeletons, morphBindings, nodeTargets, excludedNodeIndices: excluded, nodeNames, boneOverrides: undefined };
  const groups = up.groupMod.createAnimationGroups(animData);
  const manager = up.managerMod.createAnimationManager({ engine: gpu.engine, fixedDeltaMs: input.fixedDeltaMs ?? 0 });
  up.groupTask.addAnimationGroups(manager, groups);
  if (input.enableBlending) up.gltfMixer.enableAnimationBlending(manager);
  for (const a of input.additive ?? []) {
    up.gltfMixer.setAnimationAdditive(groups[a.group], a.referenceTime !== undefined ? { referenceTime: a.referenceTime } : { referenceFrame: a.referenceFrame });
  }
  const stepsOut = [];
  for (const step of input.steps) {
    for (const a of step.actions ?? []) {
      if (a.type === 'play') up.groupMod.playAnimation(groups[a.group]);
      else if (a.type === 'pause') up.groupMod.pauseAnimation(groups[a.group]);
      else if (a.type === 'stop') up.groupMod.stopAnimation(groups[a.group]);
      else if (a.type === 'seek') up.groupMod.goToFrame(groups[a.group], a.frame, gpu.engine);
    }
    for (const [gi, w] of step.weights ?? []) up.weightMod.setAnimationWeight(groups[gi], w);
    for (const f of step.fades ?? []) {
      const opts = { to: f.to, durationMs: f.durationMs };
      if (f.from !== undefined) opts.from = f.from;
      up.fadeMod.fadeAnimationWeight(manager, groups[f.group], opts);
    }
    if (step.crossFade) {
      const opts = { durationMs: step.crossFade.durationMs };
      if (step.crossFade.toWeight !== undefined) opts.toWeight = step.crossFade.toWeight;
      up.fadeMod.crossFadeAnimationGroups(manager, groups[step.crossFade.from], groups[step.crossFade.to], opts);
    }
    for (const [gi, m] of step.masks ?? []) {
      groups[gi].mask = m ? up.maskMod.createAnimationGroupMask(m.names, m.mode) : undefined;
      if (m && groups[gi].mask) groups[gi].mask.disabled = !!m.disabled;
    }
    for (const [gi, lp] of step.loop ?? []) groups[gi].loopAnimation = lp;
    const dt = step.skipDelta === 'nan' ? Number.NaN : step.deltaMs;
    up.managerMod.updateAnimationManager(manager, dt);
    stepsOut.push({
      groups: groups.map((g) => [
        g.isPlaying ? 1 : 0, g._stopped ? 1 : 0, g.weight, g.currentTime, g.loopAnimation ? 1 : 0, g.speedRatio,
      ]),
      // S8 spec deliberately preserves skeletons not used by participating
      // non-stopped clips; upstream resets them (DIV-191). Keep those extra
      // skeletons out of this golden's asserted weighted-upload set.
      bones: (input.extraSkeleton ? skeletons.slice(0, 1) : skeletons).map((s) => Array.from(s.boneMatrices)),
      targets: targetState.map((row) => row.slice()),
    });
  }
  const expected = { steps: stepsOut };
  assertAllFinite(expected, spec.id);
  return { id: spec.id, kind: 'mixer', inputJson: JSON.stringify({ ...input, steps: input.steps }), expectedJson: JSON.stringify(expected) };
}

// ── Property group + property weighted mixer goldens ─────────────────────────

function easingByName(easing, name) {
  if (!name) return undefined;
  const map = {
    quadratic: easing.quadraticEase,
    sine: easing.sineEase,
    back: (g) => easing.backEase(g, 1.5),
  };
  return map[name] ?? undefined;
}

function buildPropTargetFromJson(targetObj) {
  return JSON.parse(JSON.stringify(targetObj));
}

function readLeafValues(target, leafPaths) {
  return leafPaths.map((p) => {
    const parts = p.split('.');
    let cur = target;
    for (const part of parts) cur = cur[part];
    return Number(cur);
  });
}

function propCaseSpecs() {
  return [
    {
      id: 'property:playrange-loop-nonloop-speed',
      input: {
        target: { x: 0, y: 0 },
        pathMap: [
          { path: 'x', stride: 1, ownerId: 1, mixProperty: 'x', leafStart: 0, leafCount: 1 },
          { path: 'y', stride: 1, ownerId: 1, mixProperty: 'y', leafStart: 1, leafCount: 1 },
        ],
        leafPaths: ['x', 'y'],
        tracks: [
          { path: 'x', keys: [{ time: 0, value: 0 }, { time: 0.5, value: 10 }, { time: 1, value: 20 }, { time: 2, value: 40 }], interpolation: 'linear' },
          { path: 'y', keys: [{ frame: 0, value: 5 }, { frame: 120, value: 25 }], frameRate: 60, interpolation: 'step' },
        ],
        groupOptions: { fromTime: 0.25, toTime: 1.0, loop: false, speedRatio: 2 },
        enableBlending: false,
        steps: [
          { deltaMs: 0 },
          { deltaMs: 100 },
          { deltaMs: 200 },
          { deltaMs: 500 }, // reaches toTime -> stops (non-loop positive speed)
          { deltaMs: 100 }, // stopped -> no further write
        ],
      },
    },
    {
      id: 'property:negative-speed-no-auto-stop',
      input: {
        target: { x: 0 },
        pathMap: [{ path: 'x', stride: 1, ownerId: 1, mixProperty: 'x', leafStart: 0, leafCount: 1 }],
        leafPaths: ['x'],
        tracks: [{ path: 'x', keys: [{ time: 0, value: 0 }, { time: 2, value: 20 }] }],
        groupOptions: { fromTime: 0.5, toTime: 1.5, loop: false, speedRatio: -1 },
        enableBlending: false,
        steps: [{ deltaMs: 100 }, { deltaMs: 2000 }, { deltaMs: 1000 }],
      },
    },
    {
      id: 'property:easing-step-threshold-and-seek-domain',
      input: {
        target: { q: { x: 0, y: 0, z: 0, w: 1 } },
        pathMap: [{ path: 'q', stride: 4, ownerId: 1, mixProperty: 'q', leafStart: 0, leafCount: 4 }],
        leafPaths: ['q.x', 'q.y', 'q.z', 'q.w'],
        tracks: [{
          path: 'q',
          quaternion: true,
          easing: 'quadratic',
          keys: [
            { time: 0, value: [0, 0, 0, 1] },
            { time: 1, value: [0, 0.7071067811865476, 0, 0.7071067811865476] },
            { time: 2, value: [0, -0.7071067811865476, 0, 0.7071067811865476] },
          ],
        }],
        groupOptions: { loop: true, speedRatio: 1 },
        enableBlending: false,
        steps: [
          { deltaMs: 0 },
          { deltaMs: 250 },
          { deltaMs: 500 },
          { deltaMs: 500, actions: [{ type: 'seek', frame: 90 }] }, // frame 90 = 1.5s full clip domain
          { deltaMs: 100 },
        ],
      },
    },
    {
      id: 'property:weighted-sum-no-rest-fill-quaternion-sign-align',
      input: {
        target: { x: 0, q: { x: 0, y: 0, z: 0, w: 1 }, free: 3 },
        pathMap: [
          { path: 'x', stride: 1, ownerId: 1, mixProperty: 'x', leafStart: 0, leafCount: 1 },
          { path: 'q', stride: 4, ownerId: 1, mixProperty: 'q', leafStart: 1, leafCount: 4 },
          { path: 'free', stride: 1, ownerId: 1, mixProperty: 'free', leafStart: 5, leafCount: 1 },
        ],
        leafPaths: ['x', 'q.x', 'q.y', 'q.z', 'q.w', 'free'],
        tracks: [
          { path: 'x', keys: [{ time: 0, value: 0 }, { time: 2, value: 10 }] },
          { path: 'q', quaternion: true, keys: [{ time: 0, value: [0, 0, 0, 1] }, { time: 2, value: [0, 0, 0.70710678, 0.70710678] }] },
          { path: 'free', keys: [{ time: 0, value: 3 }, { time: 2, value: 5 }] },
        ],
        groupOptions: { loop: true, speedRatio: 1 },
        enableBlending: true,
        steps: [
          { deltaMs: 500, weights: [[0, 0.25], [1, 0.75]] }, // group 2 stays weight 1 -> direct write for free (last tick wins)
          { deltaMs: 500, weights: [[1, 0.5]] }, // weights sum 0.75 (<1): no rest fill
          { deltaMs: 250, weights: [[0, 0], [1, 1]] },
          { deltaMs: 250, weights: [[1, 0]] }, // zero weight group contests, writes nothing for its tracks
        ],
      },
    },
    {
      id: 'property:contested-buckets-direct-path-mask-and-pause',
      input: {
        target: { x: 0, nested: { v: 0 } },
        pathMap: [
          { path: 'x', stride: 1, ownerId: 1, mixProperty: 'x', leafStart: 0, leafCount: 1 },
          { path: 'nested.v', stride: 1, ownerId: 2, mixProperty: 'v', leafStart: 1, leafCount: 1 },
        ],
        leafPaths: ['x', 'nested.v'],
        tracks: [
          { path: 'x', keys: [{ time: 0, value: 0 }, { time: 1, value: 10 }] },
          { path: 'nested.v', keys: [{ time: 0, value: 5 }, { time: 1, value: 15 }] },
        ],
        groupOptions: { loop: false, fromTime: 0, toTime: 1 },
        enableBlending: true,
        steps: [
          { deltaMs: 400, weights: [[0, 0.5]] }, // g1 weight 0.5 (contests x), g0 weight 1 -> mix_group true, x contested, nested direct
          { deltaMs: 0, masks: [[1, { names: ['ignored'], mode: 0, disabled: false }]] }, // Include mask excludes property track ('' not in names)
          { deltaMs: 100, masks: [[1, { names: ['ignored'], mode: 0, disabled: true }]] }, // disabled mask unmasks
          { deltaMs: 100, pause: [0, 1] }, // pause both -> mixer still writes at currentTime
          { deltaMs: 200 },
        ],
      },
    },
  ];
}

function runPropertyCase(up, spec) {
  const target = buildPropTargetFromJson(spec.input.target);
  const easing = (name) => easingByName(up.easing, name);
  const tracks = spec.input.tracks.map((t) => {
    const o = { path: t.path, keys: t.keys.map((k) => ({ ...k })) };
    if (t.interpolation) o.interpolation = t.interpolation;
    if (t.frameRate !== undefined) o.frameRate = t.frameRate;
    if (t.quaternion !== undefined) o.quaternion = t.quaternion;
    if (t.easing) o.easing = easing(t.easing);
    return o;
  });
  const clip = up.propMod.createPropertyAnimationClip('pclip', tracks, { frameRate: spec.input.frameRate ?? 60 });
  const makeManager = () => up.managerMod.createAnimationManager({});
  const manager = makeManager();
  if (spec.input.enableBlending) up.pointerMixer.enablePropertyAnimationBlending(manager);
  const g0 = up.propMod.createPropertyAnimationGroup(manager, target, clip, spec.input.groupOptions);
  // For multi-group tests, create more groups sharing the same clip:
  const extraCount = spec.id.includes('weighted-sum') ? 1 : spec.id.includes('contested-buckets') ? 1 : 0;
  const groups = [g0];
  for (let i = 0; i < extraCount; i++) {
    groups.push(up.propMod.createPropertyAnimationGroup(manager, target, clip, spec.input.groupOptions));
  }
  const stepsOut = [];
  for (const step of spec.input.steps) {
    for (const gi of step.pause ?? []) up.groupMod.pauseAnimation(groups[gi]);
    for (const [gi, w] of step.weights ?? []) up.weightMod.setAnimationWeight(groups[gi], w);
    for (const [gi, m] of step.masks ?? []) {
      if (m) {
        groups[gi].mask = up.maskMod.createAnimationGroupMask(m.names, m.mode);
        groups[gi].mask.disabled = !!m.disabled;
      } else {
        groups[gi].mask = undefined;
      }
    }
    for (const a of step.actions ?? []) {
      if (a.type === 'seek') {
        // Upstream goToFrame on property group: sets currentTime = frame / frameRate, pauses, runs _evaluate over full clip domain.
        up.groupMod.goToFrame(groups[a.group ?? 0], a.frame, undefined);
      }
    }
    up.managerMod.updateAnimationManager(manager, step.deltaMs);
    stepsOut.push({
      groups: groups.map((g) => [g.isPlaying ? 1 : 0, g._stopped ? 1 : 0, g.weight, g.currentTime]),
      values: readLeafValues(target, spec.input.leafPaths),
    });
  }
  const expected = { steps: stepsOut };
  assertAllFinite(expected, spec.id);
  return { id: spec.id, kind: 'property', inputJson: JSON.stringify(spec.input), expectedJson: JSON.stringify(expected) };
}

// ── Curve inspection / evaluation / editing goldens ──────────────────────────

function summarizeTracks(tracks) {
  return tracks.map((t) => ({
    source: t.source,
    interpolation: t.interpolation,
    componentCount: t.componentCount,
    quaternion: t.quaternion,
    sharedSampler: t.sharedSampler,
    keys: t.keys.map((k) => {
      const base = { time: k.time, value: Array.from(k.value) };
      if (k.inTangent) { base.inTangent = Array.from(k.inTangent); base.outTangent = Array.from(k.outTangent); }
      return base;
    }),
  }));
}

function curveCaseSpecs() {
  const baseGltf = {
    name: 'cg',
    duration: 2,
    startTime: 0.25,
    samplers: [
      { input: [0.25, 1.25, 2.25], output: [0, 0, 0, 1, 2, 3, 4, 6, 8], interpolation: 0 },
      {
        input: [0.25, 2.25],
        output: [
          0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0,
          0, 0.5, 0.8660254, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        ],
        interpolation: 2,
      },
    ],
    channels: [
      { samplerIdx: 0, nodeIdx: 0, path: 0 },
      { samplerIdx: 0, nodeIdx: 1, path: 0 },
      { samplerIdx: 1, nodeIdx: 2, path: 1 },
    ],
  };
  return [
    {
      id: 'curve:gltf-detach-evaluate-edit-shared-sampler',
      input: {
        kind: 'gltf',
        clip: baseGltf,
        nodes: [{ parentIdx: -1 }, { parentIdx: -1 }, { parentIdx: -1 }],
        ops: [
          { op: 'tracks' },
          { op: 'eval', track: 0, times: [0, 0.25, 0.75, 1.25, 2.25, 3] },
          { op: 'eval', track: 2, times: [0, 0.5, 1.25, 2.0] },
          { op: 'set', track: 0, keys: [{ time: 0.25, value: [5, 0, 0] }, { time: 1.25, value: [7, 2, 0] }, { time: 2.25, value: [9, 4, 0] }] },
          { op: 'eval', track: 0, times: [0.25, 0.75, 1.25, 2.25] },
          { op: 'eval', track: 1, times: [0.25, 0.75, 1.25, 2.25] }, // shared sampler updated track 1 too
          { op: 'set', track: 2, keys: [
            { time: 0.25, inTangent: [0, 0, 0, 0], value: [0, 0, 0, 1], outTangent: [0, 0, 0.2, 0] },
            { time: 2.25, inTangent: [0, 0, 0.1, 0], value: [0, 1, 0, 0], outTangent: [0, 0, 0, 0] },
          ] },
          { op: 'eval', track: 2, times: [0.25, 1.0, 2.25] },
          { op: 'badSet', track: 0, keys: [{ time: -0.5, value: [1, 2, 3] }] },
          { op: 'badSet', track: 0, keys: [{ time: 1.0, value: [1, 2, 3] }, { time: 0.5, value: [2, 3, 4] }] },
          { op: 'badSet', track: 0, keys: [{ time: 0.25, value: [1, 2, 3], inTangent: [0, 0, 0], outTangent: [0, 0, 0] }] },
          { op: 'badSet', track: 2, keys: [{ time: 0.25, value: [0, 0, 0, 1] }] },
          { op: 'badSet', track: 5, keys: [{ time: 0.25, value: [1, 2, 3] }] },
          { op: 'tracks' },
        ],
      },
    },
    {
      id: 'curve:property-eased-detach-flag',
      input: {
        kind: 'property',
        tracks: [
          { path: 'x', keys: [{ time: 0, value: 0 }, { time: 2, value: 10 }, { time: 4, value: 0 }], easing: 'back' },
          { path: 'y', keys: [{ time: 0, value: 5 }, { time: 4, value: 15 }], interpolation: 'step' },
        ],
        ops: [
          { op: 'tracks' },
          { op: 'eval', track: 0, times: [0, 0.5, 1, 1.5, 2, 3, 4] },
          { op: 'eval', track: 1, times: [0, 1, 2, 3.999, 4] },
          { op: 'set', track: 0, keys: [{ time: 0, value: [2] }, { time: 2, value: [8] }, { time: 4, value: [20] }], detachPropertyTrack: true },
          { op: 'eval', track: 0, times: [0, 1, 2, 3, 4] },
          { op: 'set', track: 1, keys: [{ time: 0, value: [1] }, { time: 4, value: [9] }] }, // non-detach edit affects runtime track 1
          { op: 'eval', track: 1, times: [0, 1, 3.5, 4] },
          { op: 'badSet', track: 0, keys: [] },
          { op: 'badSet', track: 0, keys: [{ time: 0, value: [1] }, { time: 0, value: [2] }] },
          { op: 'badSet', track: 0, keys: [{ time: 5, value: [1] }] },
          { op: 'badSet', track: 0, keys: [{ time: 0, value: [1, 2] }] },
          { op: 'badSet', track: -1, keys: [{ time: 0, value: [1] }] },
          { op: 'tracks' },
        ],
      },
    },
  ];
}

function runCurveCase(up, spec) {
  const input = spec.input;
  let group;
  if (input.kind === 'gltf') {
    const clip = buildClip(input.clip);
    const nodes = buildNodes(input.nodes);
    const animData = { clips: [clip], nodes, skeletons: [], morphBindings: [], nodeTargets: [], excludedNodeIndices: new Set(), nodeNames: ['a', 'b', 'c'], boneOverrides: undefined };
    group = up.groupMod.createAnimationGroups(animData)[0];
  } else {
    const tracks = input.tracks.map((t) => {
      const o = { path: t.path, keys: t.keys };
      if (t.interpolation) o.interpolation = t.interpolation;
      if (t.easing) o.easing = easingByName(up.easing, t.easing);
      return o;
    });
    const clip = up.propMod.createPropertyAnimationClip('pc', tracks, {});
    const manager = up.managerMod.createAnimationManager({});
    group = up.propMod.createPropertyAnimationGroup(manager, { x: 0, y: 0 }, clip, {});
  }
  const expectedOps = [];
  for (const op of input.ops) {
    if (op.op === 'tracks') {
      expectedOps.push({ tracks: summarizeTracks(up.curveMod.getAnimationGroupTracks(group)) });
    } else if (op.op === 'eval') {
      expectedOps.push({ values: op.times.map((t) => up.curveMod.evaluateAnimationTrack(group, op.track, t)) });
    } else if (op.op === 'set') {
      const opts = op.detachPropertyTrack !== undefined ? { detachPropertyTrack: op.detachPropertyTrack } : undefined;
      up.curveMod.setAnimationTrackKeys(group, op.track, op.keys, opts);
      expectedOps.push({ ok: true });
    } else if (op.op === 'badSet') {
      const before = JSON.stringify(summarizeTracks(up.curveMod.getAnimationGroupTracks(group)));
      let threw = false;
      try {
        up.curveMod.setAnimationTrackKeys(group, op.track, op.keys, op.detachPropertyTrack !== undefined ? { detachPropertyTrack: op.detachPropertyTrack } : undefined);
      } catch {
        threw = true;
      }
      if (!threw) throw new Error(`${spec.id}: expected bad edit to throw`);
      const after = JSON.stringify(summarizeTracks(up.curveMod.getAnimationGroupTracks(group)));
      if (before !== after) throw new Error(`${spec.id}: failed edit mutated sampler non-atomically`);
      expectedOps.push({ threw: true, unchanged: true });
    } else {
      throw new Error('unknown curve op ' + op.op);
    }
  }
  const expected = { ops: expectedOps };
  assertAllFinite(expected, spec.id);
  return { id: spec.id, kind: 'curve', inputJson: JSON.stringify(input), expectedJson: JSON.stringify(expected) };
}

// ── Sampler cases (expanded) ─────────────────────────────────────────────────

function buildSamplerCases(easing, evaluate) {
  const quatZ = (a) => [0, 0, Math.sin(a / 2), Math.cos(a / 2)];
  const linear = { input: [0, 1, 2], output: [0, 0, 0, 10, 20, 30, 40, 50, 60], interpolation: 0 };
  const step = { ...linear, interpolation: 1 };
  const cubic = {
    input: [0, 1],
    output: [0, 0, 0, 0, 0, 0, 1, 2, 3, 0, 0, 0, 5, 5, 5, 0, 0, 0],
    interpolation: 2,
  };
  const quat = { input: [0, 1], output: [0, 0, 0, 1, 0, 0.70710677, 0, 0.70710677], interpolation: 0 };
  const propStep = { input: [0, 1], output: [0, 10], interpolation: 1 };
  const propLinear = { input: [0, 1], output: [0, 10], interpolation: 0 };
  const propQuat = { input: [0, 1], output: [0, 0, 0, 1, ...quatZ(2.2)], interpolation: 0 };
  const singleKey = { input: [0.5], output: [7, 8, 9], interpolation: 0 };
  const singleCubic = { input: [0.5], output: [99, 99, 99, 1, 2, 3, 0, 0, 0], interpolation: 2 };
  const emptySampler = { input: [], output: [], interpolation: 0 };
  const nonZeroDomain = { input: [0.25, 1.25], output: [5, 5, 5, 25, 15, 5], interpolation: 0 };
  const antipodal = { input: [0, 1], output: [...quatZ(0.4), ...quatZ(0.4).map((v, i) => (i === 3 ? -v : -v))], interpolation: 0 };
  const cubicQuat = { input: [0, 2], output: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ...quatZ(0), 0, 0, 0, 0, 0, ...quatZ(1.5), 0, 0, 0, 0], interpolation: 2 };

  const rows = [
    ['sampler:linear:0.5', linear, 0.5, 3, false, false, null],
    ['sampler:linear:clamp', linear, 99, 3, false, false, null],
    ['sampler:step:1.0', step, 1.0, 3, false, false, null],
    ['sampler:cubic:0.5', cubic, 0.5, 3, false, false, null],
    ['sampler:quat:0.5', quat, 0.5, 4, true, false, null],
    ['sampler:property:step:1.0', propStep, 1.0, 1, false, true, null],
    ['sampler:property:eased:0.5', propLinear, 0.5, 1, false, true, easing.quadraticEase],
    ['sampler:step:0.5-before', step, 0.5, 3, false, false, null],
    ['sampler:step:2.0-end', step, 2.0, 3, false, false, null],
    ['sampler:step:negative', step, -3, 3, false, false, null],
    ['sampler:cubic:start', cubic, 0, 3, false, false, null],
    ['sampler:cubic:end', cubic, 1, 3, false, false, null],
    ['sampler:cubic:negative', cubic, -0.5, 3, false, false, null],
    ['sampler:quat:antipodal:0.3', antipodal, 0.3, 4, true, false, null],
    ['sampler:quat:antipodal:0.9', antipodal, 0.9, 4, true, false, null],
    ['sampler:cubic-quat:0.75', cubicQuat, 0.75, 4, true, false, null],
    ['sampler:single-key', singleKey, 0.5, 3, false, false, null],
    ['sampler:single-cubic-offset', singleCubic, 0.5, 3, false, false, null],
    ['sampler:empty-keeps-dst', emptySampler, 0.5, 3, false, false, null],
    ['sampler:nonzero-domain:0.75', nonZeroDomain, 0.75, 3, false, false, null],
    ['sampler:nonzero-domain:exact-next-key', nonZeroDomain, 1.25, 3, false, false, null],
    ['sampler:property:exact-last', propLinear, 1.0, 1, false, true, null],
    ['sampler:property:negative-clamp', propLinear, -0.25, 1, false, true, easing.quadraticEase],
    ['sampler:property:f32-boundary', propLinear, 0.100000001, 1, false, true, null],
    ['sampler:property:quat-near-0.999999', propQuat, 0.001, 4, true, true, null],
    ['sampler:property:quat-slerp', propQuat, 0.5, 4, true, true, null],
  ];
  return rows.map(([id, sampler, t, stride, isQuat, property, easingFn]) => {
    const out = new Float32Array(stride);
    if (property) evaluate.evaluatePropertySampler(sampler, t, stride, isQuat, easingFn ?? null, out, 0);
    else evaluate.evaluateSampler(sampler, t, stride, isQuat, out, 0);
    return {
      id,
      t,
      stride,
      isQuat,
      property,
      eased: easingFn !== null,
      interpolation: sampler.interpolation,
      input: sampler.input,
      output: sampler.output,
      expected: Array.from(out),
    };
  });
}

// ── Public build / emit ──────────────────────────────────────────────────────

export function buildAnimationGoldens(upstream) {
  const { easing, evaluate } = upstream ?? {};
  const required = [
    easing?.circleEase, easing?.bezierCurveEase,
    evaluate?.evaluateSampler, evaluate?.evaluatePropertySampler,
    upstream?.createSkeletonMod?.createSkeleton,
    upstream?.morphMod?.createMorphTargets, upstream?.morphMod?.setMorphTargetWeights,
    upstream?.updater?.createAnimationController,
    upstream?.groupMod?.createAnimationGroups, upstream?.groupMod?.goToFrame,
    upstream?.groupTask?.addAnimationGroups,
    upstream?.managerMod?.createAnimationManager, upstream?.managerMod?.updateAnimationManager,
    upstream?.gltfMixer?.enableAnimationBlending, upstream?.gltfMixer?.setAnimationAdditive,
    upstream?.pointerMixer?.enablePropertyAnimationBlending,
    upstream?.weightMod?.setAnimationWeight,
    upstream?.fadeMod?.fadeAnimationWeight, upstream?.fadeMod?.crossFadeAnimationGroups,
    upstream?.maskMod?.createAnimationGroupMask,
    upstream?.propMod?.createPropertyAnimationClip, upstream?.propMod?.createPropertyAnimationGroup,
    upstream?.curveMod?.getAnimationGroupTracks, upstream?.curveMod?.evaluateAnimationTrack, upstream?.curveMod?.setAnimationTrackKeys,
  ];
  if (required.some((fn) => typeof fn !== 'function')) {
    throw new Error('upstream animation runtime missing required exports');
  }

  const scalars = [];
  const addScalar = (id, fn) => {
    const value = fn();
    if (!Number.isFinite(value)) throw new Error(`non-finite golden ${id}`);
    scalars.push({ id, value });
  };
  for (const g of [0.25, 0.5, 0.75]) {
    addScalar(`circle:${g}`, () => easing.circleEase(g));
    addScalar(`quadratic:${g}`, () => easing.quadraticEase(g));
    addScalar(`cubic:${g}`, () => easing.cubicEase(g));
    addScalar(`quartic:${g}`, () => easing.quarticEase(g));
    addScalar(`quintic:${g}`, () => easing.quinticEase(g));
    addScalar(`sine:${g}`, () => easing.sineEase(g));
    addScalar(`power:${g}`, () => easing.powerEase(g, 2));
    addScalar(`exponential:${g}`, () => easing.exponentialEase(g, 2));
    addScalar(`back:${g}`, () => easing.backEase(g, 1));
    addScalar(`elastic:${g}`, () => easing.elasticEase(g, 3, 3));
    addScalar(`bounce:${g}`, () => easing.bounceEase(g, 3, 2));
    addScalar(`bezier:${g}`, () => easing.bezierCurveEase(g, 0.25, 0.1, 0.75, 0.9));
    addScalar(`factory_power:${g}`, () => easing.createPowerEase(2)(g));
    addScalar(`factory_bounce:${g}`, () => easing.createBounceEase(3, 2)(g));
  }

  const samplerCases = buildSamplerCases(easing, evaluate);
  const cases = [
    ...buildResourceCases(upstream),
    ...ctrlCaseSpecs().map((s) => runControllerCase(upstream, s)),
    ...mixerCaseSpecs().map((s) => runMixerCase(upstream, s)),
    ...propCaseSpecs().map((s) => runPropertyCase(upstream, s)),
    ...curveCaseSpecs().map((s) => runCurveCase(upstream, s)),
  ];
  return { scalars, samplerCases, cases };
}

export function emitAnimationGoldens(goldens) {
  const seen = new Set();
  for (const row of [...goldens.scalars, ...goldens.samplerCases, ...goldens.cases]) {
    if (seen.has(row.id)) throw new Error(`duplicate golden id ${row.id}`);
    seen.add(row.id);
  }
  for (const c of goldens.cases) {
    JSON.parse(c.inputJson);
    JSON.parse(c.expectedJson);
  }
  const lines = [
    '// Generated by tools/gen_animation_goldens.mjs — DO NOT EDIT.',
    '// Numeric/WGSL-free animation goldens executed from pinned @babylonjs/lite@1.48.0 runtime modules.',
    '',
    '///|',
    'pub(all) struct AnimationGoldenNumber {',
    '  id : String',
    '  func_name : String',
    '  input : Double',
    '  value : Double',
    '}',
    '',
    '///|',
    'pub(all) struct AnimationGoldenSampler {',
    '  id : String',
    '  t : Double',
    '  stride : Int32',
    '  is_quat : Bool',
    '  property : Bool',
    '  eased : Bool',
    '  interpolation : Int32',
    '  input : FixedArray[Double]',
    '  output : FixedArray[Double]',
    '  expected : FixedArray[Double]',
    '}',
    '',
    '///|',
    'pub(all) struct AnimationGoldenCase {',
    '  id : String',
    '  kind : String',
    '  input_json : String',
    '  expected_json : String',
    '}',
    '',
    '///|',
    'pub let animation_golden_numbers : Array[AnimationGoldenNumber] = [',
    ...goldens.scalars.map((r) => {
      const idx = r.id.lastIndexOf(':');
      const fn = r.id.slice(0, idx);
      const input = Number(r.id.slice(idx + 1));
      return `  { id: ${JSON.stringify(r.id)}, func_name: ${JSON.stringify(fn)}, input: ${numLit(input)}, value: ${numLit(r.value)} },`;
    }),
    ']',
    '',
    '///|',
    'pub let animation_golden_samplers : Array[AnimationGoldenSampler] = [',
    ...goldens.samplerCases.map((r) => `  { id: ${JSON.stringify(r.id)}, t: ${numLit(r.t)}, stride: ${r.stride}, is_quat: ${r.isQuat}, property: ${r.property}, eased: ${r.eased}, interpolation: ${r.interpolation}, input: FixedArray::from_array(${arr(r.input)}), output: FixedArray::from_array(${arr(r.output)}), expected: FixedArray::from_array(${arr(r.expected)}) },`),
    ']',
    '',
    '///|',
    'pub let animation_golden_cases : Array[AnimationGoldenCase] = [',
    ...goldens.cases.map((r) => `  { id: ${JSON.stringify(r.id)}, kind: ${JSON.stringify(r.kind)}, input_json: ${JSON.stringify(r.inputJson)}, expected_json: ${JSON.stringify(r.expectedJson)} },`),
    ']',
    '',
  ];
  return formatMoonBitText(lines.join('\n')).replace(/\s+$/u, '') + '\n';
}

async function main() {
  const upstream = await loadUpstream();
  const goldens = buildAnimationGoldens(upstream);
  fs.writeFileSync(OUT_FILE, emitAnimationGoldens(goldens));
  console.log(`gen_animation_goldens: OK (${goldens.scalars.length} scalars, ${goldens.samplerCases.length} samplers, ${goldens.cases.length} runtime cases)`);
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  await main();
}

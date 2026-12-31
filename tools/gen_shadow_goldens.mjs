#!/usr/bin/env node
// Generates pinned @babylonjs/lite@1.48.0 S7 shadow goldens: config defaults,
// UBO writes, ESM blur WGSL, light matrices, receiver fragments and soft
// transparent dither fragments.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { formatMoonBitText } from './gen_environment_fixtures.mjs';
import { composePbrS8Raw, loadUpstream as loadShaderUpstream } from './gen_shader_goldens.mjs';

// Node has no WebGPU globals; provide the standard flag constants so pinned
// runtime factory modules can execute their resource setup.
globalThis.GPUTextureUsage ??= { COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8, RENDER_ATTACHMENT: 16 };
globalThis.GPUBufferUsage ??= { MAP_READ: 1, MAP_WRITE: 2, COPY_SRC: 4, COPY_DST: 8, INDEX: 16, VERTEX: 32, UNIFORM: 64, STORAGE: 128, INDIRECT: 256, QUERY_RESOLVE: 512 };
globalThis.GPUShaderStage ??= { VERTEX: 1, FRAGMENT: 2, COMPUTE: 4 };
globalThis.GPUColorWrite ??= { RED: 1, GREEN: 2, BLUE: 4, ALPHA: 8, ALL: 15 };
globalThis.GPUMapMode ??= { READ: 1, WRITE: 2 };

export const EXPECTED_VERSION = '1.48.0';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const upstreamRoot = path.join(root, '.repos', '@babylonjs', 'lite');
const upstreamLib = path.join(upstreamRoot, 'lib');
const outFile = path.join(root, 'moonbaby', 'material', 'generated_shadow_goldens.mbt');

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

function identityMat4() {
  return new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}

function translatedMat4(x, y, z) {
  const m = identityMat4();
  m[12] = x;
  m[13] = y;
  m[14] = z;
  return m;
}

function makeFakeEngine() {
  const rec = {
    textures: [], samplers: [], buffers: [], shaderModules: [],
    bindGroupLayouts: [], pipelineLayouts: [], renderPipelines: [],
    bindGroups: [], writes: [],
  };
  const device = {
    features: new Set(),
    createTexture(desc) {
      rec.textures.push(desc);
      return {
        desc,
        createView() { return { release() {} }; },
        destroy() {},
      };
    },
    createSampler(desc) {
      rec.samplers.push(desc);
      return { desc };
    },
    createBuffer(desc) {
      const buffer = { desc, label: desc.label, size: desc.size, destroy() {} };
      rec.buffers.push(desc);
      return buffer;
    },
    queue: {
      writeBuffer(buffer, offset, data, dataOffset = 0, size) {
        const bufferLabel = buffer ? (buffer.label ?? buffer.desc?.label ?? '') : '';
        const byteOffset = (data.byteOffset ?? 0) + Number(dataOffset || 0);
        const byteLength = Number(size ?? data.byteLength ?? 0);
        const bytes = new Uint8Array(data.buffer ?? data, byteOffset, byteLength);
        const floats = [];
        if (bytes.byteLength % 4 === 0) {
          const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
          for (let i = 0; i < bytes.byteLength; i += 4) floats.push(view.getFloat32(i, true));
        }
        rec.writes.push({ label: bufferLabel, size: bytes.byteLength, floats });
      },
      submit() {},
      onSubmittedWorkDone() { return Promise.resolve(); },
    },
    createShaderModule(desc) {
      rec.shaderModules.push(desc);
      return { desc };
    },
    createBindGroupLayout(desc) {
      rec.bindGroupLayouts.push(desc);
      return { desc };
    },
    createPipelineLayout(desc) {
      rec.pipelineLayouts.push(desc);
      return { desc };
    },
    createRenderPipeline(desc) {
      rec.renderPipelines.push(desc);
      return { desc };
    },
    createBindGroup(desc) {
      rec.bindGroups.push(desc);
      return { desc };
    },
  };
  return { engine: { _device: device, _rec: rec }, rec, device };
}

function findWrite(rec, size, index = 0) {
  const matches = rec.writes.filter((w) => w.size === size);
  if (matches.length <= index) {
    throw new Error(`missing upstream UBO write of size ${size} #${index}`);
  }
  return matches[index].floats;
}

function serializeBinding(b) {
  const t = b._type ?? {};
  let kind;
  if (t._kind === 'uniform-buffer') kind = 'uniform-buffer';
  else if (t._kind === 'texture') kind = `texture:${t._textureType}:${t._sampleType ?? ''}`;
  else if (t._kind === 'sampler') kind = `sampler:${t._samplerType}`;
  else throw new Error(`unsupported binding kind ${t._kind}`);
  return `${b._name}|${kind}|${b._group ?? ''}|${b._visibility}`;
}

export function serializeShadowFragment(f) {
  const varyings = (f._varyings ?? []).map((v) => `${v._name}:${v._type}`).join(',');
  const bindings = (f._bindings ?? []).map(serializeBinding).join(';');
  const fslot = f._fragmentSlots?.AD ?? f._fragmentSlots?.AS ?? '';
  return [
    `varyings=${varyings}`,
    `bindings=${bindings}`,
    `helpers=${f._helperFunctions ?? ''}`,
    `vertexHelpers=${f._vertexHelperFunctions ?? ''}`,
    `vslot=${f._vertexSlots?.VB ?? ''}`,
    `fslot=${fslot}`,
  ].join('\n');
}

async function loadUpstream() {
  const pkg = JSON.parse(fs.readFileSync(path.join(upstreamRoot, 'package.json'), 'utf8'));
  assertPinnedVersion(pkg);
  async function imp(rel) {
    return import(pathToFileURL(path.join(upstreamLib, rel)).href);
  }
  const chunkDir = path.join(upstreamLib, '_chunks');
  const esmChunk = fs.readdirSync(chunkDir).find((f) => /^esm-directional-shadow-generator-.*\.js$/.test(f));
  if (!esmChunk) throw new Error('upstream ESM shadow generator chunk not found');
  return {
    pkg,
    shadowBase: await imp('shadow/shadow-base.js'),
    pcfDir: await imp('shadow/pcf-directional-shadow-generator.js'),
    pcfSpot: await imp('shadow/pcf-spotlight-shadow-generator.js'),
    pcfPoint: await imp('shadow/pcf-point-light-shadow-generator.js'),
    esm: await imp('shadow/esm-directional-shadow-generator.js'),
    builder: await imp('shader/fragments/shadow-fragment-builder.js'),
    esmFrag: await imp('shader/fragments/shadow-fragment-esm.js'),
    pcfFrag: await imp('shader/fragments/shadow-fragment-pcf.js'),
    omniFrag: await imp('shader/fragments/shadow-fragment-omni.js'),
    soft: await imp('material/soft-transparent-shadow-dither.js'),
    stdSoft: await imp('material/standard/fragments/std-soft-transparent-shadow-fragment.js'),
    pbrSoft: await imp('material/pbr/fragments/soft-transparent-shadow-fragment.js'),
    stdEsm: await imp('material/standard/esm-shadow-view.js'),
    pbrEsm: await imp('material/pbr/esm-shadow-view.js'),
    shadowBindings: await imp('shadow/material-shadow-bindings.js'),
    stdPipeline: await imp('material/standard/standard-pipeline.js'),
    stdFlags: await imp('material/standard/standard-flags.js'),
    enableMorphShadows: await imp('shadow/enable-morph-target-shadows.js'),
    enableSkelShadows: await imp('shadow/enable-skeleton-shadows.js'),
  };
}


function buildDeformBoundsGoldens(up) {
  const out = [];
  // Base 6-vertex non-axis-aligned cloud -> non-trivial AABB.
  const positions = [
    -0.5, -0.25, 0.1, 0.6, -0.2, 0.2, 0.1, 0.5, -0.3, -0.4, 0.3, 0.25, 0.4, 0.45, 0.2, -0.2, -0.4, -0.1,
  ];
  // 4 bones, vertex influences (weights > 0 only for chosen bones; bone 3 unused by some steps? keep bone 3 weights 0 on half).
  const joints = [
    0, 1, 2, 3, 1, 2, 0, 3, 2, 0, 1, 3, 3, 2, 1, 0, 0, 2, 3, 1, 1, 0, 2, 3,
  ];
  const weights = [
    0.5, 0.5, 0, 0, 1, 0, 0, 0, 0.25, 0.75, 0, 0, 0.4, 0.6, 0, 0, 0.2, 0, 0.8, 0, 0, 1, 0, 0,
  ];
  // Initial bone matrices: pure translations/axis swaps (exact in f32/Double).
  const bone0 = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const bone1 = [0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 0.5, 0, 0, 1]; // +90 deg around Z + tx
  const bone2 = [1, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, 0, -0.5, 0, 1]; // rot X
  const bone3 = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -1.25, 0.75, 0.5, 1];
  const initBones = [...bone0, ...bone1, ...bone2, ...bone3];
  const targetA = [0.5, 0, 0, -0.3, 0.4, 0, 0, -0.2, 0.6, 0.1, 0.1, 0, 0.2, -0.1, 0.3, -0.4, 0.2, 0];
  const targetB = [-0.4, 0.1, 0.2, 0.2, -0.3, 0, 0.5, 0.2, -0.1, -0.2, 0.3, 0.1, 0.1, -0.5, 0, 0.3, 0.1, -0.2];
  const morphSpec = {
    count: 2,
    weights: [0.25, -0.5],
    targets: [{ positions: targetA }, { positions: targetB }],
  };

  const specs = [
    {
      id: 's8_bounds_morph_only',
      input: {
        positions, boundMin: [-2, -2, -2], boundMax: [2, 2, 2],
        morph: morphSpec, morphShadows: true, skeletonShadows: false,
        steps: [
          {}, // initial weights [0.25, -0.5]
          { weights: [1, 0] },
          { weights: [-0.75, 0.5] }, // negative weight swaps target min/max per upstream
          { weights: [-0.75, 0.5] }, // unchanged -> version delta must NOT increment
          { weights: [0, 0] },
        ],
      },
    },
    {
      id: 's8_bounds_skeleton_only',
      input: {
        positions, boundMin: [-2, -2, -2], boundMax: [2, 2, 2],
        skeleton: { boneCount: 4, joints, weights, boneMatrices: initBones },
        morphShadows: false, skeletonShadows: true,
        steps: [
          {},
          { boneEdits: [[28, 2.0], [29, 0.5]] }, // alter bone 1 translation
          { boneEdits: [[28, 2.0], [29, 0.5]] }, // unchanged repeat
          { boneEdits: [[0, 0], [5, 0], [1, 1], [4, 1]] }, // rotate bone 0 90 deg
        ],
      },
    },
    {
      id: 's8_bounds_morph_then_skeleton',
      input: {
        positions, boundMin: [-2, -2, -2], boundMax: [2, 2, 2],
        morph: morphSpec,
        skeleton: { boneCount: 4, joints, weights, boneMatrices: initBones },
        morphShadows: true, skeletonShadows: true,
        steps: [
          {},
          { weights: [0.8, -0.4] },
          { boneEdits: [[12, 2.0]] }, // move bone 0 translation
          { weights: [0.8, -0.4], boneEdits: [[12, 2.0]] }, // unchanged repeat
        ],
      },
    },
    {
      id: 's8_bounds_fallback_no_providers',
      input: {
        positions, boundMin: [-1.25, -1.5, -0.75], boundMax: [1.75, 2.25, 1.125],
        morphShadows: true, skeletonShadows: true,
        steps: [{}, {}],
      },
    },
    {
      id: 's8_bounds_unused_bone_excluded',
      input: {
        positions,
        boundMin: [-2, -2, -2], boundMax: [2, 2, 2],
        skeleton: {
          boneCount: 4,
          joints: [0, 0, 0, 0, 1, 1, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1],
          weights: [1, 0, 0, 0, 1, 0, 0, 0, 0.5, 0.5, 0, 0, 0.5, 0.5, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
          // bones 2 and 3 have no positive influences -> bone_used false!
          boneMatrices: [...bone0, ...bone1, ...bone2, ...bone3],
        },
        morphShadows: false, skeletonShadows: true,
        steps: [{}, { boneEdits: [[48, 99], [52, 99]] }], // editing UNUSED bone 3 must not change bounds or version!
      },
    },
  ];

  for (const spec of specs) {
    const input = JSON.parse(JSON.stringify(spec.input));
    const mesh = {
      _cpuPositions: Float32Array.from(input.positions),
      boundMin: input.boundMin.slice(),
      boundMax: input.boundMax.slice(),
      worldMatrixVersion: 10,
      thinInstances: null,
    };
    if (input.morph) {
      mesh.morphTargets = {
        count: input.morph.count,
        weights: Float32Array.from(input.morph.weights),
        targets: input.morph.targets.map((t) => ({ positions: Float32Array.from(t.positions) })),
      };
    }
    if (input.skeleton) {
      mesh.skeleton = {
        boneCount: input.skeleton.boneCount,
        weights: Float32Array.from(input.skeleton.weights),
        joints: Uint16Array.from(input.skeleton.joints),
        boneMatrices: Float32Array.from(input.skeleton.boneMatrices),
      };
    }
    const gen = {
      _preloadShadowTask(meshes) { return meshes; },
      _ensureShadowTaskState(_e, _s, meshes) { return { _casterMeshes: meshes }; },
      _renderShadowMap() {},
    };
    if (input.morphShadows) up.enableMorphShadows.enableMorphTargetShadows(gen);
    if (input.skeletonShadows) up.enableSkelShadows.enableSkeletonShadows(gen);
    const shadowMeshes = gen._preloadShadowTask([mesh]);
    const taskState = { _casterMeshes: shadowMeshes };
    const rows = [];
    for (const step of input.steps) {
      if (step.weights && mesh.morphTargets) mesh.morphTargets.weights.set(step.weights);
      if (step.boneEdits && mesh.skeleton) {
        for (const [off, val] of step.boneEdits) mesh.skeleton.boneMatrices[off] = val;
      }
      gen._renderShadowMap(null, taskState);
      const sm = shadowMeshes[0];
      rows.push([
        Number(sm.boundMin[0]), Number(sm.boundMin[1]), Number(sm.boundMin[2]),
        Number(sm.boundMax[0]), Number(sm.boundMax[1]), Number(sm.boundMax[2]),
        Number(sm.worldMatrixVersion - 10),
      ]);
    }
    const numbers = [];
    for (let i = 0; i < rows.length; i++) {
      const prev = i === 0 ? null : rows[i - 1];
      const changed = prev === null || prev.some((v, k) => k < 6 && v !== rows[i][k]) ? 1 : 0;
      numbers.push(...rows[i], changed);
    }
    for (const n of numbers) {
      if (!Number.isFinite(n)) throw new Error(`${spec.id}: non-finite bounds golden number`);
    }
    out.push({ id: spec.id, numbers, text: JSON.stringify(input) });
  }
  return out;
}

export async function buildShadowGoldens() {
  const up = await loadUpstream();
  const entries = [];
  const pushNumbers = (id, numbers) => entries.push({ id, numbers: numbers.map(Number), text: '' });
  const pushText = (id, text) => entries.push({ id, numbers: [], text });

  const dirLight = {
    lightType: 'directional',
    worldMatrix: translatedMat4(-4.5, 10, -3.5),
    direction: { x: 0.45, y: -1, z: 0.35 },
    range: Number.MAX_VALUE,
    _lightVersion: 0,
  };
  const spotLight = {
    lightType: 'spot',
    worldMatrix: translatedMat4(0, 3.2, 0),
    direction: { x: 0, y: -1, z: 0 },
    angle: 1.05,
    range: 12,
    _lightVersion: 0,
  };
  const pointLight = {
    lightType: 'point',
    worldMatrix: translatedMat4(0, 1.5, 0),
    direction: { x: 0, y: 0, z: 0 },
    range: 10,
    _lightVersion: 0,
  };

  // ESM default factory (config, UBOs, blur WGSL).
  {
    const { engine, rec } = makeFakeEngine();
    const sg = up.esm.createEsmDirectionalShadowGenerator(engine, dirLight);
    const cfg = sg._config;
    pushNumbers('esm_default', [
      cfg._mapSize, sg._shadowsInfo[2], sg._config._bias, 1, 2,
      sg._shadowsInfo[0], sg._shadowsInfo[3], cfg._orthoMinZ, cfg._orthoMaxZ,
      ...sg._depthValues,
    ]);
    pushNumbers('esm_params_ubo', findWrite(rec, 32));
    pushNumbers('esm_receiver_ubo', findWrite(rec, 96));
    const blurFs = rec.shaderModules.map((m) => m.code).find((c) => c.startsWith('struct BlurParams'));
    if (!blurFs) throw new Error('ESM blur fragment WGSL was not captured');
    pushText('esm_blur_kernel1', blurFs);
  }
  {
    const { engine, rec } = makeFakeEngine();
    up.esm.createEsmDirectionalShadowGenerator(engine, dirLight, {
      mapSize: 64, blurKernel: 5, blurScale: 2,
    });
    const blurFs = rec.shaderModules.map((m) => m.code).find((c) => c.startsWith('struct BlurParams'));
    if (!blurFs) throw new Error('ESM blur kernel5 WGSL was not captured');
    pushText('esm_blur_kernel5', blurFs);
  }
  // PCF directional default.
  {
    const { engine, rec } = makeFakeEngine();
    const sg = up.pcfDir.createPcfDirectionalShadowGenerator(engine, dirLight);
    pushNumbers('pcf_directional_default', [
      sg._config._mapSize, sg._config._bias, sg._shadowsInfo[0],
      sg._config._orthoMinZ, sg._config._orthoMaxZ,
      ...sg._shadowsInfo, ...sg._depthValues,
    ]);
    pushNumbers('pcf_directional_params_ubo', findWrite(rec, 32));
    pushNumbers('pcf_directional_receiver_ubo', findWrite(rec, 96));
  }
  // PCF spotlight default (finite range).
  {
    const { engine, rec } = makeFakeEngine();
    const sg = up.pcfSpot.createPcfSpotlightShadowGenerator(engine, spotLight);
    pushNumbers('pcf_spot_default', [
      sg._config._mapSize, sg._config._bias, sg._shadowsInfo[0],
      ...sg._shadowsInfo, ...sg._depthValues,
    ]);
    pushNumbers('pcf_spot_params_ubo', findWrite(rec, 32));
    const m = up.pcfSpot._computeSpotLightMatrix(spotLight, 1, 12);
    pushNumbers('spot_matrix', Array.from(m._viewProj));
    pushNumbers('spot_view', Array.from(m._view));
  }
  // PCF point default (kernel high) and medium/low configs.
  {
    const { engine, rec } = makeFakeEngine();
    const sg = up.pcfPoint.createPcfPointLightShadowGenerator(engine, pointLight);
    pushNumbers('pcf_point_default', [
      sg._config._mapSize, sg._config._bias, sg._shadowsInfo[0],
      ...sg._shadowsInfo, ...sg._depthValues,
    ]);
    pushNumbers('pcf_point_params_ubo', findWrite(rec, 32));
    pushNumbers('pcf_point_receiver_ubo', findWrite(rec, 96));
    const lm = new Float32Array(16);
    const views = Array.from({ length: 6 }, () => new Float32Array(16));
    const projs = Array.from({ length: 6 }, () => new Float32Array(16));
    const kernel = sg._shadowsInfo[2];
    const focal = (sg._config._mapSize - (kernel + 1)) / sg._config._mapSize;
    up.pcfPoint._writePointLightShadowMatrices(lm, views, projs, 0, 1.5, 0, 1, 10, focal);
    pushNumbers('omni_matrices', [
      ...lm, ...views.flatMap((v) => Array.from(v)), ...projs.flatMap((p) => Array.from(p)),
    ]);
  }
  // Directional light view + caster fit.
  pushNumbers('dir_light_view', Array.from(
    up.shadowBase.buildLightViewMatrix(0.45, -1, 0.35, -4.5, 10, -3.5),
  ));
  {
    const caster = {
      worldMatrix: identityMat4(),
      boundMin: [-0.5, -0.5, -0.5],
      boundMax: [0.5, 0.5, 0.5],
      thinInstances: null,
    };
    const fit = up.shadowBase.computeDirectionalLightMatrix(dirLight, [caster], 1, 10000);
    pushNumbers('dir_fit_viewproj', Array.from(fit._viewProj));
    pushNumbers('dir_fit_view', Array.from(fit._view));
  }
  // Receiver fragments (std/pbr, pcf/esm/omni).
  const esmAlg = up.esmFrag.shadowAlgorithm;
  const pcfAlg = up.pcfFrag.shadowAlgorithm;
  const omniAlg = up.omniFrag.omniShadowAlgorithm;
  up.builder._installShadowReceiverAlgorithm((slot) => (slot.shadowType === 'omni' ? omniAlg : undefined));
  const makeFrag = (id, slots) => up.builder.createPreparedShadowFragment(id, slots, esmAlg, pcfAlg);
  const makePbrFrag = (slots) => {
    const f = makeFrag('pbr-shadow', slots);
    return { ...f, _fragmentSlots: { AS: f._fragmentSlots.AD } };
  };
  pushText('receiver_pcf_std', serializeShadowFragment(makeFrag('std-shadow', [{ lightIndex: 0, shadowType: 'pcf' }])));
  pushText('receiver_esm_std', serializeShadowFragment(makeFrag('std-shadow', [{ lightIndex: 0, shadowType: 'esm' }])));
  pushText('receiver_omni_std', serializeShadowFragment(makeFrag('std-shadow', [{ lightIndex: 1, shadowType: 'omni' }])));
  pushText('receiver_pcf_pbr', serializeShadowFragment(makePbrFrag([{ lightIndex: 0, shadowType: 'pcf' }])));
  pushText('receiver_esm_pbr', serializeShadowFragment(makePbrFrag([{ lightIndex: 0, shadowType: 'esm' }])));
  pushText('receiver_omni_pbr', serializeShadowFragment(makePbrFrag([{ lightIndex: 1, shadowType: 'omni' }])));
  pushText('receiver_multi_std', serializeShadowFragment(makeFrag('std-shadow', [
    { lightIndex: 0, shadowType: 'pcf' },
    { lightIndex: 1, shadowType: 'esm' },
  ])));
  // Shadow variant key.
  pushText('shadow_variant_key', up.shadowBindings.shadowVariantKey([
    { lightIndex: 0, shadowType: 'esm' },
    { lightIndex: 1, shadowType: 'pcf' },
    { lightIndex: 3, shadowType: 'omni' },
  ]));
  // Soft transparent dither + extensions.
  pushText('soft_dither_pbr', up.soft._softShadowDither('input.clipPos', 'alpha*material.materialAlpha'));
  pushText('soft_dither_std_diffuse', up.soft._softShadowDither('input.clipPos', 'alpha*_ds.a'));
  pushText('soft_dither_std_alpha', up.soft._softShadowDither('input.clipPos', 'alpha'));
  const stdSoftFrag = up.stdSoft.stdSoftTransparentShadowExt._frag(1, 0, { _softTransparentShadow: true });
  pushText('std_soft_fragment', stdSoftFrag._fragmentSlots.AT);
  const pbrSoftFrag = up.pbrSoft.pbrExt.frag({ _features: 4, _features2: 32768 });
  pushText('pbr_soft_fragment', pbrSoftFrag._fragmentSlots.AT);
  // ESM depth code from material views.
  const stdEsmView = up.stdEsm.createStandardEsmShadowMaterialView({ _renderFeatures: { features: 0, features2: 0 } }, {});
  pushText('std_esm_depth_code', stdEsmView._esmShadowDepthCode);
  const pbrEsmView = up.pbrEsm.createPbrEsmShadowMaterialView({ _renderFeatures: { features: 0, features2: 0 } }, {});
  pushText('pbr_esm_depth_code', pbrEsmView._esmShadowDepthCode);
  // Standard caster no-color/ESM composed WGSL (pinned template + fragments).
  {
    const stdNoColor = up.stdPipeline.composeStandardShader(
      up.stdFlags.NO_COLOR_OUTPUT, 0, [], '', null, undefined,
    );
    pushText('std_caster_nc_fragment', stdNoColor._fragmentWGSL);
    pushText('std_caster_nc_vertex', stdNoColor._vertexWGSL);
    const esmDepth = stdEsmView._esmShadowDepthCode;
    const stdEsm = up.stdPipeline.composeStandardShader(
      up.stdFlags.ESM_SHADOW_OUTPUT, 0, [], esmDepth, null, undefined,
    );
    pushText('std_caster_esm_fragment', stdEsm._fragmentWGSL);
    const stdSoft = up.stdPipeline.composeStandardShader(
      up.stdFlags.NO_COLOR_OUTPUT | up.stdFlags.HAS_DIFFUSE_TEXTURE,
      0,
      [stdSoftFrag],
      '',
      null,
      undefined,
    );
    pushText('std_caster_soft_fragment', stdSoft._fragmentWGSL);
  }

  // S8 deformed caster WGSL from real upstream PBR/Standard composers.
  {
    const upFull = await import(pathToFileURL(path.join(upstreamLib, 'shader/fragments/morph-fragment-core.js')).href);
    const morphFrag = upFull.createMorphFragment();
    const stdCaster = up.stdPipeline.composeStandardShader(
      up.stdFlags.NO_COLOR_OUTPUT, 8, [morphFrag], '', null, undefined,
    );
    pushText('std_caster_morph_nc_vertex', stdCaster._vertexWGSL);
    const pbrSk8Caster = composePbrS8Raw(await loadShaderUpstream(), { meshFeatures: 2 | 4, lightMode: 0, features2Extra: 32768 });
    pushText('pbr_caster_sk8_nc_vertex', pbrSk8Caster._vertexWGSL);
  }
  for (const e of buildDeformBoundsGoldens(up)) entries.push(e);

  const ids = new Set();
  for (const e of entries) {
    if (ids.has(e.id)) throw new Error(`duplicate golden case id: ${e.id}`);
    ids.add(e.id);
  }
  return entries;
}

export function renderShadowGoldens(entries) {
  const lines = [
    '// Generated by tools/gen_shadow_goldens.mjs — DO NOT EDIT.',
    '// Pinned @babylonjs/lite@1.48.0 shadow goldens (configs, UBOs, WGSL, matrices).',
    '',
    '///|',
    'pub(all) struct ShadowGolden {',
    '  id : String',
    '  numbers : FixedArray[Double]',
    '  text : String',
    '}',
    '',
    '///|',
    'pub let shadow_goldens : Array[ShadowGolden] = [',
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
  const entries = await buildShadowGoldens();
  const text = renderShadowGoldens(entries);
  if (write) fs.writeFileSync(outFile, text);
  return { entries, text };
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  const result = await generate();
  console.log(`gen_shadow_goldens: OK (${result.entries.length} entries)`);
}

#!/usr/bin/env node
// tools/gen_shader_goldens.mjs — generates MoonBit golden data for the generic
// WGSL shader composer and the Standard / PBR material templates from the
// pinned @babylonjs/lite runtime modules in .repos/@babylonjs/lite.
//
// The runtime package ships WGSL templates after upstream's build-time WGSL
// minification; the golden files therefore hold the exact strings that
// @babylonjs/lite@1.48.0 actually compiles at runtime. Nothing is normalized:
// WGSL is compared byte-for-byte, layouts field-by-field.
//
// Dev-time only: no npm dependency, the modules are imported from .repos/.
import { pathToFileURL } from 'node:url';
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import fs from 'node:fs';

export const EXPECTED_VERSION = '1.48.0';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const upstreamRoot = path.join(root, '.repos', '@babylonjs', 'lite');
const upstreamLib = path.join(upstreamRoot, 'lib');

const shaderOutFile = path.join(root, 'moonbaby', 'shader', 'generated_shader_goldens.mbt');
const materialOutFile = path.join(root, 'moonbaby', 'material', 'generated_material_shader_goldens.mbt');

export function assertPinnedVersion(pkg) {
  if (pkg.version !== EXPECTED_VERSION) {
    throw new Error(`pinned upstream version mismatch: expected ${EXPECTED_VERSION}, found ${pkg.version}`);
  }
  return pkg.version;
}

export async function loadUpstream() {
  const pkg = JSON.parse(fs.readFileSync(path.join(upstreamRoot, 'package.json'), 'utf8'));
  assertPinnedVersion(pkg);
  async function imp(rel) {
    return import(pathToFileURL(path.join(upstreamLib, rel)).href);
  }
  const composer = await imp('shader/shader-composer.js');
  const ubo = await imp('shader/ubo-layout.js');
  const roStorage = await imp('shader/read-only-storage-binding.js');
  const lightTypes = await imp('light/types.js');
  const stdPipeline = await imp('material/standard/standard-pipeline.js');
  const stdFlags = await imp('material/standard/standard-flags.js');
  const stdUv = await imp('material/standard/fragments/std-uv-transform-fragment.js');
  const pbrCompose = await imp('material/pbr/pbr-compose.js');
  const pbrTemplateExt = await imp('material/pbr/pbr-template-ext.js');
  const pbrFlags = await imp('material/pbr/pbr-flags.js');
  const pbrMaterial = await imp('material/pbr/pbr-material.js');
  const setEmissive = await imp('material/pbr/set-emissive.js');
  const setAlphaCutoff = await imp('material/pbr/set-alpha-cutoff.js');
  const enableUv = await imp('material/pbr/enable-material-uv-transform.js');
  const multiLight = await imp('material/pbr/fragments/multilight-wgsl.js');
  const singleLight = {
    directional: await imp('material/pbr/fragments/singlelight-directional-wgsl.js'),
    hemispheric: await imp('material/pbr/fragments/singlelight-hemispheric-wgsl.js'),
    point: await imp('material/pbr/fragments/singlelight-point-wgsl.js'),
    spot: await imp('material/pbr/fragments/singlelight-spot-wgsl.js'),
  };
  const cotangent = await imp('material/pbr/fragments/pbr-normal-cotangent-wgsl.js');
  const ibl = await imp('material/pbr/fragments/ibl-fragment.js');
  const stdCube = await imp('material/standard/fragments/std-cube-reflection-fragment.js');
  const tm = await imp('material/pbr/tone-mapping.js');
  const flatNormal = await imp('material/pbr/fragments/flat-normal-wgsl.js');
  const tangentNormal = await imp('material/pbr/fragments/pbr-normal-tangent-wgsl.js');
  const unlit = await imp('material/pbr/fragments/unlit-fragment.js');
  const thinInstance = await imp('shader/fragments/thin-instance-fragment.js');
  const pbrTemplate = await imp('material/pbr/pbr-template.js');
  const reflectance = await imp('material/pbr/fragments/reflectance-fragment.js');
  const pbrMorph = await imp('material/pbr/fragments/morph-fragment.js');
  const pbrSkel = await imp('material/pbr/fragments/skeleton-fragment.js');
  const stdSkel = await imp('material/standard/fragments/std-skeleton-fragment.js');
  const morphCore = await imp('shader/fragments/morph-fragment-core.js');
  const stdEsmView = await imp('material/standard/esm-shadow-view.js');
  const pbrFlagBits = await imp('material/pbr/pbr-flag-bits.js');
  const pbrEsmView = await imp('material/pbr/esm-shadow-view.js');
  pbrFlags._registerPbrExt(ibl.pbrExt);
  pbrFlags._registerPbrExt(unlit.pbrExt);
  pbrFlags._registerPbrExt(reflectance.pbrExt);
  return {
    pkg, composer, ubo, roStorage, lightTypes,
    stdPipeline, stdFlags, stdUv,
    pbrCompose, pbrTemplateExt, pbrFlags, pbrMaterial,
    setEmissive, setAlphaCutoff, enableUv, multiLight, singleLight, cotangent, ibl, stdCube, tm,
    flatNormal, tangentNormal, unlit, thinInstance, pbrTemplate, reflectance,
    pbrMorph, pbrSkel, stdSkel, morphCore, stdEsmView, pbrFlagBits, pbrEsmView,
  };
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

export function describeBgl(desc) {
  if (!desc) return '';
  const entries = desc.entries || [];
  return entries.map((e) => {
    const parts = [`binding=${e.binding}`, `visibility=${e.visibility}`];
    if (e.buffer) parts.push(`buffer=${e.buffer.type}`);
    else if (e.texture) parts.push(`texture=${e.texture.sampleType},${e.texture.viewDimension}`);
    else if (e.sampler) parts.push(`sampler=${e.sampler.type}`);
    else if (e.storageTexture) parts.push(`storageTexture=${e.storageTexture.access},${e.storageTexture.format}`);
    else if (e.externalTexture) parts.push('externalTexture');
    else throw new Error('unhandled bind group layout entry');
    return parts.join('|');
  }).join(';');
}

export function describeVertexLayouts(layouts) {
  return (layouts || []).map((l) => {
    const attrs = (l.attributes || []).map((a) => `${a.shaderLocation}:${a.offset}:${a.format}`).join(',');
    return `stride=${l.arrayStride}|step=${l.stepMode || 'vertex'}|attrs=${attrs}`;
  }).join(';');
}

export function describeOffsets(offsets) {
  const entries = offsets instanceof Map ? [...offsets.entries()] : Object.entries(offsets || {});
  return entries.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0)).map(([k, v]) => `${k}=${v}`).join(',');
}

export function goldenEntry(id, composed) {
  const mat = composed._materialUboSpec;
  return {
    id,
    vertex_wgsl: composed._vertexWGSL,
    fragment_wgsl: composed._fragmentWGSL,
    fragment_key: composed._fragmentKey,
    mesh_bgl: describeBgl(composed._meshBGLDescriptor),
    shadow_bgl: describeBgl(composed._shadowBGLDescriptor),
    vertex_layouts: describeVertexLayouts(composed._vertexBufferLayouts),
    mesh_ubo_total: composed._meshUboSpec._totalBytes,
    mesh_ubo_body: composed._meshUboSpec._structBody,
    mesh_ubo_offsets: describeOffsets(composed._meshUboSpec._offsets),
    material_ubo_present: !!mat,
    material_ubo_total: mat ? mat._totalBytes : 0,
    material_ubo_body: mat ? mat._structBody : '',
    material_ubo_offsets: mat ? describeOffsets(mat._offsets) : '',
  };
}

// ── generic composer fixtures ────────────────────────────────────────────────

function genericMinimalFixture() {
  return {
    template: {
      _vertexTemplate: '/*SU*//*MU*/@vertex fn main(/*VP*/)->VertexOutput{/*VI*/return out;/*VD*/}',
      _fragmentTemplate: '/*SU*//*MU*/@fragment fn main()->vec4f{/*FB*/return vec4f(1.0);/*FI*/}',
      _baseMeshUboFields: [{ _name: 'world', _type: 'mat4x4<f32>' }],
      _baseVertexAttributes: [
        { _name: 'position', _type: 'vec3<f32>', _gpuFormat: 'float32x3', _arrayStride: 12 },
      ],
      _baseVaryings: [{ _name: 'vp', _type: 'vec3<f32>' }],
      _baseBindings: [],
    },
    fragments: [],
  };
}

function genericFullFixture(roStorage) {
  const visibilityVertex = 1;
  const visibilityFragment = 2;
  return {
    template: {
      _vertexTemplate:
        '/*SU*//*MU*//*VH*//*VD*//*VO*/@vertex fn main(/*VP*/)->VertexOutput{var out:VertexOutput;/*VR*/let x=0;/*VW*/x=x+1;/*VB*/return out;}',
      _fragmentTemplate:
        '/*SU*//*MU*//*FI*//*HF*//*FB*/@fragment fn main(input:FragmentInput)->@location(0) vec4f{/*SV*/var color=vec4f(0.0);/*AT*/color.a=1.0;/*AD*/color.rgb+=1.0;/*MF*/color.rgb+=2.0;/*BC*/color.b=3.0;/*IP_BEGIN*/color.g=4.0;/*IP_END*/return color;/*FA*/}',
      _baseMeshUboFields: [
        { _name: 'world', _type: 'mat4x4<f32>' },
        { _name: 'lc', _type: 'u32' },
        { _name: 'li', _type: 'array<vec4<u32>, 4>' },
      ],
      _baseMaterialUboFields: [
        { _name: 'env', _type: 'f32' },
        { _name: 'direct', _type: 'f32' },
        { _name: 'tint', _type: 'vec4<f32>' },
      ],
      _baseVertexAttributes: [
        { _name: 'position', _type: 'vec3<f32>', _gpuFormat: 'float32x3', _arrayStride: 12 },
        { _name: 'normal', _type: 'vec3<f32>', _gpuFormat: 'float32x3', _arrayStride: 12 },
      ],
      _baseVaryings: [
        { _name: 'vp', _type: 'vec3<f32>' },
        { _name: 'vn', _type: 'vec3<f32>' },
      ],
      _baseBindings: [
        { _name: 'mat', _type: { _kind: 'uniform-buffer' }, _visibility: visibilityFragment },
        { _name: 'dT', _type: { _kind: 'texture', _textureType: 'texture_2d<f32>' }, _visibility: visibilityFragment },
        { _name: 'dS', _type: { _kind: 'sampler', _samplerType: 'sampler' }, _visibility: visibilityFragment },
      ],
      _baseVertexBindings: [
        { _name: 'up', _type: { _kind: 'uniform-buffer' }, _visibility: visibilityVertex },
      ],
    },
    fragments: [
      {
        _id: 'beta',
        _dependencies: ['alpha'],
        _uboFields: [{ _name: 'betaParams', _type: 'vec4<f32>' }],
        _bindings: [
          { _name: 'bTex', _type: { _kind: 'texture', _textureType: 'texture_2d<f32>' }, _visibility: visibilityFragment },
          { _name: 'bSmp', _type: { _kind: 'sampler', _samplerType: 'sampler' }, _visibility: visibilityFragment },
        ],
        _varyings: [{ _name: 'bV', _type: 'vec2<f32>' }],
        _vertexAttributes: [{ _name: 'uv', _type: 'vec2<f32>', _gpuFormat: 'float32x2', _arrayStride: 8 }],
        _helperFunctions: 'fn betaHelper(){}',
        _fragmentSlots: { AD: 'beta_ad();', BC: 'beta_bc();' },
      },
      {
        _id: 'gamma',
        _uboFields: [
          { _name: 'gammaFlag', _type: 'i32' },
          { _name: 'gammaArr', _type: 'array<vec4<u32>, 3>' },
        ],
        _vertexAttributes: [
          { _name: 'extra', _type: 'vec2<f32>', _gpuFormat: 'float32x2', _arrayStride: 8, _bufferGroup: 'grp', _offset: 0 },
          { _name: 'extra2', _type: 'vec2<f32>', _gpuFormat: 'float32x2', _arrayStride: 8, _bufferGroup: 'grp', _offset: 8 },
        ],
        _pipelineVertexBuffers: (nextLoc) => ({
          _buffers: [{
            arrayStride: 16,
            stepMode: 'instance',
            attributes: [{ shaderLocation: nextLoc, offset: 0, format: 'float32x4' }],
          }],
          _nextLoc: nextLoc + 1,
        }),
        _bindings: [
          { _name: 'shadowData', _type: { _kind: 'uniform-buffer' }, _group: 'shadow', _visibility: visibilityFragment },
          { _name: 'sTex', _type: { _kind: 'storage-texture', _access: 'write', _gpuAccess: 'write-only', _format: 'rgba8unorm' }, _visibility: visibilityFragment },
          roStorage.createReadOnlyStorageBinding('roData', visibilityFragment),
        ],
        _helperFunctions: 'fn gammaHelper(){}',
        _fragmentSlots: { MF: 'gamma_mf();', IP_BEGIN: 'gamma_ip();' },
      },
      {
        _id: 'alpha',
        _vertexAttributes: [{ _name: 'uv', _type: 'vec2<f32>', _gpuFormat: 'float32x2', _arrayStride: 8 }],
        _varyings: [{ _name: 'aV', _type: 'f32' }],
        _vertexSlots: { VB: 'alpha_vb();' },
        _vertexHelperFunctions: 'fn alphaVertexHelper(){}',
        _vertexBindings: [{ _name: 'up2', _type: { _kind: 'uniform-buffer' }, _visibility: visibilityVertex }],
        _vertexBuiltins: [{ _name: 'vid', _builtin: 'vertex_index', _type: 'u32' }],
        _helperFunctions: 'fn alphaHelper(){}',
        _fragmentSlots: { SV: 'alpha_sv();' },
      },
      {
        _id: 'delta',
        _bindings: [
          { _name: 'depthTex', _type: { _kind: 'texture', _textureType: 'texture_depth_2d' }, _visibility: visibilityFragment },
          { _name: 'countTex', _type: { _kind: 'texture', _textureType: 'texture_2d<u32>' }, _visibility: visibilityFragment },
          { _name: 'cubeTex', _type: { _kind: 'texture', _textureType: 'texture_cube<f32>' }, _visibility: visibilityFragment },
          { _name: 'arrayTex', _type: { _kind: 'texture', _textureType: 'texture_2d_array<f32>' }, _visibility: visibilityFragment },
          { _name: 'depthArrayTex', _type: { _kind: 'texture', _textureType: 'texture_depth_2d_array' }, _visibility: visibilityFragment },
          { _name: 'volumeTex', _type: { _kind: 'texture', _textureType: 'texture_3d<f32>' }, _visibility: visibilityFragment },
          { _name: 'unfilterableTex', _type: { _kind: 'texture', _textureType: 'texture_2d<f32>', _sampleType: 'unfilterable-float' }, _visibility: visibilityFragment },
          { _name: 'nonFilterSmp', _type: { _kind: 'sampler', _samplerType: 'sampler_non_filtering' }, _visibility: visibilityFragment },
          { _name: 'compSmp', _type: { _kind: 'sampler', _samplerType: 'sampler_comparison' }, _visibility: visibilityFragment },
        ],
        _fragmentSlots: { SV: 'delta_sv();', BC: 'delta_bc();' },
      },
    ],
  };
}

export function buildGenericFixtures(upstream) {
  return {
    generic_minimal: genericMinimalFixture(),
    generic_full: genericFullFixture(upstream.roStorage),
  };
}

// ── Standard material cases ──────────────────────────────────────────────────

export function standardCases(stdFlags) {
  const HAS_DIFFUSE_TEXTURE = stdFlags.HAS_DIFFUSE_TEXTURE;
  const DISABLE_LIGHTING = stdFlags.DISABLE_LIGHTING;
  const DOUBLE_SIDED = stdFlags.DOUBLE_SIDED;
  const MATERIAL_ALPHA_BLEND = stdFlags.MATERIAL_ALPHA_BLEND;
  const STD_HAS_UV_TRANSFORM = 1 << 23;
  return [
    { id: 'std_plain', features: 0, uvTransform: false, lights: 16 },
    { id: 'std_unlit', features: DISABLE_LIGHTING, uvTransform: false, lights: 16 },
    { id: 'std_diffuse', features: HAS_DIFFUSE_TEXTURE, uvTransform: false, lights: 16 },
    { id: 'std_diffuse_unlit', features: HAS_DIFFUSE_TEXTURE | DISABLE_LIGHTING, uvTransform: false, lights: 16 },
    { id: 'std_diffuse_nocull', features: HAS_DIFFUSE_TEXTURE | DOUBLE_SIDED, uvTransform: false, lights: 16 },
    { id: 'std_diffuse_alpha', features: HAS_DIFFUSE_TEXTURE | MATERIAL_ALPHA_BLEND, uvTransform: false, lights: 16 },
    { id: 'std_diffuse_uvtx', features: HAS_DIFFUSE_TEXTURE | STD_HAS_UV_TRANSFORM, uvTransform: true, lights: 16 },
    { id: 'std_diffuse_uvtx_alpha', features: HAS_DIFFUSE_TEXTURE | STD_HAS_UV_TRANSFORM | MATERIAL_ALPHA_BLEND, uvTransform: true, lights: 16 },
    { id: 'std_plain_lights20', features: 0, uvTransform: false, lights: 20 },
    {
      id: 'std_diffuse_uvtx_nocull_alpha_lights20',
      features: HAS_DIFFUSE_TEXTURE | STD_HAS_UV_TRANSFORM | DOUBLE_SIDED | MATERIAL_ALPHA_BLEND,
      uvTransform: true,
      lights: 20,
    },
  ];
}

function composeStandard(upstream, spec) {
  const { stdPipeline, stdUv, stdCube, lightTypes } = upstream;
  lightTypes.setMaxLights(spec.lights);
  try {
    const fragments = [];
    if (spec.uvTransform) fragments.push(stdUv.stdUvTransformExt._frag(spec.features, 0, null));
    if (spec.cubeReflection) fragments.push(stdCube.createStdCubeReflectionFragment());
    if (spec.thinColor !== undefined) fragments.push(upstream.thinInstance.createThinInstanceFragment(spec.thinColor));
    return stdPipeline.composeStandardShader(spec.features, spec.meshFeatures ?? 0, fragments, '', null, undefined);
  } finally {
    lightTypes.setMaxLights(16);
  }
}

// ── PBR material cases ───────────────────────────────────────────────────────

function defaultPbrMat() {
  return { alpha: 1, doubleSided: false, alphaBlend: false };
}

export function pbrCaseSpecs() {
  return [
    { id: 'pbr_factor_nolight', build: () => ({ mat: defaultPbrMat(), lightMode: 0 }) },
    { id: 'pbr_factor_directional', build: () => ({ mat: defaultPbrMat(), lightMode: 1, singleType: 'directional' }) },
    { id: 'pbr_factor_hemispheric', build: () => ({ mat: defaultPbrMat(), lightMode: 1, singleType: 'hemispheric' }) },
    { id: 'pbr_factor_point', build: () => ({ mat: defaultPbrMat(), lightMode: 1, singleType: 'point' }) },
    { id: 'pbr_factor_spot', build: () => ({ mat: defaultPbrMat(), lightMode: 1, singleType: 'spot' }) },
    { id: 'pbr_multi', build: () => ({ mat: defaultPbrMat(), lightMode: 2 }) },
    { id: 'pbr_basecolor_factor', build: () => ({ mat: { ...defaultPbrMat(), baseColorFactor: [0.8, 0.6, 0.4, 1] }, lightMode: 2 }) },
    { id: 'pbr_textures_base_orm', build: () => ({ mat: { ...defaultPbrMat(), baseColorTexture: {}, ormTexture: {} }, lightMode: 2 }) },
    { id: 'pbr_texture_base_only', build: () => ({ mat: { ...defaultPbrMat(), baseColorTexture: {} }, lightMode: 1, singleType: 'directional' }) },
    { id: 'pbr_texture_orm_only', build: () => ({ mat: { ...defaultPbrMat(), ormTexture: {} }, lightMode: 1, singleType: 'point' }) },
    { id: 'pbr_normal', build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {} }, lightMode: 2 }) },
    {
      id: 'pbr_all_base_textures',
      build: () => ({ mat: { ...defaultPbrMat(), baseColorTexture: {}, ormTexture: {}, normalTexture: {}, emissiveTexture: {} }, lightMode: 2 }),
    },
    { id: 'pbr_emissive_color', build: () => ({ mat: defaultPbrMat(), emissive: true, lightMode: 2 }) },
    { id: 'pbr_emissive_texture', build: () => ({ mat: { ...defaultPbrMat(), emissiveTexture: {} }, lightMode: 2 }) },
    {
      id: 'pbr_emissive_both',
      build: () => ({ mat: { ...defaultPbrMat(), emissiveTexture: {} }, emissive: true, lightMode: 2 }),
    },
    { id: 'pbr_alpha_test', build: () => ({ mat: defaultPbrMat(), alphaCutoff: 0.5, lightMode: 2 }) },
    { id: 'pbr_alpha_blend', build: () => ({ mat: { ...defaultPbrMat(), alpha: 0.5, alphaBlend: true }, lightMode: 2 }) },
    { id: 'pbr_alpha_auto_blend', build: () => ({ mat: { ...defaultPbrMat(), alpha: 0.5 }, lightMode: 2 }) },
    { id: 'pbr_alpha_blend_and_cutoff', build: () => ({ mat: { ...defaultPbrMat(), alpha: 0.5, alphaBlend: true }, alphaCutoff: 0.3, lightMode: 2 }) },
    { id: 'pbr_double_sided', build: () => ({ mat: { ...defaultPbrMat(), doubleSided: true }, lightMode: 2 }) },
    { id: 'pbr_uv_transform', build: () => ({ mat: { ...defaultPbrMat(), baseColorTexture: {} }, uvTransform: true, lightMode: 2 }) },
    {
      id: 'pbr_uv_transform_emissive',
      build: () => ({ mat: { ...defaultPbrMat(), baseColorTexture: {}, emissiveTexture: {} }, uvTransform: true, lightMode: 2 }),
    },
    {
      id: 'pbr_combined',
      build: () => ({
        mat: {
          alpha: 1,
          alphaBlend: false,
          doubleSided: true,
          baseColorFactor: [0.9, 0.8, 0.7, 1],
          baseColorTexture: {},
          ormTexture: {},
          normalTexture: {},
          emissiveTexture: {},
        },
        emissive: true,
        alphaCutoff: 0.45,
        uvTransform: true,
        lightMode: 2,
      }),
    },
    { id: 'pbr_multi_lights20', build: () => ({ mat: defaultPbrMat(), lightMode: 2, lights: 20 }) },
  ];
}

function composePbr(upstream, spec) {
  const { pbrCompose, pbrTemplateExt, pbrFlags, setEmissive, setAlphaCutoff, enableUv, multiLight, singleLight, cotangent, lightTypes, pbrMaterial, tm, flatNormal, tangentNormal, thinInstance } = upstream;
  const mat = spec.mat;
  if (spec.emissive) setEmissive.setPbrEmissive(mat, [0.25, 0.5, 0.75]);
  if (spec.alphaCutoff !== undefined) setAlphaCutoff.setPbrAlphaCutoff(mat, spec.alphaCutoff);
  if (spec.uvTransform) enableUv.enableMaterialUvTransform(mat);
  // Upstream createPbrMaterial installs the fallback resolver / build group;
  // feature computation and shader composition only read the plain fields.
  void pbrMaterial;
  const { features, features2 } = pbrFlags._computePbrMaterialFeatures(mat);
  const lights = spec.lights ?? 16;
  lightTypes.setMaxLights(lights);
  try {
    const single = spec.lightMode === 1 ? singleLight[spec.singleType] : null;
    const composer = pbrCompose.createPbrComposer({
      _singleLightWGSL: single ? single.SINGLE_LIGHT_STRUCTS : '',
      _getSingleLightBlock: single ? () => single.getSingleLightBlock() : null,
      _multiLightWGSL: multiLight.MULTI_LIGHT_STRUCTS() + multiLight.COMPUTE_PBR_LIGHT,
      _multiLightLoop: multiLight.getMultiLightLoop(),
      _tm: spec.toneMap ? tm.StandardToneMapping : undefined,
      _fogHelper: '',
      _fogBlock: '',
      _createPbrTemplateExt: pbrTemplateExt.createPbrTemplateExt,
      _flatNormalWgsl: flatNormal.FLAT_NORMAL_WGSL,
      _tangentNormal: tangentNormal,
      _cotangentNormal: cotangent,
      _specGloss: undefined,
      _createPbrShadowFragment: null,
      _shadowLights: [],
      _createThinInstanceFragment: (hasColor) => thinInstance.createThinInstanceFragment(hasColor),
    });
    return composer(
      features,
      features2,
      spec.meshFeatures ?? 0,
      (spec.hasEnv ? (1 << 2) : 0) | (spec.toneMap ? (1 << 4) : 0),
      spec.lightMode,
      spec.singleType ?? '',
      '',
      undefined,
      '',
      spec.uv2Mask ?? 0,
      0,
      undefined,
    );
  } finally {
    lightTypes.setMaxLights(16);
  }
}


export function s5StandardCases() {
  const CUBE = 1 << 17;
  const D = 1;
  const UV = 1 << 23;
  const UNLIT = 1 << 14;
  return [
    { id: 'std_cube_only', features: CUBE, uvTransform: false, cubeReflection: true, lights: 16 },
    { id: 'std_cube_diffuse', features: D | CUBE, uvTransform: false, cubeReflection: true, lights: 16 },
    { id: 'std_cube_uvtx_only', features: UV | CUBE, uvTransform: true, cubeReflection: true, lights: 16 },
    { id: 'std_cube_diffuse_uvtx', features: D | UV | CUBE, uvTransform: true, cubeReflection: true, lights: 16 },
    { id: 'std_cube_unlit', features: UNLIT | CUBE, uvTransform: false, cubeReflection: true, lights: 16 },
  ];
}

export function s5PbrCaseSpecs() {
  return [
    { id: 'pbr_ibl_nolight', build: () => ({ mat: defaultPbrMat(), hasEnv: true, lightMode: 0 }) },
    { id: 'pbr_ibl_multi', build: () => ({ mat: defaultPbrMat(), hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_directional', build: () => ({ mat: defaultPbrMat(), hasEnv: true, lightMode: 1, singleType: 'directional' }) },
    { id: 'pbr_ibl_normal', build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {} }, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_normal_emissive', build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {}, emissiveTexture: {} }, emissive: true, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_alpha_blend', build: () => ({ mat: { ...defaultPbrMat(), alpha: 0.5, alphaBlend: true }, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_alpha_auto', build: () => ({ mat: { ...defaultPbrMat(), alpha: 0.4 }, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_alpha_test', build: () => ({ mat: defaultPbrMat(), alphaCutoff: 0.5, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_uv_transform', build: () => ({ mat: { ...defaultPbrMat(), baseColorTexture: {} }, uvTransform: true, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_ibl_double_sided', build: () => ({ mat: { ...defaultPbrMat(), doubleSided: true }, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_tonemap_only_no_ibl', build: () => ({ mat: defaultPbrMat(), toneMap: true, lightMode: 2 }) },
    { id: 'pbr_ibl_tonemap', build: () => ({ mat: defaultPbrMat(), hasEnv: true, toneMap: true, lightMode: 2 }) },
    { id: 'pbr_ibl_tonemap_alpha_blend', build: () => ({ mat: { ...defaultPbrMat(), alpha: 0.5, alphaBlend: true }, hasEnv: true, toneMap: true, lightMode: 2 }) },
    { id: 'pbr_ibl_tonemap_combined', build: () => ({ mat: { alpha: 0.8, alphaBlend: true, doubleSided: true, baseColorFactor: [0.9, 0.8, 0.7, 1], baseColorTexture: {}, ormTexture: {}, normalTexture: {}, emissiveTexture: {} }, emissive: true, alphaCutoff: 0.3, uvTransform: true, hasEnv: true, toneMap: true, lightMode: 2 }) },
    { id: 'pbr_ibl_lights20', build: () => ({ mat: defaultPbrMat(), hasEnv: true, lightMode: 2, lights: 20 }) },
  ];
}


// Composes with upstream createPbrTemplate directly for cases where moonbaby's
// S6 spec deliberately passes an _ext template option that upstream pbr-compose's
// `needsExt` gate would otherwise skip. All template/fragment text and layouts
// still come from pinned upstream modules and composer.
function composePbrWithTemplateOverrides(upstream, input, templateOverrides) {
  const { pbrTemplateExt, pbrFlags, setEmissive, setAlphaCutoff, enableUv, multiLight, singleLight, cotangent, lightTypes, flatNormal, tangentNormal, thinInstance, pbrTemplate, composer } = upstream;
  const mat = input.mat;
  if (input.emissive) setEmissive.setPbrEmissive(mat, [0.25, 0.5, 0.75]);
  if (input.alphaCutoff !== undefined) setAlphaCutoff.setPbrAlphaCutoff(mat, input.alphaCutoff);
  if (input.uvTransform) enableUv.enableMaterialUvTransform(mat);
  const { features, features2 } = pbrFlags._computePbrMaterialFeatures(mat);
  const lights = input.lights ?? 16;
  lightTypes.setMaxLights(lights);
  try {
    const lightMode = input.lightMode;
    const single = lightMode === 1 ? singleLight[input.singleType] : null;
    const sceneFeatures = (input.hasEnv ? (1 << 2) : 0) | (input.toneMap ? (1 << 4) : 0);
    const meshFeatures = input.meshFeatures ?? 0;
    const uv2Mask = input.uv2Mask ?? 0;
    const hasNormal = (features & (1 << 0)) !== 0 && (meshFeatures & (1 << 0)) !== 0;
    const hasCotangent = (features & (1 << 0)) !== 0 && !hasNormal;
    const _hasAnyNormal = hasNormal || hasCotangent;
    const _hasUvTransform = (features2 & (1 << 9)) !== 0;
    const _hasVertexColor = (meshFeatures & (1 << 6)) !== 0;
    const _hasUv2 = (features2 & (1 << 11)) !== 0 && (meshFeatures & (1 << 7)) !== 0;
    const ext = input.extOverride !== undefined ? input.extOverride : (_hasUvTransform || _hasVertexColor || _hasUv2 ? pbrTemplateExt.createPbrTemplateExt({
      _hasUvTransform, _hasVertexColor, _hasUv2, _uv2Mask: uv2Mask, _features2: features2,
      _hasAnyNormal, _hasEmissiveTexture: (features & (1 << 1)) !== 0, _hasSpecGloss: false,
    }) : undefined);
    const template = pbrTemplate.createPbrTemplate({
      _hasSingleLight: lightMode === 1,
      _hasMultiLight: lightMode === 2,
      _singleLightWGSL: single ? single.SINGLE_LIGHT_STRUCTS : '',
      _singleLightBlock: lightMode === 1 && single ? single.getSingleLightBlock() : '',
      _multiLightWGSL: multiLight.MULTI_LIGHT_STRUCTS() + multiLight.COMPUTE_PBR_LIGHT,
      _multiLightLoop: multiLight.getMultiLightLoop(),
      _tangentNormal: hasNormal ? tangentNormal : undefined,
      _cotangentNormal: hasCotangent ? cotangent : undefined,
      _flatGeometricNormal: !_hasAnyNormal && (meshFeatures & (1 << 10)) !== 0,
      _flatNormalWgsl: flatNormal.FLAT_NORMAL_WGSL,
      _hasEmissiveTexture: (features & (1 << 1)) !== 0,
      _specGloss: undefined,
      _hasDoubleSided: (features & (1 << 8)) !== 0,
      _hasTonemap: (sceneFeatures & (1 << 4)) !== 0,
      _fogHelper: '',
      _fogBlock: '',
      _toneMappingHelpers: input.toneMap ? upstream.tm.StandardToneMapping.helpersWGSL : '',
      _toneMappingCall: input.toneMap ? upstream.tm.StandardToneMapping.callWGSL : undefined,
      _hasAlphaBlend: (features & (1 << 6)) !== 0,
      _hasSpecularAA: (features & (1 << 17)) !== 0,
      _hasGammaAlbedo: false,
      _hasBaseColorFactor: (features2 & (1 << 12)) !== 0,
      _hasMorph: false,
      _hasOcclusion: (features & (1 << 15)) !== 0 && (features2 & (1 << 10)) === 0,
      _hasEmissiveColor: (features & (1 << 21)) !== 0,
      _hasReflectanceExt: (features2 & (1 << 10)) !== 0,
      _hasIbl: (sceneFeatures & (1 << 2)) !== 0,
      _ext: ext,
      _noColorOutput: false,
      _esmShadowOutput: false,
      _esmShadowDepthCode: '',
      ...templateOverrides,
    });
    const fragCtx = {
      _sceneFeatures: sceneFeatures,
      _lightMode: lightMode,
      _features: features,
      _features2: features2,
      _pi: 0,
      _meshFeatures: meshFeatures,
      _uv2Mask: _hasUv2 ? uv2Mask : 0,
      _hasIbl: (sceneFeatures & (1 << 2)) !== 0,
      _hasAnyNormal,
      _hasSpecularAA: (features & (1 << 17)) !== 0,
    };
    const frags = [];
    for (const regExt of pbrFlags._getPbrExts().values()) {
      if (regExt.frag) {
        const fr = regExt.frag(fragCtx);
        if (fr) frags.push(fr);
      }
    }
    if (input.reflectanceUv0Split) {
      for (let i = 0; i < frags.length; i++) {
        if (frags[i]._id === 'reflectance') frags[i] = s6ReflectanceUv0SplitFragment(upstream);
      }
    }
    if (input.reflectanceUv0NoTx) {
      for (const f of frags) {
        if (f._id === 'reflectance') {
          const replaced = s6ReflectanceUv0SplitFragment(upstream, false);
          replaced._fragmentSlots = { ...replaced._fragmentSlots, AT: replaced._fragmentSlots.AT.replace('occlUV', 'input.uv') };
          Object.assign(f, replaced);
        }
      }
    }
    if (input.reflectanceUv2Tx) {
      for (const f of frags) {
        if (f._id === 'reflectance') {
          f._fragmentSlots = { ...f._fragmentSlots, AT: f._fragmentSlots.AT.replace('input.uv2', 'occlUV') };
        }
      }
    }
    if (meshFeatures & (1 << 4)) frags.push(thinInstance.createThinInstanceFragment((meshFeatures & (1 << 5)) !== 0));
    const composed = frags.reduce((shader, fragment) => fragment._pc ? fragment._pc(shader) : shader, composer.composeShader(template, frags));
    return composed;
  } finally {
    lightTypes.setMaxLights(16);
  }
}

function s6NormalScaleOnlyExt(upstream) {
  return upstream.pbrTemplateExt.createPbrTemplateExt({
    _hasUvTransform: false, _hasVertexColor: false, _hasUv2: false, _uv2Mask: 0,
    _features2: 0, _hasAnyNormal: true, _hasEmissiveTexture: false, _hasSpecGloss: false,
  });
}

function s6Uv2OcclusionTxExt(upstream) {
  const t = upstream.pbrTemplateExt.createPbrTemplateExt;
  const base = t({ _hasUvTransform: true, _hasVertexColor: false, _hasUv2: true, _uv2Mask: 32, _features2: (1 << 9), _hasAnyNormal: false, _hasEmissiveTexture: false, _hasSpecGloss: false });
  const uv2Orm = t({ _hasUvTransform: true, _hasVertexColor: false, _hasUv2: true, _uv2Mask: 2, _features2: (1 << 9), _hasAnyNormal: false, _hasEmissiveTexture: false, _hasSpecGloss: false });
  // Extract upstream's exact txfUV(input.uv2, ...) declaration for a UV2-bound channel.
  const ormDecl = uv2Orm.fragmentPrelude.split(';').filter((s) => s.includes('ormUV=')).map((s) => s + ';').join('');
  const occlDecl = ormDecl.replace(/ormUV/g, 'occlUV');
  const occlFields = uv2Orm.extraMaterialUboFields
    .filter((f) => f._name.startsWith('ormUV'))
    .map((f) => ({ _name: f._name.replace(/^orm/, 'occl'), _type: f._type }));
  return {
    ...base,
    extraMaterialUboFields: [...base.extraMaterialUboFields, ...occlFields],
    fragmentPrelude: base.fragmentPrelude + occlDecl,
    occlusionOverride: base.occlusionOverride.replace('input.uv2', 'occlUV'),
  };
}

function s6OcclusionBindings(upstream) {
  const uv2 = upstream.pbrTemplateExt.createPbrTemplateExt({
    _hasUvTransform: false, _hasVertexColor: false, _hasUv2: true, _uv2Mask: 32,
    _features2: 0, _hasAnyNormal: false, _hasEmissiveTexture: false, _hasSpecGloss: false,
  });
  return uv2.extraBindings;
}

function s6Uv0OcclusionSplitExt(upstream) {
  const base = upstream.pbrTemplateExt.createPbrTemplateExt({
    _hasUvTransform: true, _hasVertexColor: false, _hasUv2: false, _uv2Mask: 0,
    _features2: (1 << 28), _hasAnyNormal: false, _hasEmissiveTexture: false, _hasSpecGloss: false,
  });
  return {
    ...base,
    extraBindings: [...base.extraBindings, ...s6OcclusionBindings(upstream)],
    occlusionOverride: base.occlusionOverride.replace(
      'textureSample(ormTexture, ormSampler, occlUV)',
      'textureSample(occlusionTexture, occlusionSampler_, occlUV)',
    ),
  };
}

function s6Uv0MrUv2Ext(upstream) {
  const base = upstream.pbrTemplateExt.createPbrTemplateExt({
    _hasUvTransform: false, _hasVertexColor: false, _hasUv2: true, _uv2Mask: 2,
    _features2: (1 << 28), _hasAnyNormal: false, _hasEmissiveTexture: false, _hasSpecGloss: false,
  });
  const uv2 = upstream.pbrTemplateExt.createPbrTemplateExt({
    _hasUvTransform: false, _hasVertexColor: false, _hasUv2: true, _uv2Mask: 32,
    _features2: 0, _hasAnyNormal: false, _hasEmissiveTexture: false, _hasSpecGloss: false,
  });
  return {
    ...base,
    extraBindings: [...base.extraBindings, ...s6OcclusionBindings(upstream)],
    occlusionOverride: uv2.occlusionOverride.replace('input.uv2', 'input.uv'),
  };
}

function s6ReflectanceUv0SplitFragment(upstream, includeBindings = true) {
  const f = upstream.reflectance.createReflectanceFragment(false, false, false, false, false, true, false);
  return {
    ...f,
    _bindings: includeBindings ? [...f._bindings, ...s6OcclusionBindings(upstream)] : f._bindings,
    _fragmentSlots: {
      ...f._fragmentSlots,
      AT: f._fragmentSlots.AT.replace(
        'textureSample(ormTexture,ormSampler,occlUV)',
        'textureSample(occlusionTexture, occlusionSampler_, occlUV)',
      ),
    },
  };
}

export function s6StandardCases() {
  return [
    { id: 'std_thin_matrix', features: 0, uvTransform: false, lights: 16, thinColor: false },
    { id: 'std_thin_color', features: 0, uvTransform: false, lights: 16, thinColor: true },
  ];
}

export function s6PbrCaseSpecs() {
  const MSH_HAS_TANGENTS = 1 << 0;
  const MSH_THIN = 1 << 4;
  const MSH_INSTANCE_COLOR = 1 << 5;
  const MSH_VERTEX_COLOR = 1 << 6;
  const MSH_UV2 = 1 << 7;
  const MSH_FLAT_NORMAL = 1 << 10;
  return [
    { id: 'pbr_s6_vertex_color', build: () => ({ mat: defaultPbrMat(), lightMode: 2, meshFeatures: MSH_VERTEX_COLOR }) },
    { id: 'pbr_s6_flat_normal', build: () => ({ mat: defaultPbrMat(), lightMode: 2, meshFeatures: MSH_FLAT_NORMAL }) },
    {
      id: 'pbr_s6_tangent_normal',
      build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {} }, lightMode: 2, meshFeatures: MSH_HAS_TANGENTS }),
    },
    {
      id: 'pbr_s6_uv2_occlusion',
      build: () => ({
        mat: { ...defaultPbrMat(), _uv2Mask: 32 },
        lightMode: 2,
        meshFeatures: MSH_UV2,
        uv2Mask: 32,
      }),
    },
    {
      id: 'pbr_s6_uv2_basecolor_color',
      build: () => ({
        mat: { ...defaultPbrMat(), _uv2Mask: 1, baseColorTexture: {} },
        lightMode: 2,
        meshFeatures: MSH_UV2 | MSH_VERTEX_COLOR,
        uv2Mask: 1,
      }),
    },
    {
      id: 'pbr_s6_occl_split',
      custom: (upstream, spec) => {
        const input = { ...spec.build(), extOverride: s6Uv0OcclusionSplitExt(upstream) };
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({
        mat: { ...defaultPbrMat(), baseColorTexture: {}, occlusionTexture: {} },
        uvTransform: true,
        lightMode: 2,
      }),
    },
    {
      id: 'pbr_s6_occlusion_uv0_mr_uv2',
      custom: (upstream, spec) => {
        const input = { ...spec.build(), extOverride: s6Uv0MrUv2Ext(upstream) };
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({
        mat: { ...defaultPbrMat(), occlusionTexture: {}, _uv2Mask: 2, occlusionTexCoord: 0 },
        lightMode: 2, meshFeatures: MSH_UV2, uv2Mask: 2,
      }),
    },
    { id: 'pbr_s6_specular_aa', build: () => ({ mat: { ...defaultPbrMat(), enableSpecularAA: true }, lightMode: 2 }) },
    { id: 'pbr_s6_unlit', build: () => ({ mat: { ...defaultPbrMat(), _unlit: true }, lightMode: 2 }) },
    { id: 'pbr_s6_unlit_ibl', build: () => ({ mat: { ...defaultPbrMat(), _unlit: true }, hasEnv: true, lightMode: 2 }) },
    { id: 'pbr_s6_thin_matrix', build: () => ({ mat: defaultPbrMat(), lightMode: 2, meshFeatures: MSH_THIN }) },
    {
      id: 'pbr_s6_thin_color',
      build: () => ({ mat: defaultPbrMat(), lightMode: 2, meshFeatures: MSH_THIN | MSH_INSTANCE_COLOR }),
    },
    // S6 spec: thin instances with tangents use cotangent normal. Upstream's
    // composer chooses cotangent when MSH_HAS_TANGENTS is absent, so feed that
    // layout to upstream and compare against our thin+tangent compose result.
    {
      id: 'pbr_s6_thin_tangent_cotangent',
      build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {} }, lightMode: 2, meshFeatures: MSH_THIN }),
    },
    // S6 spec: normalTexture.scale is honored even without UV2/UVtx/vertexColor.
    {
      id: 'pbr_s6_normal_scale_only',
      custom: (upstream, spec) => {
        const input = { ...spec.build(), extOverride: s6NormalScaleOnlyExt(upstream) };
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {}, normalTextureScale: 0.5 }, lightMode: 2 }),
    },
    // S6 spec: fractional occlusionTexture.strength uses upstream reflectance fragment.
    {
      id: 'pbr_s6_occlusion_strength',
      build: () => ({ mat: { ...defaultPbrMat(), ormTexture: {}, occlusionStrength: 0.4, _occlStrengthMix: true }, lightMode: 2 }),
    },
    {
      id: 'pbr_s6_occlusion_strength_ibl',
      build: () => ({ mat: { ...defaultPbrMat(), ormTexture: {}, occlusionStrength: 0.35, _occlStrengthMix: true }, hasEnv: true, lightMode: 2 }),
    },
    {
      id: 'pbr_s6_occlusion_strength_split',
      custom: (upstream, spec) => {
        const input = { ...spec.build(), reflectanceUv0Split: true };
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({
        mat: { ...defaultPbrMat(), baseColorTexture: {}, occlusionTexture: {}, occlusionStrength: 0.6, _occlStrengthMix: true },
        uvTransform: true, lightMode: 2,
      }),
    },
    {
      id: 'pbr_s6_occlusion_strength_uv0_mr_uv2',
      custom: (upstream, spec) => {
        const input = { ...spec.build(), extOverride: s6Uv0MrUv2Ext(upstream), reflectanceUv0NoTx: true };
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({
        mat: { ...defaultPbrMat(), occlusionTexture: {}, occlusionStrength: 0.6, _occlStrengthMix: true, _uv2Mask: 2, occlusionTexCoord: 0 },
        lightMode: 2, meshFeatures: MSH_UV2, uv2Mask: 2,
      }),
    },
    {
      id: 'pbr_s6_occlusion_strength_uv2',
      build: () => ({
        mat: { ...defaultPbrMat(), occlusionStrength: 0.5, _occlStrengthMix: true, _uv2Mask: 32, occlusionTexCoord: 1 },
        lightMode: 2, meshFeatures: MSH_UV2, uv2Mask: 32,
      }),
    },
    {
      id: 'pbr_s6_occlusion_strength_uv2_tx',
      custom: (upstream, spec) => {
        const input = spec.build();
        input.extOverride = s6Uv2OcclusionTxExt(upstream);
        input.reflectanceUv2Tx = true;
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({
        mat: { ...defaultPbrMat(), occlusionStrength: 0.55, _occlStrengthMix: true, _uv2Mask: 32, occlusionTexCoord: 1 },
        uvTransform: true, lightMode: 2, meshFeatures: MSH_UV2, uv2Mask: 32,
      }),
    },
    {
      id: 'pbr_s6_uv2_occlusion_tx',
      custom: (upstream, spec) => {
        const input = spec.build();
        input.extOverride = s6Uv2OcclusionTxExt(upstream);
        return composePbrWithTemplateOverrides(upstream, input, {});
      },
      build: () => ({
        mat: { ...defaultPbrMat(), _uv2Mask: 32, occlusionTexCoord: 1 },
        uvTransform: true, lightMode: 2, meshFeatures: MSH_UV2, uv2Mask: 32,
      }),
    },
  ];
}


// ── S8 morph / skeleton WGSL golden cases ────────────────────────────────────

export function composePbrS8Raw(upstream, input) {
  const { pbrCompose, pbrTemplateExt, pbrFlags, multiLight, lightTypes, flatNormal, tangentNormal, cotangent, thinInstance, pbrMorph, pbrSkel } = upstream;
  pbrFlags._registerPbrExt(pbrMorph.pbrExt);
  pbrFlags._registerPbrExt(pbrSkel.pbrExt);
  const mat = input.mat ?? { alpha: 1, doubleSided: false, alphaBlend: false };
  const { features, features2 } = pbrFlags._computePbrMaterialFeatures(mat);
  const f2 = (features2 | (input.features2Extra ?? 0));
  const lightMode = input.lightMode ?? 0;
  const singleType = input.singleType ?? '';
  const meshFeatures = input.meshFeatures ?? 0;
  const lights = input.lights ?? 16;
  lightTypes.setMaxLights(lights);
  try {
    const esmCode = (f2 & 65536) ? upstream.pbrEsmView.createPbrEsmShadowMaterialView({ _renderFeatures: { features, features2: f2 } }, {})._esmShadowDepthCode : '';
  const single = lightMode === 1 ? upstream.singleLight[singleType] : null;
    const composer = pbrCompose.createPbrComposer({
      _singleLightWGSL: single ? single.SINGLE_LIGHT_STRUCTS : '',
      _getSingleLightBlock: single ? () => single.getSingleLightBlock() : null,
      _multiLightWGSL: multiLight.MULTI_LIGHT_STRUCTS() + multiLight.COMPUTE_PBR_LIGHT,
      _multiLightLoop: multiLight.getMultiLightLoop(),
      _tm: undefined,
      _fogHelper: '',
      _fogBlock: '',
      _createPbrTemplateExt: pbrTemplateExt.createPbrTemplateExt,
      _flatNormalWgsl: flatNormal.FLAT_NORMAL_WGSL,
      _tangentNormal: tangentNormal,
      _cotangentNormal: cotangent,
      _specGloss: undefined,
      _createPbrShadowFragment: null,
      _shadowLights: [],
      _createThinInstanceFragment: (hasColor) => thinInstance.createThinInstanceFragment(hasColor),
    });
    return composer(
      features, f2, meshFeatures, input.sceneFeatures ?? 0, lightMode, singleType,
      esmCode,
      undefined, '', input.uv2Mask ?? 0, 0, undefined,
    );
  } finally {
    lightTypes.setMaxLights(16);
  }
}

function composeStdS8Raw(upstream, input) {
  const { stdPipeline, stdFlags, morphCore, stdSkel, thinInstance, stdEsmView } = upstream;
  // Always register stdSkeletonExt so sortedExts shape is upstream's post-enable state;
  // the enabledStdSkel=false case filters it out exactly as pre-opt-in upstream does.
  stdFlags._registerStdExt(stdSkel.stdSkeletonExt);
  const meshFeatures = input.meshFeatures ?? 0;
  const mat = input.mat ?? { alpha: 1, backFaceCulling: true };
  let features = stdFlags._computeStandardMaterialFeatures(mat);
  if (input.noColor) features |= stdFlags.NO_COLOR_OUTPUT;
  if (input.esm) features |= stdFlags.ESM_SHADOW_OUTPUT;
  if (input.extraFeatures) features |= input.extraFeatures;
  const frags = [];
  if (meshFeatures & 8) frags.push(morphCore.createMorphFragment());
  for (const ext of stdFlags._getStdExtsSorted()) {
    if (input.enabledStdSkel === false && ext._id === 'std-skeleton') continue;
    features |= ext._meshFeatures?.(meshFeatures, mat) ?? 0;
    if (features & ext._feature) {
      const f = ext._frag(features, meshFeatures, mat);
      if (f) frags.push(f);
    }
  }
  if (meshFeatures & 16) frags.push(thinInstance.createThinInstanceFragment((meshFeatures & 32) !== 0));
  const esmDepth = input.esm ? stdEsmView.createStandardEsmShadowMaterialView({ _renderFeatures: { features: 0, features2: 0 } }, {})._esmShadowDepthCode : '';
  return stdPipeline.composeStandardShader(features, meshFeatures, frags, esmDepth, null, undefined);
}

export function s8ShaderCaseSpecs() {
  const MF_SKEL = 2, MF_SKEL8 = 4, MF_MORPH = 8, MF_THIN = 16, MF_NRM = 1;
  const nc2 = 32768; // PBR2_NO_COLOR_OUTPUT
  const esm2 = 65536; // PBR2_ESM_SHADOW_OUTPUT
  return [
    { id: 's8pbr_sk4', build: () => ({ meshFeatures: MF_SKEL, lightMode: 0 }), kind: 'pbr' },
    { id: 's8pbr_sk8', build: () => ({ meshFeatures: MF_SKEL | MF_SKEL8, lightMode: 0 }), kind: 'pbr' },
    { id: 's8pbr_morph', build: () => ({ meshFeatures: MF_MORPH, lightMode: 0 }), kind: 'pbr' },
    { id: 's8pbr_morph_sk8_multi', build: () => ({ meshFeatures: MF_SKEL | MF_SKEL8 | MF_MORPH, lightMode: 2 }), kind: 'pbr' },
    {
      id: 's8pbr_morph_sk4_tangent_multi',
      build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {} }, meshFeatures: MF_NRM | MF_SKEL | MF_MORPH, lightMode: 2 }),
      kind: 'pbr',
    },
    {
      id: 's8pbr_morph_sk4_cotangent_dir',
      build: () => ({ mat: { ...defaultPbrMat(), normalTexture: {} }, meshFeatures: MF_SKEL | MF_MORPH, lightMode: 1, singleType: 'directional' }),
      kind: 'pbr',
    },
    { id: 's8pbr_caster_nc_morph_sk4', build: () => ({ meshFeatures: MF_SKEL | MF_MORPH, lightMode: 0, features2Extra: nc2 }), kind: 'pbr' },
    { id: 's8pbr_caster_esm_sk8_morph', build: () => ({ meshFeatures: MF_SKEL | MF_SKEL8 | MF_MORPH, lightMode: 0, features2Extra: esm2 }), kind: 'pbr' },
    { id: 's8std_sk4_disabled', build: () => ({ meshFeatures: MF_SKEL, enabledStdSkel: false }), kind: 'std' },
    { id: 's8std_sk4_enabled', build: () => ({ meshFeatures: MF_SKEL, enabledStdSkel: true }), kind: 'std' },
    { id: 's8std_sk8_enabled', build: () => ({ meshFeatures: MF_SKEL | MF_SKEL8, enabledStdSkel: true }), kind: 'std' },
    { id: 's8std_morph_enabled', build: () => ({ meshFeatures: MF_MORPH, enabledStdSkel: true }), kind: 'std' },
    { id: 's8std_morph_sk8_enabled', build: () => ({ meshFeatures: MF_SKEL | MF_SKEL8 | MF_MORPH, enabledStdSkel: true }), kind: 'std' },
    { id: 's8std_sk4_thin_guard', build: () => ({ meshFeatures: MF_SKEL | MF_THIN, enabledStdSkel: true }), kind: 'std' },
    { id: 's8std_caster_nc_morph_sk4', build: () => ({ meshFeatures: MF_SKEL | MF_MORPH, enabledStdSkel: true, noColor: true }), kind: 'std' },
    { id: 's8std_caster_esm_sk8_morph', build: () => ({ meshFeatures: MF_SKEL | MF_SKEL8 | MF_MORPH, enabledStdSkel: true, esm: true }), kind: 'std' },
  ];
}

// ── rendering ────────────────────────────────────────────────────────────────

function goldenLiteral(entry, typeName = 'ShaderGolden', indent = '  ') {
  const lines = [];
  lines.push(`${indent}${typeName}::{`);
  lines.push(`${indent}  id: ${moonbitString(entry.id)},`);
  lines.push(`${indent}  vertex_wgsl: ${moonbitString(entry.vertex_wgsl)},`);
  lines.push(`${indent}  fragment_wgsl: ${moonbitString(entry.fragment_wgsl)},`);
  lines.push(`${indent}  fragment_key: ${moonbitString(entry.fragment_key)},`);
  lines.push(`${indent}  mesh_bgl: ${moonbitString(entry.mesh_bgl)},`);
  lines.push(`${indent}  shadow_bgl: ${moonbitString(entry.shadow_bgl)},`);
  lines.push(`${indent}  vertex_layouts: ${moonbitString(entry.vertex_layouts)},`);
  lines.push(`${indent}  mesh_ubo_total: ${entry.mesh_ubo_total},`);
  lines.push(`${indent}  mesh_ubo_body: ${moonbitString(entry.mesh_ubo_body)},`);
  lines.push(`${indent}  mesh_ubo_offsets: ${moonbitString(entry.mesh_ubo_offsets)},`);
  lines.push(`${indent}  material_ubo_present: ${entry.material_ubo_present},`);
  lines.push(`${indent}  material_ubo_total: ${entry.material_ubo_total},`);
  lines.push(`${indent}  material_ubo_body: ${moonbitString(entry.material_ubo_body)},`);
  lines.push(`${indent}  material_ubo_offsets: ${moonbitString(entry.material_ubo_offsets)},`);
  lines.push(`${indent}},`);
  return lines.join('\n');
}

function uboGoldenLiteral(entry) {
  return [
    '  UboGolden::{',
    `    id: ${moonbitString(entry.id)},`,
    `    total: ${entry.total},`,
    `    body: ${moonbitString(entry.body)},`,
    `    offsets: ${moonbitString(entry.offsets)},`,
    '  },',
  ].join('\n');
}

export function renderShaderGoldens({ shaderGoldens, uboGoldens, errorCaseIds }) {
  const lines = [];
  lines.push('// Generated by tools/gen_shader_goldens.mjs — DO NOT EDIT.');
  lines.push(`// Source: @babylonjs/lite@${EXPECTED_VERSION} lib/shader/*, lib/material/standard/*, lib/material/pbr/* (runtime WGSL).`);
  lines.push(`// Composer goldens: ${shaderGoldens.length}. UBO goldens: ${uboGoldens.length}. Error cases: ${errorCaseIds.length}.`);
  lines.push('');
  lines.push('///|');
  lines.push('pub let shader_goldens : Array[ShaderGolden] = [');
  for (const entry of shaderGoldens) lines.push(goldenLiteral(entry));
  lines.push(']');
  lines.push('');
  lines.push('///|');
  lines.push('pub let ubo_goldens : Array[UboGolden] = [');
  for (const entry of uboGoldens) lines.push(uboGoldenLiteral(entry));
  lines.push(']');
  lines.push('');
  lines.push('///|');
  lines.push('pub let shader_error_case_ids : Array[String] = [');
  for (const id of errorCaseIds) lines.push(`  ${moonbitString(id)},`);
  lines.push(']');
  lines.push('');
  return lines.join('\n');
}

export function renderMaterialGoldens(shaderGoldens) {
  const lines = [];
  lines.push('// Generated by tools/gen_shader_goldens.mjs — DO NOT EDIT.');
  lines.push(`// Source: @babylonjs/lite@${EXPECTED_VERSION} lib/material/standard/*, lib/material/pbr/* (runtime WGSL).`);
  lines.push(`// Material cases: ${shaderGoldens.length}.`);
  lines.push('');
  lines.push('///|');
  lines.push('pub let material_shader_goldens : Array[@shader.ShaderGolden] = [');
  for (const entry of shaderGoldens) lines.push(goldenLiteral(entry, '@shader.ShaderGolden'));
  lines.push(']');
  lines.push('');
  return lines.join('\n');
}

function formatMoonBit(file) {
  const formatted = spawnSync('moon', ['fmt', file], { cwd: root, encoding: 'utf8' });
  if (formatted.error) throw formatted.error;
  if (formatted.status !== 0) {
    throw new Error(`moon fmt failed for ${file}:\n${formatted.stdout || ''}${formatted.stderr || ''}`);
  }
}

export async function generate({ write = true } = {}) {
  const upstream = await loadUpstream();
  const shaderGoldens = [];
  const uboGoldens = [];

  uboGoldens.push({
    id: 'ubo_empty',
    total: 0,
    body: '',
    offsets: describeOffsets(new Map()),
  });
  const allTypesFields = [
    ['a', 'f32'], ['b', 'u32'], ['c', 'i32'], ['d', 'vec2<f32>'], ['e', 'vec3<f32>'],
    ['f', 'vec4<f32>'], ['g', 'vec4<u32>'], ['h', 'mat4x4<f32>'], ['i', 'array<vec4<u32>, 3>'],
  ].map(([_name, _type]) => ({ _name, _type }));
  const allTypes = upstream.ubo.computeUboLayout(allTypesFields);
  uboGoldens.push({
    id: 'ubo_all_types',
    total: allTypes._totalBytes,
    body: allTypes._structBody,
    offsets: describeOffsets(allTypes._offsets),
  });
  const alignment = upstream.ubo.computeUboLayout([
    { _name: 'v3', _type: 'vec3<f32>' },
    { _name: 'scalar', _type: 'f32' },
    { _name: 'm4', _type: 'mat4x4<f32>' },
    { _name: 'v2', _type: 'vec2<f32>' },
  ]);
  uboGoldens.push({
    id: 'ubo_alignment',
    total: alignment._totalBytes,
    body: alignment._structBody,
    offsets: describeOffsets(alignment._offsets),
  });

  const fixtures = buildGenericFixtures(upstream);
  for (const [id, fixture] of Object.entries(fixtures)) {
    const composed = upstream.composer.composeShader(fixture.template, fixture.fragments);
    shaderGoldens.push(goldenEntry(id, composed));
  }

  const errorCaseIds = [];
  const throws = (id, fn) => {
    let threw = false;
    try {
      fn();
    } catch {
      threw = true;
    }
    if (!threw) throw new Error(`negative composer case '${id}' did not throw`);
    errorCaseIds.push(id);
  };
  const minimal = fixtures.generic_minimal;
  throws('error_duplicate_id', () => {
    const f = { _id: 'dup' };
    upstream.composer.composeShader(minimal.template, [f, { _id: 'dup' }]);
  });
  throws('error_missing_dependency', () => {
    upstream.composer.composeShader(minimal.template, [{ _id: 'solo', _dependencies: ['nope'] }]);
  });
  throws('error_cycle', () => {
    upstream.composer.composeShader(minimal.template, [
      { _id: 'x', _dependencies: ['y'] },
      { _id: 'y', _dependencies: ['x'] },
    ]);
  });

  for (const spec of [...standardCases(upstream.stdFlags), ...s5StandardCases(), ...s6StandardCases()]) {
    const composed = composeStandard(upstream, spec);
    shaderGoldens.push(goldenEntry(spec.id, composed));
  }

  for (const spec of [...pbrCaseSpecs(), ...s5PbrCaseSpecs(), ...s6PbrCaseSpecs(), ...s8ShaderCaseSpecs()]) {
    const composed = spec.custom
      ? spec.custom(upstream, spec)
      : spec.kind === 'pbr'
        ? composePbrS8Raw(upstream, spec.build())
        : spec.kind === 'std'
          ? composeStdS8Raw(upstream, spec.build())
          : composePbr(upstream, spec.build());
    shaderGoldens.push(goldenEntry(spec.id, composed));
  }

  // Generation itself is fail-closed, not only the node:test helper: every
  // stable id must be unique before it reaches the MoonBit consumer.
  assertUniqueGoldenIds(shaderGoldens);
  validateCaseIds(errorCaseIds);

  const genericGoldens = shaderGoldens.filter((entry) => entry.id.startsWith('generic_'));
  const shaderText = renderShaderGoldens({ shaderGoldens: genericGoldens, uboGoldens, errorCaseIds });
  const materialGoldens = shaderGoldens.filter((entry) => !entry.id.startsWith('generic_'));
  const materialText = renderMaterialGoldens(materialGoldens);

  if (write) {
    fs.mkdirSync(path.dirname(shaderOutFile), { recursive: true });
    fs.mkdirSync(path.dirname(materialOutFile), { recursive: true });
    fs.writeFileSync(shaderOutFile, shaderText);
    fs.writeFileSync(materialOutFile, materialText);
    formatMoonBit(shaderOutFile);
    formatMoonBit(materialOutFile);
  }
  return {
    shaderGoldens,
    uboGoldens,
    errorCaseIds,
    shaderText,
    materialText,
    shaderOutFile,
    materialOutFile,
  };
}

// ── self-validation helpers (also exercised by the node test) ───────────────

export function validateCaseIds(ids) {
  const seen = new Set();
  for (const id of ids) {
    if (seen.has(id)) throw new Error(`duplicate golden case id: ${id}`);
    seen.add(id);
  }
  return ids.length;
}

export function assertUniqueGoldenIds(entries) {
  return validateCaseIds(entries.map((e) => e.id));
}

const invokedDirectly = process.argv[1] && path.resolve(process.argv[1]) === new URL(import.meta.url).pathname;
if (invokedDirectly) {
  const result = await generate();
  console.log(
    `gen_shader_goldens: ${result.shaderGoldens.length} shader goldens, ` +
    `${result.uboGoldens.length} ubo goldens -> ${path.relative(root, result.shaderOutFile)}, ` +
    `${path.relative(root, result.materialOutFile)}`,
  );
}

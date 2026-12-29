#!/usr/bin/env node
// Completeness gate: every public WebGPU method and field from the pinned
// @webgpu/types schema must be represented by the pure gpu contract (handle
// methods or descriptor/struct fields), or be listed in an explicit allowlist
// with the reason why the schema shape is represented differently.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dts = path.join(root, '.repos/@webgpu/types/dist/index.d.ts');
const gpuDir = path.join(root, 'moonbaby/gpu');

const stripComments = (s) =>
  s
    .replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, ' '))
    .replace(/\/\/[^\n]*/g, '');

const code = stripComments(fs.readFileSync(dts, 'utf8'));

// --- parse schema interfaces ------------------------------------------------
const ifaces = new Map();
for (const m of code.matchAll(
  /^(?:declare\s+)?interface\s+(GPU\w+)(?:\s+extends\s+([^{]+))?\s*\{/gm,
)) {
  const name = m[1];
  const extendsList = m[2]
    ? m[2].split(',').map((x) => x.trim()).filter((x) => x)
    : [];
  let depth = 0;
  const start = m.index + m[0].length - 1;
  let i = start;
  for (; i < code.length; i++) {
    if (code[i] === '{') depth++;
    else if (code[i] === '}') {
      depth--;
      if (depth === 0) break;
    }
  }
  const body = code.slice(start + 1, i);
  if (!ifaces.has(name)) {
    ifaces.set(name, { name, extends: [], methods: [], fields: [] });
  }
  const entry = ifaces.get(name);
  for (const e of extendsList) {
    if (!entry.extends.includes(e)) entry.extends.push(e);
  }
  for (const rawLine of body.split('\n')) {
    const indent = /^( *)(\S.*)$/.exec(rawLine);
    if (!indent || indent[1].length !== 2) continue;
    const line = indent[2].trim();
    let mm;
    if (
      (mm = /^(\w+)\s*(?:<.*>)?\s*\(/.exec(line)) ||
      (mm = /^(\w+)\s*</.exec(line))
    ) {
      if (!entry.methods.includes(mm[1])) entry.methods.push(mm[1]);
    } else if ((mm = /^(?:readonly\s+)?(\w+)\s*\??\s*:/.exec(line))) {
      if (mm[1] !== '__brand' && !entry.fields.includes(mm[1])) {
        entry.fields.push(mm[1]);
      }
    }
  }
}

function allMethods(name, seen = new Set()) {
  if (seen.has(name)) return [];
  seen.add(name);
  const it = ifaces.get(name);
  if (!it) return [];
  const out = [...it.methods];
  for (const parent of it.extends) {
    for (const m of allMethods(parent, seen)) {
      if (!out.includes(m)) out.push(m);
    }
  }
  return out;
}

function allFields(name, seen = new Set()) {
  if (seen.has(name)) return [];
  seen.add(name);
  const it = ifaces.get(name);
  if (!it) return [];
  const out = [...it.fields];
  for (const parent of it.extends) {
    for (const f of allFields(parent, seen)) {
      if (!out.includes(f)) out.push(f);
    }
  }
  return out;
}

// --- parse pure gpu contract sources ---------------------------------------
const gpuFiles = fs
  .readdirSync(gpuDir)
  .filter((f) => f.endsWith('.mbt') && !f.endsWith('_test.mbt'))
  .map((f) => stripComments(fs.readFileSync(path.join(gpuDir, f), 'utf8')))
  .join('\n');

function snake(name) {
  let out = '';
  for (let i = 0; i < name.length; i++) {
    const c = name[i];
    if (i > 0 && c >= 'A' && c <= 'Z') {
      const prev = name[i - 1];
      const next = name[i + 1];
      const boundary =
        (prev >= 'a' && prev <= 'z') ||
        (prev >= 'A' && prev <= 'Z' && next && next >= 'a' && next <= 'z') ||
        (prev >= '0' && prev <= '9' && next && next >= 'a' && next <= 'z');
      if (boundary) out += '_';
    }
    out += c.toLowerCase();
  }
  return out;
}

const handleMethods = new Map();
for (const m of gpuFiles.matchAll(/^pub fn (\w+)::(\w+)\(/gm)) {
  const [, type, method] = m;
  if (!handleMethods.has(type)) handleMethods.set(type, new Set());
  handleMethods.get(type).add(method);
}
const traitMethods = new Set();
for (const m of gpuFiles.matchAll(/^\s*fn (\w+)\(/gm)) {
  traitMethods.add(m[1]);
}

const structFields = new Map();
for (const m of gpuFiles.matchAll(
  /pub\(all\) struct (\w+)\s*\{([\s\S]*?)\n\}/g,
)) {
  const fields = new Set();
  for (const line of m[2].split('\n')) {
    const fm = /^\s+(\w+)\s*:/.exec(line);
    if (fm) fields.add(fm[1]);
  }
  structFields.set(m[1], fields);
}

const enumVariants = new Map();
for (const m of gpuFiles.matchAll(
  /pub\(all\) enum (\w+)\s*\{([\s\S]*?)\n\}/g,
)) {
  const variants = new Set();
  for (const line of m[2].split('\n')) {
    const vm = /^\s+([A-Z]\w*)\s*(?:\(|$)/.exec(line);
    if (vm) variants.add(vm[1]);
  }
  enumVariants.set(m[1], variants);
}

const rawIdentifiers = new Set();
for (const m of gpuFiles.matchAll(/\b([A-Za-z_][A-Za-z0-9_]*)\b/g)) {
  rawIdentifiers.add(m[1]);
}

// --- allowlists and shape mappings -----------------------------------------
const METHOD_ALLOWLIST = new Map([
  [
    'GPUDevice.addEventListener',
    'browser EventTarget plumbing; contract exposes typed on_uncaptured_error / lost callbacks',
  ],
  [
    'GPUDevice.removeEventListener',
    'browser EventTarget plumbing; contract exposes typed on_uncaptured_error / lost callbacks',
  ],
]);

// Object interfaces that map to a contract handle struct.
const HANDLE_MAP = {
  GPU: 'Gpu',
  GPUAdapter: 'Adapter',
  GPUBindGroup: 'BindGroup',
  GPUBindGroupLayout: 'BindGroupLayout',
  GPUBuffer: 'Buffer',
  GPUCanvasContext: 'Surface',
  GPUCommandBuffer: 'CommandBuffer',
  GPUCommandEncoder: 'CommandEncoder',
  GPUComputePassEncoder: 'ComputePassEncoder',
  GPUComputePipeline: 'ComputePipeline',
  GPUDevice: 'Device',
  GPUExternalTexture: 'ExternalTexture',
  GPUPipelineLayout: 'PipelineLayout',
  GPUQuerySet: 'QuerySet',
  GPUQueue: 'Queue',
  GPURenderBundle: 'RenderBundle',
  GPURenderBundleEncoder: 'RenderBundleEncoder',
  GPURenderPassEncoder: 'RenderPassEncoder',
  GPURenderPipeline: 'RenderPipeline',
  GPUSampler: 'Sampler',
  GPUShaderModule: 'ShaderModule',
  GPUTexture: 'Texture',
  GPUTextureView: 'TextureView',
};
// Abstract schema interfaces implemented by more than one handle.
const ABSTRACT_HANDLE_MAP = {
  GPUPipelineBase: ['RenderPipeline', 'ComputePipeline'],
};

const HANDLE_FIELD_ALLOWLIST = new Map([
  ['label', 'descriptor label; labels are write-only in the contract'],
  [
    'canvas',
    'the canvas element is supplied by the caller to canvas_context(), not read back',
  ],
]);

const FIELD_ALIASES = new Map([
  ['adapterInfo', ['adapter_info']],
  ['mapState', ['map_state']],
  ['textureBindingViewDimension', ['texture_binding_view_dimension']],
  ['wgslLanguageFeatures', ['wgsl_language_features']],
  ['onuncapturederror', ['on_uncaptured_error']],
  ['type', ['type_']],
]);

// Data/descriptor interfaces mapped to their pure MoonBit struct.
const DATA_STRUCT = {
  GPUAdapterInfo: 'GpuAdapterInfo',
  GPUBindGroupDescriptor: 'BindGroupDescriptor',
  GPUBindGroupEntry: 'BindGroupEntry',
  GPUBindGroupLayoutDescriptor: 'BindGroupLayoutDescriptor',
  GPUBindGroupLayoutEntry: 'BindGroupLayoutEntry',
  GPUBlendComponent: 'BlendComponent',
  GPUBlendState: 'BlendState',
  GPUBufferBinding: 'BufferBinding',
  GPUBufferBindingLayout: 'BufferBindingLayout',
  GPUBufferDescriptor: 'BufferDescriptor',
  GPUCanvasConfiguration: 'SurfaceConfiguration',
  GPUCanvasConfigurationOut: 'SurfaceConfiguration',
  GPUColorDict: 'Color',
  GPUColorTargetState: 'ColorTargetState',
  GPUCompilationMessage: 'CompilationMessage',
  GPUComputePassDescriptor: 'ComputePassDescriptor',
  GPUComputePassTimestampWrites: 'PassTimestampWrites',
  GPUComputePipelineDescriptor: 'ComputePipelineDescriptor',
  GPUCopyExternalImageDestInfo: 'CopyExternalImageDestInfo',
  GPUCopyExternalImageSourceInfo: 'CopyExternalImageSourceInfo',
  GPUDepthStencilState: 'DepthStencilState',
  GPUDeviceDescriptor: 'RequestDeviceDescriptor',
  GPUDeviceLostInfo: 'DeviceLostInfo',
  GPUExtent3DDict: 'Extent3D',
  GPUExternalTextureDescriptor: 'ExternalTextureDescriptor',
  GPUFragmentState: 'FragmentState',
  GPUMultisampleState: 'MultisampleState',
  GPUOrigin2DDict: 'Origin2D',
  GPUOrigin3DDict: 'Origin3D',
  GPUPipelineLayoutDescriptor: 'PipelineLayoutDescriptor',
  GPUPrimitiveState: 'PrimitiveState',
  GPUQuerySetDescriptor: 'QuerySetDescriptor',
  GPURenderBundleEncoderDescriptor: 'RenderBundleEncoderDescriptor',
  GPURenderPassColorAttachment: 'RenderPassColorAttachment',
  GPURenderPassDepthStencilAttachment: 'RenderPassDepthStencilAttachment',
  GPURenderPassDescriptor: 'RenderPassDescriptor',
  GPURenderPassLayout: 'RenderBundleEncoderDescriptor',
  GPURenderPassTimestampWrites: 'PassTimestampWrites',
  GPURenderPipelineDescriptor: 'RenderPipelineDescriptor',
  GPURequestAdapterOptions: 'RequestAdapterOptions',
  GPUSamplerBindingLayout: 'SamplerBindingLayout',
  GPUSupportedLimits: 'GpuLimits',
  GPUSamplerDescriptor: 'SamplerDescriptor',
  GPUShaderModuleCompilationHint: 'ShaderModuleCompilationHint',
  GPUShaderModuleDescriptor: 'ShaderModuleDescriptor',
  GPUStencilFaceState: 'StencilFaceState',
  GPUStorageTextureBindingLayout: 'StorageTextureBindingLayout',
  GPUTexelCopyBufferInfo: 'TexelCopyBufferInfo',
  GPUTexelCopyBufferLayout: 'TexelCopyBufferLayout',
  GPUTexelCopyTextureInfo: 'TexelCopyTextureInfo',
  GPUTextureBindingLayout: 'TextureBindingLayout',
  GPUTextureDescriptor: 'TextureDescriptor',
  GPUTextureViewDescriptor: 'TextureViewDescriptor',
  GPUVertexAttribute: 'VertexAttribute',
  GPUVertexBufferLayout: 'VertexBufferLayout',
  GPUVertexState: 'VertexState',
};

// Interfaces whose schema shape is flattened/represented by another type.
const DATA_INTERFACE_ALLOWLIST = new Map([
  [
    'GPUCanvasToneMapping',
    'toneMapping.mode is represented as the CanvasToneMappingMode? descriptor field',
  ],
  [
    'GPUCompilationInfo',
    'compilation messages are delivered directly as Array[CompilationMessage]',
  ],
  [
    'GPUExternalTextureBindingLayout',
    'empty marker layout; represented by BindGroupLayoutEntryResource::ExternalTexture',
  ],
  [
    'GPUPipelineDescriptorBase',
    'label/layout are flattened onto RenderPipelineDescriptor / ComputePipelineDescriptor',
  ],
  [
    'GPUPipelineErrorInit',
    'error initialization is mapped by error_from_js to GpuError { kind, message }',
  ],
  [
    'GPUProgrammableStage',
    'stage fields (module/entryPoint/constants) are flattened onto VertexState, FragmentState and ComputePipelineDescriptor as shader_module/entry_point/constants',
  ],
  [
    'GPUObjectBase',
    'label is a descriptor-only field; handles do not expose label readback',
  ],
  [
    'GPUObjectDescriptorBase',
    'label is a descriptor-only field; checked on the descriptors that extend it',
  ],
  [
    'GPUUncapturedErrorEventInit',
    'uncaptured errors are delivered as GpuError through the on_uncaptured_error callback',
  ],
]);

const DATA_FIELD_ALIASES = new Map([
  ['defaultQueue', ['default_queue_label']],
  ['module', ['shader_module']],
  ['type', ['type_', 'kind']],
]);

const DATA_FIELD_ALLOWLIST = new Map([
  [
    'GPUComputePipelineDescriptor.compute',
    'stage (module/entryPoint/constants) is flattened onto ComputePipelineDescriptor as shader_module/entry_point/constants',
  ],
]);

// Fields represented by enum variants on a specific interface.
const ENUM_REPRESENTED_FIELDS = {
  GPUBindGroupLayoutEntry: {
    enumName: 'BindGroupLayoutEntryResource',
    variantOf: (field) => {
      const map = {
        buffer: 'Buffer',
        sampler: 'Sampler',
        texture: 'Texture',
        storageTexture: 'StorageTexture',
        externalTexture: 'ExternalTexture',
      };
      return map[field];
    },
  },
};

const FLAG_PREFIXES = {
  GPUBufferUsage: 'BUFFER_USAGE',
  GPUColorWrite: 'COLOR_WRITE',
  GPUMapMode: 'MAP_MODE',
  GPUShaderStage: 'SHADER_STAGE',
  GPUTextureUsage: 'TEXTURE_USAGE',
};

// --- checks -----------------------------------------------------------------
const errors = [];
const coveredInterfaces = [];

for (const [iface, handleType] of Object.entries(HANDLE_MAP)) {
  coveredInterfaces.push(iface);
  const methods = allMethods(iface);
  const handle = handleMethods.get(handleType) || new Set();
  for (const method of methods) {
    const key = `${iface}.${method}`;
    if (METHOD_ALLOWLIST.has(key)) continue;
    if (!handle.has(snake(method))) {
      errors.push(`missing handle method: ${key} (expected ${handleType}::${snake(method)})`);
    }
  }
  for (const field of allFields(iface)) {
    if (HANDLE_FIELD_ALLOWLIST.has(field)) continue;
    const names = FIELD_ALIASES.get(field) || [snake(field)];
    if (!names.some((n) => handle.has(n))) {
      errors.push(`missing handle accessor: ${iface}.${field} (expected ${handleType}::${names.join(' / ')}${names.length > 1 ? ')' : ''}`);
    }
  }
}

for (const [iface, handleTypes] of Object.entries(ABSTRACT_HANDLE_MAP)) {
  coveredInterfaces.push(iface);
  for (const method of allMethods(iface)) {
    const s = snake(method);
    for (const handleType of handleTypes) {
      const handle = handleMethods.get(handleType) || new Set();
      if (!handle.has(s)) {
        errors.push(`missing handle method: ${iface}.${method} (expected ${handleType}::${s})`);
      }
    }
  }
}

for (const [iface, structName] of Object.entries(DATA_STRUCT)) {
  coveredInterfaces.push(iface);
  const fields = structFields.get(structName);
  if (!fields) {
    errors.push(`missing struct ${structName} for ${iface}`);
    continue;
  }
  for (const field of allFields(iface)) {
    if (field === '__brand') continue;
    const enumRep = ENUM_REPRESENTED_FIELDS[iface];
    if (enumRep) {
      const variant = enumRep.variantOf(field);
      if (variant) {
        if (enumVariants.get(enumRep.enumName)?.has(variant)) continue;
        errors.push(`missing enum variant ${enumRep.enumName}.${variant} for ${iface}.${field}`);
        continue;
      }
    }
    if (fields.has(field)) continue;
    if (fields.has(snake(field))) continue;
    const aliases = DATA_FIELD_ALIASES.get(field) || [];
    if (aliases.some((a) => fields.has(a))) continue;
    if (DATA_FIELD_ALLOWLIST.has(`${iface}.${field}`)) continue;
    errors.push(`missing struct field: ${iface}.${field} (expected on ${structName})`);
  }
}

for (const [iface] of ifaces) {
  if (DATA_INTERFACE_ALLOWLIST.has(iface)) coveredInterfaces.push(iface);
}

for (const [iface, prefix] of Object.entries(FLAG_PREFIXES)) {
  coveredInterfaces.push(iface);
  const it = ifaces.get(iface);
  for (const field of it ? it.fields : []) {
    const constName = `${prefix}_${field}`;
    if (!rawIdentifiers.has(constName)) {
      errors.push(`missing flag constant ${constName} for ${iface}.${field}`);
    }
  }
}

// Every schema interface not intentionally ignored must be accounted for.
const IGNORED_INTERFACES = new Set([
  'GPUOrigin2DDictStrict',
  'GPUExtent3DDictStrict',
  'GPUBindingCommandsMixin',
  'GPUCommandsMixin',
  'GPUDebugCommandsMixin',
  'GPURenderCommandsMixin',
  'GPUBufferUsage',
  'GPUColorWrite',
  'GPUMapMode',
  'GPUShaderStage',
  'GPUTextureUsage',
  'GPUError',
  'GPUValidationError',
  'GPUOutOfMemoryError',
  'GPUInternalError',
  'GPUPipelineError',
  'GPUUncapturedErrorEvent',
  'GPUUncapturedErrorEventInit',
  'GPUPipelineErrorInit',
  'GPUCompilationInfo',
  'GPUCanvasToneMapping',
  'GPUExternalTextureBindingLayout',
  'GPUPipelineDescriptorBase',
  'GPUProgrammableStage',
  'GPUObjectBase',
]);
const accounted = new Set([...coveredInterfaces, ...IGNORED_INTERFACES]);
for (const iface of ifaces.keys()) {
  if (!accounted.has(iface)) {
    errors.push(`unaccounted schema interface: ${iface}`);
  }
}

if (errors.length > 0) {
  console.error('check_webgpu_surface: FAIL');
  for (const e of errors) console.error('  ' + e);
  process.exit(1);
}

console.log(
  `check_webgpu_surface: OK (${Object.keys(HANDLE_MAP).length} handle interfaces, ${Object.keys(DATA_STRUCT).length} descriptor/data interfaces, ${ifaces.size} schema interfaces total)`,
);

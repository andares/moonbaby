// Shared contract mapping between the WebGPU binding generator and the
// signature-level completeness gate. Both tools MUST derive rules from this
// module so mapping logic never drifts between generation and verification.

import { snakeCase, typeText } from './webgpu_schema.mjs';
import { splitNullable } from './webgpu_schema.mjs';

export function snake(name) {
  return snakeCase(name);
}

// Shared WebGPU string value -> MoonBit enum variant conversion. The generator
// and signature gate must use the same rule or a valid generated enum can be
// checked against a different, invented set of variant names.
export function enumVariantName(value) {
  return value
    .split('-')
    .map((part) => {
      const tokens = part.match(/[A-Za-z]+|[0-9]+/g) || [];
      return tokens
        .map((t) => {
          if (/^[0-9]+$/.test(t)) return t;
          return t[0].toUpperCase() + t.slice(1);
        })
        .join('');
    })
    .join('');
}

export function enumVariantIdent(value) {
  const v = enumVariantName(value);
  return /^[0-9]/.test(v) ? 'D' + v : v;
}

export function mbFieldName(tsFieldName) {
  const s = snake(tsFieldName);
  return s === 'type' ? 'type_' : s;
}

// Closed WebGPU string-union enums: [TS type alias, MoonBit enum name].
export const ENUM_SPECS = [
  ['GPUAddressMode', 'AddressMode'],
  ['GPUAutoLayoutMode', 'AutoLayoutMode'],
  ['GPUBufferMapState', 'BufferMapState'],
  ['GPUCanvasToneMappingMode', 'CanvasToneMappingMode'],
  ['GPUBlendFactor', 'BlendFactor'],
  ['GPUBlendOperation', 'BlendOperation'],
  ['GPUBufferBindingType', 'BufferBindingType'],
  ['GPUCanvasAlphaMode', 'CanvasAlphaMode'],
  ['GPUCompareFunction', 'CompareFunction'],
  ['GPUDeviceLostReason', 'DeviceLostReason'],
  ['GPUErrorFilter', 'ErrorFilter'],
  ['GPUCompilationMessageType', 'CompilationMessageKind'],
  ['GPUCullMode', 'CullMode'],
  ['GPUFilterMode', 'FilterMode'],
  ['GPUFrontFace', 'FrontFace'],
  ['GPUIndexFormat', 'IndexFormat'],
  ['GPULoadOp', 'LoadOp'],
  ['GPUMipmapFilterMode', 'MipmapFilterMode'],
  ['GPUPipelineErrorReason', 'PipelineErrorReason'],
  ['GPUPowerPreference', 'PowerPreference'],
  ['GPUPrimitiveTopology', 'PrimitiveTopology'],
  ['GPUQueryType', 'QueryType'],
  ['GPUSamplerBindingType', 'SamplerBindingType'],
  ['GPUStencilOperation', 'StencilOperation'],
  ['GPUStorageTextureAccess', 'StorageTextureAccess'],
  ['GPUStoreOp', 'StoreOp'],
  ['GPUTextureAspect', 'TextureAspect'],
  ['GPUTextureDimension', 'TextureDimension'],
  ['GPUTextureFormat', 'TextureFormat'],
  ['GPUTextureSampleType', 'TextureSampleType'],
  ['GPUTextureViewDimension', 'TextureViewDimension'],
  ['GPUVertexFormat', 'VertexFormat'],
  ['GPUVertexStepMode', 'VertexStepMode'],
];

export const ENUM_TYPE_MAP = new Map(ENUM_SPECS);

export const ENUM_RESOURCE_FIELD_RULES = {
  GPUBindGroupLayoutEntry: {
    variantEnum: 'BindGroupLayoutEntryResource',
    field: 'resource',
    type: 'BindGroupLayoutEntryResource',
    fields: {
      buffer: { variant: 'Buffer', payload: 'BufferBindingLayout' },
      sampler: { variant: 'Sampler', payload: 'SamplerBindingLayout' },
      texture: { variant: 'Texture', payload: 'TextureBindingLayout' },
      storageTexture: { variant: 'StorageTexture', payload: 'StorageTextureBindingLayout' },
      externalTexture: { variant: 'ExternalTexture', payload: null },
    },
    reason: 'WebGPU requires exactly one layout kind per entry; modeled as closed enum BindGroupLayoutEntryResource',
  },
};

export const BINDING_RESOURCE_ENUM_RULE = {
  enumName: 'BindingResource',
  variants: [
    { variant: 'Buffer', payload: 'BufferBinding' },
    { variant: 'Sampler', payload: 'Sampler' },
    { variant: 'TextureView', payload: 'TextureView' },
    { variant: 'ExternalTexture', payload: 'ExternalTexture' },
  ],
  reason: 'GPUBindingResource union represented by closed enum; GPUBuffer shorthand -> Buffer(BufferBinding), GPUTexture shorthand -> TextureView via create_view',
};

export const FLAG_SPECS = {
  GPUBufferUsage: 'BUFFER_USAGE',
  GPUColorWrite: 'COLOR_WRITE',
  GPUMapMode: 'MAP_MODE',
  GPUShaderStage: 'SHADER_STAGE',
  GPUTextureUsage: 'TEXTURE_USAGE',
};

// @webgpu/types intentionally declares these properties as GPUFlagsConstant,
// so their numeric values are not present in the declaration AST. Register the
// WebGPU constant values here once; the signature gate checks the handwritten
// pure contract against this table and rejects missing or changed values.
export const FLAG_VALUES = {
  GPUBufferUsage: {
    MAP_READ: 0x0001,
    MAP_WRITE: 0x0002,
    COPY_SRC: 0x0004,
    COPY_DST: 0x0008,
    INDEX: 0x0010,
    VERTEX: 0x0020,
    UNIFORM: 0x0040,
    STORAGE: 0x0080,
    INDIRECT: 0x0100,
    QUERY_RESOLVE: 0x0200,
  },
  GPUColorWrite: { RED: 0x1, GREEN: 0x2, BLUE: 0x4, ALPHA: 0x8, ALL: 0xf },
  GPUMapMode: { READ: 0x01, WRITE: 0x02 },
  GPUShaderStage: { VERTEX: 0x01, FRAGMENT: 0x02, COMPUTE: 0x04 },
  GPUTextureUsage: {
    COPY_SRC: 0x01,
    COPY_DST: 0x02,
    TEXTURE_BINDING: 0x04,
    STORAGE_BINDING: 0x08,
    RENDER_ATTACHMENT: 0x10,
    TRANSIENT_ATTACHMENT: 0x20,
  },
};

export const HANDLE_MAP = {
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

export const ABSTRACT_HANDLE_MAP = {
  GPUPipelineBase: ['RenderPipeline', 'ComputePipeline'],
};


// Ref typedefs mapped to a canonical MoonBit type (or scalar / helper struct).
export const REF_TYPE_ALIASES = {
  GPUFlagsConstant: 'Int32',
  GPUBufferUsageFlags: 'Int32',
  GPUTextureUsageFlags: 'Int32',
  GPUShaderStageFlags: 'Int32',
  GPUMapModeFlags: 'Int32',
  GPUColorWriteFlags: 'Int32',
  GPUSampleMask: 'Int32',
  GPUIndex32: 'Int32',
  GPUSize32: 'Int32',
  GPUSize32Out: 'Int32',
  GPUSize64Out: 'Int64',
  GPUIntegerCoordinate: 'Int32',
  GPUIntegerCoordinateOut: 'Int32',
  GPUStencilValue: 'Int32',
  GPUSignedOffset32: 'Int32',
  GPUDepthBias: 'Int32',
  GPUSize64: 'Int64',
  GPUBufferDynamicOffset: 'Int32',
  GPUPipelineConstantValue: 'Double',
  GPUFeatureName: 'String',
  GPUSupportedFeatures: 'GpuFeatures',
  WGSLLanguageFeatures: 'Array[String]',
  PredefinedColorSpace: 'ColorSpace',
  GPUColor: 'Color',
  GPUExtent3D: 'Extent3D',
  GPUExtent3DStrict: 'Extent3D',
  GPUExtent3DDict: 'Extent3D',
  GPUOrigin2D: 'Origin2D',
  GPUOrigin2DDict: 'Origin2D',
  GPUOrigin3D: 'Origin3D',
  GPUOrigin3DDict: 'Origin3D',
  GPUAllowSharedBufferSource: 'Bytes',
  GPUBindingResource: 'BindingResource',
  Uint32Array: 'Array[Int32]',
  ArrayBuffer: 'Bytes',
  GPUCommandBufferDescriptor: 'CommandBufferDescriptor',
  GPUCommandEncoderDescriptor: 'CommandEncoderDescriptor',
  GPURenderBundleDescriptor: 'RenderBundleDescriptor',
};

// Descriptor/data interfaces mapped to their pure MoonBit struct.
export const DATA_STRUCT = {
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
  GPUCanvasConfigurationOut: 'SurfaceConfigurationInfo',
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
  GPUProgrammableStage: 'ComputePipelineDescriptor',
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
  GPUSamplerDescriptor: 'SamplerDescriptor',
  GPUShaderModuleCompilationHint: 'ShaderModuleCompilationHint',
  GPUShaderModuleDescriptor: 'ShaderModuleDescriptor',
  GPUSupportedLimits: 'GpuLimits',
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

// Optional descriptor fields mapped to non-optional MoonBit fields with a
// specific WebGPU default. Every entry records its WebGPU default expression
// and the proof in MoonBit tests. Fields NOT listed here must be Option types
// on MoonBit structs (`T?`).
export const DEFAULT_FIELD_RULES = {
  '*': {
    label: { mbDefault: '""', webgpuDefault: '""', test: 'descriptors constructors labels default to ""' },
  },
  GPUBufferBindingLayout: {
    type: { mbDefault: 'BufferBindingType::Uniform', webgpuDefault: '"uniform"', test: 'BufferBindingLayout::default type Uniform' },
    hasDynamicOffset: { mbDefault: 'false', webgpuDefault: 'false', test: 'BufferBindingLayout::default has_dynamic_offset false' },
    minBindingSize: { mbDefault: '0L', webgpuDefault: '0', test: 'BufferBindingLayout::default min_binding_size 0' },
  },
  GPUSamplerBindingLayout: {
    type: { mbDefault: 'SamplerBindingType::Filtering', webgpuDefault: '"filtering"', test: 'SamplerBindingLayout::default type Filtering' },
  },
  GPUTextureBindingLayout: {
    sampleType: { mbDefault: 'TextureSampleType::Float', webgpuDefault: '"float"', test: 'TextureBindingLayout::default sample_type Float' },
    viewDimension: { mbDefault: 'TextureViewDimension::D2D', webgpuDefault: '"2d"', test: 'TextureBindingLayout::default view_dimension D2D' },
    multisampled: { mbDefault: 'false', webgpuDefault: 'false', test: 'TextureBindingLayout::default multisampled false' },
  },
  GPUStorageTextureBindingLayout: {
    access: { mbDefault: 'StorageTextureAccess::WriteOnly', webgpuDefault: '"write-only"', test: 'storage texture access default covered by descriptor rule' },
    viewDimension: { mbDefault: 'TextureViewDimension::D2D', webgpuDefault: '"2d"', test: 'storage texture viewDimension D2D in js conversion test' },
  },
  GPUSamplerDescriptor: {
    addressModeU: { mbDefault: 'AddressMode::ClampToEdge', webgpuDefault: '"clamp-to-edge"', test: 'SamplerDescriptor::default address_mode_u ClampToEdge' },
    addressModeV: { mbDefault: 'AddressMode::ClampToEdge', webgpuDefault: '"clamp-to-edge"', test: 'SamplerDescriptor::default address_mode_v ClampToEdge' },
    addressModeW: { mbDefault: 'AddressMode::ClampToEdge', webgpuDefault: '"clamp-to-edge"', test: 'SamplerDescriptor::default address_mode_w ClampToEdge' },
    magFilter: { mbDefault: 'FilterMode::Nearest', webgpuDefault: '"nearest"', test: 'SamplerDescriptor::default mag_filter Nearest' },
    minFilter: { mbDefault: 'FilterMode::Nearest', webgpuDefault: '"nearest"', test: 'SamplerDescriptor::default min_filter Nearest' },
    mipmapFilter: { mbDefault: 'MipmapFilterMode::Nearest', webgpuDefault: '"nearest"', test: 'SamplerDescriptor::default mipmap_filter Nearest' },
    lodMinClamp: { mbDefault: '0.0', webgpuDefault: '0', test: 'SamplerDescriptor::default lod_min_clamp 0.0' },
    lodMaxClamp: { mbDefault: '32.0', webgpuDefault: '32', test: 'SamplerDescriptor::default lod_max_clamp 32.0' },
    maxAnisotropy: { mbDefault: '1', webgpuDefault: '1', type: 'Int32', test: 'SamplerDescriptor::default max_anisotropy 1' },
  },
  GPUBufferBinding: {
    offset: { mbDefault: '0L', webgpuDefault: '0', test: 'BufferBinding::new default offset 0L' },
  },
  GPUTexelCopyBufferLayout: {
    offset: { mbDefault: '0L', webgpuDefault: '0', test: 'texel copy layout offset default 0L' },
  },
  GPUTexelCopyBufferInfo: {
    offset: { mbDefault: '0L', webgpuDefault: '0', test: 'texel copy info offset default 0L' },
  },
  GPUTexelCopyTextureInfo: {
    mipLevel: { mbDefault: '0', webgpuDefault: '0', type: 'Int32', test: 'texel copy texture mip_level 0' },
    origin: { mbDefault: 'Origin3D::new()', webgpuDefault: '{x:0,y:0,z:0}', test: 'texel copy texture origin default Origin3D::new()' },
    aspect: { mbDefault: 'TextureAspect::All', webgpuDefault: '"all"', test: 'texel copy texture aspect All' },
  },
  GPUExtent3DDict: {
    height: { mbDefault: '1', webgpuDefault: '1', type: 'Int32', test: 'Extent3D::new default height argument provided; WebGPU default 1' },
    depthOrArrayLayers: { mbDefault: '1', webgpuDefault: '1', type: 'Int32', test: 'Extent3D::new default depth_or_array_layers 1' },
  },
  GPUOrigin2DDict: {
    x: { mbDefault: '0', webgpuDefault: '0', test: 'Origin2D::new default x 0' },
    y: { mbDefault: '0', webgpuDefault: '0', test: 'Origin2D::new default y 0' },
  },
  GPUOrigin3DDict: {
    x: { mbDefault: '0', webgpuDefault: '0', test: 'Origin3D::new default x 0' },
    y: { mbDefault: '0', webgpuDefault: '0', test: 'Origin3D::new default y 0' },
    z: { mbDefault: '0', webgpuDefault: '0', test: 'Origin3D::new default z 0' },
  },
  GPURenderPipelineDescriptor: {
    primitive: { mbDefault: 'PrimitiveState::default()', webgpuDefault: '{}', test: 'minimal render pipeline uses PrimitiveState::default()' },
    multisample: { mbDefault: 'MultisampleState::default()', webgpuDefault: '{}', test: 'minimal render pipeline uses MultisampleState::default()' },
  },
  GPURenderBundleEncoderDescriptor: {
    sampleCount: { mbDefault: '1', webgpuDefault: '1', test: 'RenderBundleEncoderDescriptor::new default sample_count 1' },
    depthReadOnly: { mbDefault: 'false', webgpuDefault: 'false', test: 'RenderBundleEncoderDescriptor::new default depth_read_only false' },
    stencilReadOnly: { mbDefault: 'false', webgpuDefault: 'false', test: 'RenderBundleEncoderDescriptor::new default stencil_read_only false' },
  },
  GPURenderPassLayout: {
    sampleCount: { mbDefault: '1', webgpuDefault: '1', test: 'RenderBundleEncoderDescriptor::new default sample_count 1' },
  },
  GPUBufferDescriptor: {
    mappedAtCreation: { mbDefault: 'false', webgpuDefault: 'false', test: 'BufferDescriptor::new default mapped_at_creation false' },
  },
  GPUTextureDescriptor: {
    mipLevelCount: { mbDefault: '1', webgpuDefault: '1', test: 'TextureDescriptor::new default mip_level_count 1' },
    sampleCount: { mbDefault: '1', webgpuDefault: '1', test: 'TextureDescriptor::new default sample_count 1' },
    dimension: { mbDefault: 'TextureDimension::D2D', webgpuDefault: '"2d"', test: 'TextureDescriptor::new default dimension D2D' },
    viewFormats: { mbDefault: '[]', webgpuDefault: '[]', test: 'TextureDescriptor::new default view_formats empty' },
  },
  GPUTextureViewDescriptor: {
    aspect: { mbDefault: 'TextureAspect::All', webgpuDefault: '"all"', test: 'TextureViewDescriptor::default aspect All' },
    baseMipLevel: { mbDefault: '0', webgpuDefault: '0', test: 'TextureViewDescriptor::default base_mip_level 0' },
    baseArrayLayer: { mbDefault: '0', webgpuDefault: '0', test: 'TextureViewDescriptor::default base_array_layer 0' },
  },
  GPUBlendComponent: {
    srcFactor: { mbDefault: 'BlendFactor::One', webgpuDefault: '"one"', test: 'BlendComponent::default src_factor One' },
    dstFactor: { mbDefault: 'BlendFactor::Zero', webgpuDefault: '"zero"', test: 'BlendComponent::default dst_factor Zero' },
    operation: { mbDefault: 'BlendOperation::Add', webgpuDefault: '"add"', test: 'BlendComponent::default operation Add' },
  },
  GPUColorTargetState: {
    writeMask: { mbDefault: 'COLOR_WRITE_ALL', webgpuDefault: '0xF', test: 'ColorTargetState::new write_mask COLOR_WRITE_ALL' },
  },
  GPUVertexBufferLayout: {
    stepMode: { mbDefault: 'VertexStepMode::Vertex', webgpuDefault: '"vertex"', test: 'default stepMode vertex in JS pipeline conversion test' },
  },
  GPUVertexState: {
    buffers: { mbDefault: '[]', webgpuDefault: '[]', test: 'minimal render pipeline has empty buffers array' },
  },
  GPUProgrammableStage: {
    constants: { mbDefault: '[]', webgpuDefault: '{}', test: 'constants list converted to {} object literal' },
  },
  GPUFragmentState: {
    constants: { mbDefault: '[]', webgpuDefault: '{}', test: 'fragment constants empty list in pipeline conversion test' },
  },
  GPUComputePipelineDescriptor: {
    constants: { mbDefault: '[]', webgpuDefault: '{}', test: 'compute constants empty list in pipeline conversion test' },
  },
  GPUShaderModuleDescriptor: {
    compilationHints: { mbDefault: '[]', webgpuDefault: '[]', test: 'ShaderModuleDescriptor::new default compilation_hints empty' },
  },
  GPUPrimitiveState: {
    topology: { mbDefault: 'PrimitiveTopology::TriangleList', webgpuDefault: '"triangle-list"', test: 'PrimitiveState::default topology TriangleList' },
    frontFace: { mbDefault: 'FrontFace::Ccw', webgpuDefault: '"ccw"', test: 'PrimitiveState::default front_face Ccw' },
    cullMode: { mbDefault: 'CullMode::None', webgpuDefault: '"none"', test: 'PrimitiveState::default cull_mode None' },
    unclippedDepth: { mbDefault: 'false', webgpuDefault: 'false', test: 'PrimitiveState::default unclipped_depth false' },
  },
  GPUDepthStencilState: {
    depthWriteEnabled: { mbDefault: 'false', webgpuDefault: 'false', test: 'DepthStencilState::new default depth_write_enabled false' },
    depthCompare: { mbDefault: 'CompareFunction::Always', webgpuDefault: '"always"', test: 'DepthStencilState::new default depth_compare Always' },
    stencilFront: { mbDefault: 'StencilFaceState::default()', webgpuDefault: '{}', test: 'DepthStencilState::new default stencil_front default' },
    stencilBack: { mbDefault: 'StencilFaceState::default()', webgpuDefault: '{}', test: 'DepthStencilState::new default stencil_back default' },
    stencilReadMask: { mbDefault: '0xffffffff', webgpuDefault: '0xFFFFFFFF', test: 'stencilReadMask default 0xffffffff in descriptor struct' },
    stencilWriteMask: { mbDefault: '0xffffffff', webgpuDefault: '0xFFFFFFFF', test: 'stencilWriteMask default 0xffffffff in descriptor struct' },
    depthBias: { mbDefault: '0', webgpuDefault: '0', test: 'depthBias default 0 in descriptor struct' },
    depthBiasSlopeScale: { mbDefault: '0.0', webgpuDefault: '0', test: 'depthBiasSlopeScale default 0.0 in descriptor struct' },
    depthBiasClamp: { mbDefault: '0.0', webgpuDefault: '0', test: 'depthBiasClamp default 0.0 in descriptor struct' },
  },
  GPUStencilFaceState: {
    compare: { mbDefault: 'CompareFunction::Always', webgpuDefault: '"always"', test: 'StencilFaceState::default compare Always' },
    failOp: { mbDefault: 'StencilOperation::Keep', webgpuDefault: '"keep"', test: 'StencilFaceState::default fail_op Keep' },
    depthFailOp: { mbDefault: 'StencilOperation::Keep', webgpuDefault: '"keep"', test: 'StencilFaceState::default depth_fail_op Keep' },
    passOp: { mbDefault: 'StencilOperation::Keep', webgpuDefault: '"keep"', test: 'StencilFaceState::default pass_op Keep' },
  },
  GPUMultisampleState: {
    count: { mbDefault: '1', webgpuDefault: '1', test: 'MultisampleState::default count 1' },
    mask: { mbDefault: '0xffffffff', webgpuDefault: '0xFFFFFFFF', test: 'MultisampleState::default mask 0xffffffff' },
    alphaToCoverageEnabled: { mbDefault: 'false', webgpuDefault: 'false', test: 'MultisampleState::default alpha_to_coverage_enabled false' },
  },
  GPURenderPassColorAttachment: {
    clearValue: { mbDefault: 'Color::new(0.0, 0.0, 0.0, a=0.0)', webgpuDefault: '{r:0,g:0,b:0,a:0}', test: 'explicit Color supplied by caller; default matches {0,0,0,0}' },
  },
  GPUCopyExternalImageDestInfo: {
    mipLevel: { mbDefault: '0', webgpuDefault: '0', type: 'Int32', test: 'copy external dest mip_level 0' },
    origin: { mbDefault: 'Origin3D::new()', webgpuDefault: '{x:0,y:0,z:0}', test: 'copy external dest origin Origin3D::new()' },
    aspect: { mbDefault: 'TextureAspect::All', webgpuDefault: '"all"', test: 'copy external dest aspect All' },
    premultipliedAlpha: { mbDefault: 'false', webgpuDefault: 'false', test: 'premultipliedAlpha default false' },
  },
  GPUCopyExternalImageSourceInfo: {
    flipY: { mbDefault: 'false', webgpuDefault: 'false', test: 'flipY default false' },
  },
  GPURenderPassDepthStencilAttachment: {
    depthReadOnly: { mbDefault: 'false', webgpuDefault: 'false', test: 'depthReadOnly default false' },
    stencilReadOnly: { mbDefault: 'false', webgpuDefault: 'false', test: 'stencilReadOnly default false' },
  },
  GPURequestAdapterOptions: {
    forceFallbackAdapter: { mbDefault: 'false', webgpuDefault: 'false', test: 'RequestAdapterOptions::default force_fallback_adapter false' },
    xrCompatible: { mbDefault: 'false', webgpuDefault: 'false', test: 'RequestAdapterOptions::default xr_compatible false' },
  },
  GPUCanvasConfiguration: {
    usage: { mbDefault: 'TEXTURE_USAGE_RENDER_ATTACHMENT', webgpuDefault: 'GPUTextureUsage.RENDER_ATTACHMENT (16)', test: 'SurfaceConfiguration::new default usage 16' },
    viewFormats: { mbDefault: '[]', webgpuDefault: '[]', test: 'SurfaceConfiguration::new default view_formats empty' },
    alphaMode: { mbDefault: 'CanvasAlphaMode::Premultiplied', webgpuDefault: '"premultiplied"', test: 'SurfaceConfiguration::new default alpha_mode premultiplied' },
  },
};

function defaultRuleFor(iface, field) {
  const specific = DEFAULT_FIELD_RULES[iface];
  if (specific && specific[field]) return specific[field];
  const global = DEFAULT_FIELD_RULES['*'];
  if (global && global[field]) return global[field];
  return null;
}

// Explicit type canonicalizations on specific (interface, field) pairs where
// a TypeScript union/dictionary maps onto a canonical MoonBit representation.
export const FIELD_TYPE_RULES = {
  'GPUDeviceDescriptor.requiredFeatures': {
    type: 'GpuFeatures',
    canonicalization: 'Iterable<GPUFeatureName> represented by GpuFeatures bitset and serialized via feature_names_of_bits',
    mbDefault: 'GpuFeatures::empty()',
    webgpuDefault: '[] (no required features)',
    test: 'RequestDeviceDescriptor::default has empty features; JS conversion emits requiredFeatures: []',
  },
  'GPUDeviceDescriptor.requiredLimits': {
    type: 'GpuLimits?',
    canonicalization: 'Optional Record<string, GPUSize64>; Some(GpuLimits) serialized via js_limits, None omits requiredLimits so the browser default limits apply',
    mbDefault: 'None',
    webgpuDefault: 'undefined (no requiredLimits object requested)',
    test: 'RequestDeviceDescriptor::default has required_limits None; JS conversion omits requiredLimits unless Some and serializes Some fields',
  },
  'GPUDeviceDescriptor.defaultQueue': {
    field: 'default_queue_label',
    type: 'String?',
    reason: 'GPUQueueDescriptor only carries label; represented as optional default_queue_label String?',
  },
  'GPUComputePipelineDescriptor.layout': {
    type: 'PipelineLayout?',
    canonicalization: '"auto" layout represented by None (omitted layout)',
  },
  'GPUComputePipelineDescriptor.compute': {
    flatten: [
      { field: 'shader_module', type: 'ShaderModule' },
      { field: 'entry_point', type: 'String?' },
      { field: 'constants', type: 'Array[ConstantEntry]' },
    ],
    reason: 'nested GPUProgrammableStage flattened onto ComputePipelineDescriptor as shader_module/entry_point/constants',
  },
  'GPUProgrammableStage.module': {
    field: 'shader_module',
    type: 'ShaderModule',
    reason: 'module field named shader_module on flattened stage structs',
  },
  'GPUProgrammableStage.constants': {
    field: 'constants',
    type: 'Array[ConstantEntry]',
    reason: 'Record<string, GPUPipelineConstantValue> represented as Array[ConstantEntry] and serialized to JS object by js_constants',
    mbDefault: '[]',
    webgpuDefault: '{}',
  },
  'GPUProgrammableStage.entryPoint': {
    field: 'entry_point',
    type: 'String?',
    reason: 'optional entryPoint has no universal default; None omits entryPoint key',
  },
  'GPUVertexState.module': { field: 'shader_module', type: 'ShaderModule', reason: 'stage module named shader_module' },
  'GPUFragmentState.module': { field: 'shader_module', type: 'ShaderModule', reason: 'stage module named shader_module' },
  'GPUVertexState.entryPoint': { field: 'entry_point', type: 'String?', reason: 'optional entryPoint represented by String?; None omits key' },
  'GPUFragmentState.entryPoint': { field: 'entry_point', type: 'String?', reason: 'optional entryPoint represented by String?; None omits key' },
  'GPUComputePipelineDescriptor.entryPoint': { field: 'entry_point', type: 'String?', reason: 'entry_point lives directly on flattened struct' },
  'GPUVertexState.constants': { field: 'constants', type: 'Array[ConstantEntry]', reason: 'constants record represented as ConstantEntry list', mbDefault: '[]', webgpuDefault: '{}', test: 'vertex constants empty list in pipeline conversion test' },
  'GPUFragmentState.constants': { field: 'constants', type: 'Array[ConstantEntry]', reason: 'constants record represented as ConstantEntry list', mbDefault: '[]', webgpuDefault: '{}' },
  'GPUComputePipelineDescriptor.constants': { field: 'constants', type: 'Array[ConstantEntry]', reason: 'constants list used by flattened compute stage', mbDefault: '[]', webgpuDefault: '{}' },
  'GPURenderPassColorAttachment.view': { type: 'TextureView', reason: 'caller passes explicit TextureView; GPUTexture shorthand canonicalizes via texture.create_view()' },
  'GPURenderPassColorAttachment.resolveTarget': { type: 'TextureView?', reason: 'optional resolve target canonicalized to TextureView?' },
  'GPURenderPassDepthStencilAttachment.view': { type: 'TextureView', reason: 'caller passes explicit TextureView' },
  'GPUExternalTextureDescriptor.source': { type: 'ExternalImageSource', reason: 'DOM external image handle registered through gpu/js external_image()' },
  'GPUCopyExternalImageSourceInfo.source': { type: 'ExternalImageSource', reason: 'DOM external image handle registered through gpu/js external_image()' },
  'GPUCanvasConfiguration.toneMapping': { type: 'CanvasToneMappingMode?', reason: 'toneMapping.mode nested object flattened to optional CanvasToneMappingMode and serialized as { mode }' },
  'GPUCanvasConfigurationOut.toneMapping': { type: 'CanvasToneMappingMode?', reason: 'toneMapping.mode read back as optional mode' },
  'GPUCanvasConfigurationOut.device': { field: 'device_id', type: 'Int32', reason: 'backend trait DTO returns raw device id which Surface::get_configuration wraps into Device handle' },
  'GPUCompilationMessage.type': { field: 'kind', type: 'CompilationMessageKind', reason: 'GPUCompilationMessageType mapped to CompilationMessageKind field kind' },
  'GPUCompilationMessage.lineNum': { type: 'Int32', reason: '1-based line number is integer count' },
  'GPUCompilationMessage.linePos': { type: 'Int32', reason: '1-based column position is integer count' },
  'GPUCompilationMessage.offset': { type: 'Int32', reason: 'code offset integer' },
  'GPUCompilationMessage.length': { type: 'Int32', reason: 'length integer' },
  'GPUAdapterInfo.subgroupMinSize': { type: 'Int32?', reason: 'optional subgroup min size integer count' },
  'GPUAdapterInfo.subgroupMaxSize': { type: 'Int32?', reason: 'optional subgroup max size integer count' },
};

export const INTERFACE_NUMBER_TYPES = {
  GPUSupportedLimits: 'Int64',
};

// Non-descriptor interfaces classified explicitly rather than by struct mapping.
export const SPECIAL_INTERFACE_RULES = {
  GPUObjectBase: {
    classification: 'canonicalize',
    reason: 'label property on GPU handles is write-only in descriptors; contract exposes release()/lifecycle instead of label readback',
  },
  GPUPipelineBase: {
    classification: 'canonicalize',
    handleTargets: ['RenderPipeline', 'ComputePipeline'],
    reason: 'abstract pipeline base methods inherited onto RenderPipeline and ComputePipeline',
  },
  GPUObjectDescriptorBase: {
    classification: 'canonicalize',
    reason: 'label?: string base dictionary field inherited through heritage and verified on each resolved descriptor struct',
  },
  GPUPipelineDescriptorBase: {
    classification: 'canonicalize',
    reason: 'label/layout inherited onto RenderPipelineDescriptor and ComputePipelineDescriptor (verified through heritage resolution)',
  },
  GPUBindingCommandsMixin: { classification: 'inherited', reason: 'mixin flattened onto pass/bundle handles through heritage resolution' },
  GPUCommandsMixin: { classification: 'inherited', reason: 'empty commands marker mixin flattened onto command encoders' },
  GPUDebugCommandsMixin: { classification: 'inherited', reason: 'debug mixin flattened onto command encoders and pass/bundle handles' },
  GPURenderCommandsMixin: { classification: 'inherited', reason: 'render commands mixin flattened onto render pass/bundle handles' },
  GPUExternalTextureBindingLayout: {
    classification: 'canonicalize',
    reason: 'empty marker layout represented by BindGroupLayoutEntryResource::ExternalTexture (enum variant checked)',
  },
  GPUCanvasToneMapping: {
    classification: 'canonicalize',
    reason: 'toneMapping.mode nested object flattened to CanvasToneMappingMode? on SurfaceConfiguration and SurfaceConfigurationInfo',
  },
  GPUExtent3DDictStrict: {
    classification: 'canonicalize',
    reason: 'strict extent dictionary forbids `depth` alias (z?/depth? undefined); mapped to Extent3D used by GPUTextureDescriptor.size',
  },
  GPUOrigin2DDictStrict: {
    classification: 'canonicalize',
    reason: 'strict origin dictionary forbids z alias; mapped to Origin2D',
  },
  GPUCompilationInfo: {
    classification: 'custom-adapter',
    reason: 'messages array delivered directly through ShaderModule::get_compilation_info on_done callback',
    targetMethod: { handle: 'ShaderModule', method: 'get_compilation_info' },
  },
  GPUError: {
    classification: 'custom-adapter',
    reason: 'GPUError and subclasses are mapped to pure GpuError { kind, message } by error_from_js',
    struct: 'GpuError',
  },
  GPUValidationError: { classification: 'custom-adapter', reason: 'GPUValidationError maps to GpuError kind Validation and message', struct: 'GpuError' },
  GPUOutOfMemoryError: { classification: 'custom-adapter', reason: 'GPUOutOfMemoryError maps to GpuError kind OutOfMemory and message', struct: 'GpuError' },
  GPUInternalError: { classification: 'custom-adapter', reason: 'GPUInternalError maps to GpuError kind Internal and message', struct: 'GpuError' },
  GPUPipelineError: { classification: 'custom-adapter', reason: 'GPUPipelineError message maps to GpuError message and Pipeline reason maps to GpuError kind', struct: 'GpuError' },
  GPUPipelineErrorInit: { classification: 'custom-adapter', reason: 'GPUPipelineErrorInit reason classified into GpuError kind', struct: 'GpuError' },
  GPUUncapturedErrorEvent: { classification: 'custom-adapter', reason: 'uncapturederror event.error converted by error_from_js and passed as GpuError to on_uncaptured_error callback', targetMethod: { handle: 'Device', method: 'on_uncaptured_error' } },
  GPUUncapturedErrorEventInit: { classification: 'custom-adapter', reason: 'uncaptured error init dictionary consumed only by DOM event dispatch; surfaced as GpuError callback', targetMethod: { handle: 'Device', method: 'on_uncaptured_error' } },
};

function enumNameForRef(refName) {
  return ENUM_TYPE_MAP.get(refName) || null;
}

function coreTypeText(tsType, iface, field) {
  // Returns `{ type, nullable }` for a non-union type or union handled below.
  const un = splitNullable(tsType);
  if (un.core === null) {
    return { type: 'Unit', nullable: false };
  }
  const core = un.core;
  let base = null;
  switch (core.kind) {
    case 'number':
      base = (iface && INTERFACE_NUMBER_TYPES[iface]) || 'Double';
      break;
    case 'string':
      base = 'String';
      break;
    case 'boolean':
      base = 'Bool';
      break;
    case 'null':
      base = 'Unit';
      break;
    case 'undefined':
      base = 'Unit';
      break;
    case 'literal':
      base = 'String';
      break;
    case 'array':
      base = null;
      break;
    case 'record':
      base = null;
      break;
    case 'ref':
      break;
    default:
      throw new Error(`cannot map core TS type ${typeText(core)} for ${iface}.${field || param}`);
  }
  if (base !== null) return { type: base, nullable: un.hasNull };
  if (core.kind === 'array') {
    const item = unionOrCoreType(core.item, iface, field);
    const itemType = item.type.endsWith('?') ? item.type.slice(0, -1) : item.type;
    // When used as a collection element, do not attach outer nullable twice.
    return { type: `Array[${itemType}]`, nullable: false };
  }
  if (core.kind === 'record') {
    throw new Error(`unmapped Record type ${typeText(core)} on ${iface}.${field || param}; add explicit FIELD_TYPE_RULES entry`);
  }
  // ref
  const refName = core.name;
  if (Object.prototype.hasOwnProperty.call(HANDLE_MAP, refName)) {
    return { type: HANDLE_MAP[refName], nullable: un.hasNull };
  }
  const enumMb = enumNameForRef(refName);
  if (enumMb) return { type: enumMb, nullable: un.hasNull };
  if (Object.prototype.hasOwnProperty.call(REF_TYPE_ALIASES, refName)) {
    return { type: REF_TYPE_ALIASES[refName], nullable: un.hasNull };
  }
  if (DATA_STRUCT[refName]) {
    return { type: DATA_STRUCT[refName], nullable: un.hasNull };
  }
  // `GPU*` struct name used directly in param (e.g. Extent3D covered above).
  throw new Error(`unmapped type ref ${refName} for ${iface}.${field || param}`);
}

function unionOrCoreType(tsType, iface, field) {
  // Inline unions (like GPUTexture | GPUTextureView or "auto" | GPUPipelineLayout)
  const un = splitNullable(tsType);
  if (un.core !== null && un.core.kind === 'union') {
    const refs = un.core.types;
    const isTexViewUnion = refs.every((r) => r.kind === 'ref' && (r.name === 'GPUTexture' || r.name === 'GPUTextureView'));
    if (isTexViewUnion) return { type: 'TextureView', nullable: un.hasNull, canonical: 'GPUTexture|GPUTextureView -> TextureView' };
    const isLayoutUnion = refs.some((r) => (r.kind === 'literal' && r.value === 'auto') || (r.kind === 'ref' && r.name === 'GPUAutoLayoutMode')) && refs.some((r) => r.kind === 'ref' && r.name === 'GPUPipelineLayout');
    if (isLayoutUnion) return { type: 'PipelineLayout', nullable: true, canonical: '"auto" | GPUPipelineLayout -> PipelineLayout? (None means auto)' };
    // `T | null` union left after split? splitNullable strips null, so unions here are non-null unions:
    throw new Error(`unmapped union ${typeText(un.core)} on ${iface}.${field}`);
  }
  // For array types, compute item with nullability preservation:
  if (tsType.kind === 'array') {
    const itemNullable = splitNullable(tsType.item);
    if (itemNullable.core === null) return { type: 'Array[Unit]', nullable: false };
    // itemNullable.core could be union (`GPUTexture|GPUTextureView`) or ref
    const itemCore = coreTypeText(itemNullable.core, iface, field);
    const itemIsNullable = itemNullable.hasNull || itemNullable.hasUndefined;
    const itemType = itemIsNullable ? `${itemCore.type}?` : itemCore.type;
    return { type: `Array[${itemType}]`, nullable: false };
  }
  return coreTypeText(tsType, iface, field);
}

export function canonicalFieldType(tsType, { iface, field }) {
  return unionOrCoreType(tsType, iface, field);
}

// Classify every interface from the pinned model. Throws on any interface not
// explicitly accounted for so no interface can be silently dropped.
export function interfaceClassification(model, ifaceName) {
  if (Object.prototype.hasOwnProperty.call(HANDLE_MAP, ifaceName)) {
    return { classification: 'handle', target: HANDLE_MAP[ifaceName] };
  }
  if (Object.prototype.hasOwnProperty.call(DATA_STRUCT, ifaceName)) {
    return { classification: 'data-struct', target: DATA_STRUCT[ifaceName] };
  }
  if (Object.prototype.hasOwnProperty.call(FLAG_SPECS, ifaceName)) {
    return { classification: 'flags', target: FLAG_SPECS[ifaceName] };
  }
  if (Object.prototype.hasOwnProperty.call(SPECIAL_INTERFACE_RULES, ifaceName)) {
    const rule = SPECIAL_INTERFACE_RULES[ifaceName];
    if (!rule.reason) throw new Error(`missing reason for ${ifaceName}`);
    return { classification: rule.classification, target: rule, reason: rule.reason };
  }
  throw new Error(`unclassified schema interface: ${ifaceName}`);
}

// Enum variants for BindingResource (GPUBindGroupEntry.resource).
export function expectedEnumVariants() {
  return {
    BindGroupLayoutEntryResource: [
      { name: 'Buffer', params: ['BufferBindingLayout'] },
      { name: 'Sampler', params: ['SamplerBindingLayout'] },
      { name: 'Texture', params: ['TextureBindingLayout'] },
      { name: 'StorageTexture', params: ['StorageTextureBindingLayout'] },
      { name: 'ExternalTexture', params: [] },
    ],
    BindingResource: [
      { name: 'Buffer', params: ['BufferBinding'] },
      { name: 'Sampler', params: ['Sampler'] },
      { name: 'TextureView', params: ['TextureView'] },
      { name: 'ExternalTexture', params: ['ExternalTexture'] },
    ],
  };
}

export function expectedFieldSpec(iface, field) {
  if (ENUM_RESOURCE_FIELD_RULES[iface] && ENUM_RESOURCE_FIELD_RULES[iface].fields[field.name]) {
    return { skipEnumField: true };
  }
  const key = `${iface}.${field.name}`;
  const override = FIELD_TYPE_RULES[key];
  if (override && override.flatten) return { flatten: override.flatten, iface, field };
  let fieldName = mbFieldName(field.name);
  if (override && override.field) fieldName = override.field;
  const defRule = field.optional ? defaultRuleFor(iface, field.name) : null;
  if (override && override.type) {
    const mbDefault = override.mbDefault || (defRule && defRule.mbDefault) || null;
    const webgpuDefault = override.webgpuDefault || (defRule && defRule.webgpuDefault) || null;
    const testEvidence = override.test || (defRule && defRule.test) || null;
    if (field.optional && !override.type.endsWith('?') && (!mbDefault || !webgpuDefault || !testEvidence)) {
      throw new Error(`optional ${iface}.${field.name} maps to non-optional ${override.type} without registered defaults and test evidence`);
    }
    return {
      fieldName,
      type: override.type,
      canonicalization: override.reason || override.canonicalization,
      mbDefault,
      webgpuDefault,
      testEvidence,
    };
  }
  const computed = unionOrCoreType(field.type, iface, field.name);
  let type = computed.type;
  if (field.optional) {
    if (defRule) {
      type = defRule.type || computed.type; // non-optional with proven default
    } else {
      type = computed.nullable || !type.endsWith('?') ? (type.endsWith('?') ? type : `${type}?`) : type;
    }
  } else if (computed.nullable && !type.endsWith('?')) {
    type = `${type}?`;
  }
  const mbDefault = defRule ? defRule.mbDefault : null;
  const webgpuDefault = defRule ? defRule.webgpuDefault : null;
  if (field.optional && !type.endsWith('?') && (!mbDefault || !webgpuDefault || !defRule.test)) {
    throw new Error(`optional ${iface}.${field.name} maps to non-optional ${type} without registered defaults and test evidence`);
  }
  return {
    fieldName,
    type,
    canonicalization: override ? override.reason : defRule ? `default ${defRule.mbDefault}` : null,
    mbDefault,
    webgpuDefault,
    testEvidence: defRule ? defRule.test || null : null,
  };
}

// Handle methods explicit classifications beyond ordinary synchronous calls.
// Method names here use camelCase WebGPU method names on their handle interface.
export const CUSTOM_METHOD_REASONS = {
  'GPUBuffer.getMappedRange': {
    reason: 'getMappedRange returns ArrayBuffer copied into MoonBit Bytes via js_get_mapped_range and dispatches synchronous RangeError through backend error handling',
    handle: 'Buffer',
    method: 'get_mapped_range',
    params: [
      { name: 'offset', optionalArg: true, type: 'Int64' },
      { name: 'size', optionalArg: true, type: 'Int64' },
    ],
    returns: 'Bytes',
  },
};

export const METHOD_OVERRIDES = {
  'GPUDevice.addEventListener': {
    classification: 'exclude',
    reason: 'generic DOM EventTarget plumbing replaced by typed Device::on_uncaptured_error and Device::lost callbacks',
  },
  'GPUDevice.removeEventListener': {
    classification: 'exclude',
    reason: 'generic DOM EventTarget plumbing paired with addEventListener; handlers replaced atomically by on_uncaptured_error',
  },
};

// Methods returning Promise or requiring callback-based async semantics:
// expected `.mbti` parameter specs are explicit (label/optional/type).
export const ASYNC_METHOD_RULES = {
  'GPU.requestAdapter': {
    target: { handle: 'Gpu', method: 'request_adapter' },
    customReason: 'Promise<GPUAdapter|null> bridged to on_done~ (Adapter?)/on_error?',
    params: [
      { name: 'options', optionalArg: true, type: 'RequestAdapterOptions' },
      { name: 'on_done', optionalArg: false, labeled: true, type: '(Adapter?) -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUAdapter.requestDevice': {
    target: { handle: 'Adapter', method: 'request_device' },
    customReason: 'Promise<GPUDevice|null> bridged to callbacks',
    params: [
      { name: 'descriptor', optionalArg: true, type: 'RequestDeviceDescriptor' },
      { name: 'on_done', optionalArg: false, labeled: true, type: '(Device?) -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUBuffer.mapAsync': {
    target: { handle: 'Buffer', method: 'map_async' },
    customReason: 'Promise<undefined> bridged to callbacks',
    params: [
      { positional: true, type: 'Int32' },
      { name: 'on_done', optionalArg: false, labeled: true, type: '() -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
      { name: 'offset', optionalArg: true, type: 'Int64' },
      { name: 'size', optionalArg: true, type: 'Int64' },
    ],
    returns: 'Unit',
  },
  'GPUDevice.createRenderPipelineAsync': {
    target: { handle: 'Device', method: 'create_render_pipeline_async' },
    customReason: 'Promise<GPURenderPipeline> bridged to callbacks (no null pipeline in async result when fulfilled; None reserved for backend release)',
    params: [
      { positional: true, type: 'RenderPipelineDescriptor' },
      { name: 'on_done', optionalArg: false, labeled: true, type: '(RenderPipeline?) -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUDevice.createComputePipelineAsync': {
    target: { handle: 'Device', method: 'create_compute_pipeline_async' },
    customReason: 'Promise<GPUComputePipeline> bridged to callbacks',
    params: [
      { positional: true, type: 'ComputePipelineDescriptor' },
      { name: 'on_done', optionalArg: false, labeled: true, type: '(ComputePipeline?) -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUQueue.onSubmittedWorkDone': {
    target: { handle: 'Queue', method: 'on_submitted_work_done' },
    customReason: 'Promise<undefined> bridged to callbacks',
    params: [
      { name: 'on_done', optionalArg: false, labeled: true, type: '() -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUShaderModule.getCompilationInfo': {
    target: { handle: 'ShaderModule', method: 'get_compilation_info' },
    customReason: 'Promise<GPUCompilationInfo> unwrapped to messages array on callback',
    params: [
      { name: 'on_done', optionalArg: false, labeled: true, type: '(Array[CompilationMessage]) -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUDevice.popErrorScope': {
    target: { handle: 'Device', method: 'pop_error_scope' },
    customReason: 'Promise<GPUError|null> merged with error scope stack and surfaced through callbacks',
    params: [
      { name: 'on_done', optionalArg: false, labeled: true, type: '(GpuError?) -> Unit' },
      { name: 'on_error', optionalArg: true, labeled: true, type: '(GpuError) -> Unit' },
    ],
    returns: 'Unit',
  },
  'GPUDevice.lost': {
    target: { handle: 'Device', method: 'lost' },
    customReason: 'device.lost Promise observed through on_done callback delivering DeviceLostInfo',
    params: [{ name: 'on_done', optionalArg: false, labeled: true, type: '(DeviceLostInfo) -> Unit' }],
    returns: 'Unit',
  },
  'GPUDevice.onuncapturederror': {
    target: { handle: 'Device', method: 'on_uncaptured_error' },
    customReason: 'uncapturederror property/EventTarget listener replaced by Device::on_uncaptured_error(GpuError callback)',
    params: [{ positional: true, type: '(GpuError) -> Unit' }],
    returns: 'Unit',
    isFieldCallback: true,
  },
  'GPUCanvasContext.getConfiguration': {
    target: { handle: 'Surface', method: 'get_configuration' },
    customReason: 'GPUCanvasConfigurationOut|null converted via device_id DTO into pure SurfaceConfiguration? handle graph',
    params: [],
    returns: 'SurfaceConfiguration?',
  },
};

// Canonical overload folding (two TS overloads share one MoonBit function):
// overload 0 of setBindGroup (array form) maps directly to dynamic_offsets form;
// overload 1 (typed Uint32Array form) maps to same function with start/length.
// copyBufferToBuffer overload 0 (shorthand) folds into overload 1 region form
// with offsets 0L and optional size.

export function overloadExpectation(handleType, iface, methodName, overload) {
  const key = `${iface}.${methodName}`;
  const ovIdx = overload.ordinal;
  const spec = {
    classification: 'generate',
    handle: handleType,
    method: snake(methodName),
    params: overload.params.map((p) => canonicalParamSpec(iface, methodName, p)),
    returns: canonicalReturnType(iface, methodName, overload.returnType),
    overloadKey: `${key}#${ovIdx}`,
    reason: null,
    customRaw: null,
  };
  applyOverloadAdjustments(spec, iface, methodName, ovIdx);
  return spec;
}

const PARAM_LABEL_ALIASES = {
  'dispatchWorkgroups.workgroupCountY': 'y',
  'dispatchWorkgroups.workgroupCountZ': 'z',
};

function canonicalParamSpec(iface, methodName, p) {
  const un = splitNullable(p.type);
  if (un.core === null) {
    throw new Error(`parameter ${p.name} of ${iface}.${methodName} is only null/undefined`);
  }
  // Uint32Array overload on setBindGroup: canonicalize to Array[Int32] dynamic offsets
  // when mapped through data form; specific param overrides below handle it.
  let base = unionOrCoreType(p.type, iface, p.name).type;
  if (methodName === 'getBindGroupLayout' && p.name === 'index') {
    // @webgpu/types declares index: number on GPUPipelineBase; it is a uint32 index.
    base = 'Int32';
  }
  if (base === 'Bytes[]') base = 'Bytes';
  const optArg = p.optional && !un.hasNull;
  const type = optArg ? base.replace(/\?$/, '') : (un.hasNull && !base.endsWith('?') ? `${base}?` : base);
  const labelName = PARAM_LABEL_ALIASES[`${methodName}.${p.name}`] || snake(p.name);
  return optArg ? { name: labelName, optionalArg: true, type, rawName: p.name, tsType: p.type } : { positional: true, type, rawName: p.name, tsType: p.type, hasNull: un.hasNull };
}

function canonicalReturnType(iface, methodName, rt) {
  if (rt.kind === 'undefined' || rt.kind === 'void') return 'Unit';
  const un = splitNullable(rt);
  if (un.core === null) return 'Unit';
  if (rt.kind === 'ref' || rt.kind === 'union') {
    const u = unionOrCoreType(rt, iface, methodName);
    return u.nullable && !u.type.endsWith('?') ? `${u.type}?` : u.type;
  }
  return unionOrCoreType(rt, iface, methodName).type;
}

function applyOverloadAdjustments(spec, iface, methodName, ovIdx) {
  // Bytes typedefs (GPUAllowSharedBufferSource) already map to Bytes directly.
  if (iface === 'GPUCommandEncoder' && methodName === 'copyBufferToBuffer') {
    if (ovIdx === 0) {
      spec.classification = 'canonicalize';
      spec.reason = 'three-argument shorthand copyBufferToBuffer(source, destination, size?) canonicalizes to region form with source_offset=0L, destination_offset=0L and optional size';
      spec.moonMethod = 'copy_buffer_to_buffer';
      spec.params = [
        { positional: true, type: 'Buffer', rawName: 'source' },
        { positional: true, type: 'Int64', rawName: 'sourceOffset' },
        { positional: true, type: 'Buffer', rawName: 'destination' },
        { positional: true, type: 'Int64', rawName: 'destinationOffset' },
        { name: 'size', optionalArg: true, type: 'Int64', rawName: 'size' },
      ];
      spec.returns = 'Unit';
    } else {
      spec.classification = 'generate';
      spec.method = 'copy_buffer_to_buffer';
      spec.params = [
        { positional: true, type: 'Buffer', rawName: 'source' },
        { positional: true, type: 'Int64', rawName: 'sourceOffset' },
        { positional: true, type: 'Buffer', rawName: 'destination' },
        { positional: true, type: 'Int64', rawName: 'destinationOffset' },
        { name: 'size', optionalArg: true, type: 'Int64', rawName: 'size' },
      ];
      spec.returns = 'Unit';
      spec.reason = 'optional size omitted in JS when None';
    }
  }

  if (methodName === 'setVertexBuffer') {
    for (const p of spec.params) {
      if (p.rawName === 'buffer') {
        p.type = 'Buffer?';
        p.positional = true;
        delete p.name;
        p.optionalArg = false;
      }
    }
    spec.reason = 'buffer may be null in WebGPU to unbind vertex buffer slot; mapped to Buffer?';
  }

  if (methodName === 'setBindGroup') {
    if (ovIdx === 0) {
      spec.classification = 'canonicalize';
      spec.method = 'set_bind_group';
      spec.reason = 'dynamicOffsets array overload uses optional dynamic_offsets on shared set_bind_group function';
      spec.params = [
        { positional: true, type: 'Int32', rawName: 'index' },
        { positional: true, type: `${'BindGroup'}?`, rawName: 'bindGroup' },
        { name: 'dynamic_offsets', optionalArg: true, type: 'Array[Int32]', rawName: 'dynamicOffsets' },
        { name: 'dynamic_offsets_data_start', optionalArg: true, type: 'Int64', rawName: 'dynamicOffsetsDataStart' },
        { name: 'dynamic_offsets_data_length', optionalArg: true, type: 'Int32', rawName: 'dynamicOffsetsDataLength' },
      ];
    } else {
      spec.classification = 'generate';
      spec.method = 'set_bind_group';
      spec.reason = 'dynamicOffsetsData overload uses same MoonBit function; passing data_start/data_length selects 5-argument Uint32Array JS overload';
      spec.params = [
        { positional: true, type: 'Int32', rawName: 'index' },
        { positional: true, type: `${'BindGroup'}?`, rawName: 'bindGroup' },
        { name: 'dynamic_offsets', optionalArg: true, type: 'Array[Int32]', rawName: 'dynamicOffsets' },
        { name: 'dynamic_offsets_data_start', optionalArg: true, type: 'Int64', rawName: 'dynamicOffsetsDataStart' },
        { name: 'dynamic_offsets_data_length', optionalArg: true, type: 'Int32', rawName: 'dynamicOffsetsDataLength' },
      ];
      spec.customRaw = 'set_bind_group_data_overload';
    }
    spec.returns = 'Unit';
  }

  if (spec.params.some((p) => p.type === 'Bytes')) {
    for (const p of spec.params) if (p.type === 'Bytes') p.rawBytes = true;
  }
}

// Compute expected `.mbti` method contract for every method on a handle.
const METHOD_NAME_ALIASES = {
  'GPU.getPreferredCanvasFormat': 'preferred_canvas_format',
};

export function expectedHandleMethodRules(model, ifaceName, handleType, resolvedMethods) {
  const out = [];
  for (const m of resolvedMethods) {
    const key = `${ifaceName}.${m.name}`;
    const customMethod = CUSTOM_METHOD_REASONS[key];
    if (customMethod) {
      out.push({
        key,
        methodName: m.name,
        classification: 'custom-adapter',
        reason: customMethod.reason,
        targetHandle: customMethod.handle,
        targetMethod: customMethod.method,
        mbtiParams: customMethod.params.map((p) => ({ ...p })),
        mbtiReturns: customMethod.returns,
        overloads: [{ ordinal: 0, expected: { params: customMethod.params.map((p) => ({ ...p })), returns: customMethod.returns } }],
      });
      continue;
    }
    const asyncRule = ASYNC_METHOD_RULES[key];
    const ovRule = METHOD_OVERRIDES[key];
    if (ovRule) {
      out.push({
        key,
        methodName: m.name,
        classification: 'exclude',
        reason: ovRule.reason,
        targetMethod: null,
        overloads: [],
      });
      continue;
    }
    if (asyncRule) {
      out.push({
        key,
        methodName: m.name,
        classification: 'custom-adapter',
        reason: asyncRule.customReason,
        targetHandle: asyncRule.target.handle,
        targetMethod: asyncRule.target.method,
        mbtiParams: asyncRule.params.map((p) => ({ ...p })),
        mbtiReturns: asyncRule.returns,
        overloads: [
          {
            ordinal: 0,
            expected: {
              params: asyncRule.params.map((p) => ({ ...p })),
              returns: asyncRule.returns,
            },
          },
        ],
      });
      continue;
    }
    // Group overloads: only non-canonicalize overloads require distinct MoonBit signatures,
    // EXCEPT canonicalize overloads that share the exact same MoonBit signature
    // (set_bind_group overload 0 and 1 share params).
    const expansions = m.overloads.map((ov) => ({
      ordinal: ov.ordinal,
      spec: overloadExpectation(handleType, ifaceName, m.name, ov),
      rawOverload: ov,
    }));
    // Canonicalize overloads that intentionally fold into another overload:
    // setBindGroup ov 0 folds into ov 1 (checked by same MoonBit fn);
    // copyBufferToBuffer ov 0 folds into ov 1.
    const checks = [];
    if (m.name === 'setBindGroup') {
      checks.push({ ordinals: [0, 1], spec: expansions[1].spec, kind: 'shared-signature' });
    } else if (m.name === 'copyBufferToBuffer') {
      checks.push({ ordinals: [0, 1], spec: expansions[1].spec, kind: 'shared-signature' });
    } else {
      for (const e of expansions) {
        checks.push({ ordinals: [e.ordinal], spec: e.spec, kind: 'overload' });
      }
    }
    // Combine params from overloads (for methods whose overloads differ in arity)
    const merged = mergeOverloadSignatures(m, expansions);
    out.push({
      key,
      methodName: m.name,
      classification: 'generate',
      reason: merged.reason,
      targetHandle: handleType,
      targetMethod: METHOD_NAME_ALIASES[key] || snake(m.name),
      overloads: checks.map((c) => ({ ordinals: c.ordinals, expected: c.spec })),
      mbtiParams: m.name === 'setVertexBuffer' ? [
        { positional: true, type: 'Int32' },
        { positional: true, type: 'Buffer?' },
        { name: 'offset', optionalArg: true, type: 'Int64' },
        { name: 'size', optionalArg: true, type: 'Int64' },
      ] : merged.params,
      mbtiReturns: merged.returns,
      overloadCount: m.overloads.length,
    });
  }
  return out;
}

function mergeOverloadSignatures(method, expansions) {
  // If all expansions have identical param types in order, use them directly.
  // Special cases where overloads share a function with optional parameters:
  const specs = expansions.map((e) => e.spec);
  const canonical = specs.map((s) => JSON.stringify(s.params.map((p) => [p.type, p.optionalArg, Boolean(p.positional)])));
  const allSame = canonical.every((c) => c === canonical[0]);
  const methodName = method.name;
  if (allSame && methodName !== 'copyBufferToBuffer') {
    return { params: specs[0].params, returns: specs[0].returns, reason: null };
  }
  if (methodName === 'setBindGroup') {
    return {
      params: [
        { positional: true, type: 'Int32' },
        { positional: true, type: 'BindGroup?' },
        { name: 'dynamic_offsets', optionalArg: true, type: 'Array[Int32]' },
        { name: 'dynamic_offsets_data_start', optionalArg: true, type: 'Int64' },
        { name: 'dynamic_offsets_data_length', optionalArg: true, type: 'Int32' },
      ],
      returns: 'Unit',
      reason: 'overloads 0 and 1 share optional Array[Int32] offsets with optional data start/length',
    };
  }
  if (methodName === 'copyBufferToBuffer') {
    return {
      params: [
        { positional: true, type: 'Buffer' },
        { positional: true, type: 'Int64' },
        { positional: true, type: 'Buffer' },
        { positional: true, type: 'Int64' },
        { name: 'size', optionalArg: true, type: 'Int64' },
      ],
      returns: 'Unit',
      reason: 'region form with optional size covers shorthand via zero offsets',
    };
  }
  // Other multi-arity overloads in the schema (e.g. `GPUDevice.addEventListener` excluded).
  // Merge by taking the widest positional prefix with required params where all overloads agree
  // and optional params otherwise — but fail loudly if ambiguous so rules must be explicit.
  throw new Error(`unhandled overload signature merge for method ${methodName} (${expansions.length} overloads); add explicit rule in webgpu_contract_map.mjs`);
}

// Handle property / field expectation on contract handle struct (accessor methods).
export function expectedHandleFieldSpecs(ifaceName, handleType, resolvedFields) {
  const out = [];
  for (const f of resolvedFields) {
    if (f.name === 'label') {
      out.push({
        kind: 'field',
        name: f.name,
        classification: 'exclude',
        reason: 'label is write-only via descriptors in the contract; label readback not exposed on handles',
      });
      continue;
    }
    if (ifaceName === 'GPUCanvasContext' && f.name === 'canvas') {
      out.push({
        kind: 'field',
        name: f.name,
        classification: 'exclude',
        reason: 'canvas element supplied by caller to canvas_context() in gpu/js; not read back through handle',
      });
      continue;
    }
    const key = `${ifaceName}.${f.name}`;
    const asyncRule = ASYNC_METHOD_RULES[key];
    if (asyncRule) {
      out.push({
        kind: 'field',
        name: f.name,
        classification: 'custom-adapter',
        reason: asyncRule.customReason,
        handle: handleType,
        method: asyncRule.target.method,
        expected: {
          params: asyncRule.params.map((p) => ({ ...p })),
          returns: asyncRule.returns,
        },
      });
      continue;
    }
    let methodName = snake(f.name);
    if (ifaceName === 'GPUQuerySet' && f.name === 'type') methodName = 'type_';
    if (ifaceName === 'GPUDevice' && f.name === 'adapterInfo') methodName = 'adapter_info';
    let returnType = canonicalHandleFieldReturn(ifaceName, f);
    out.push({
      kind: 'field',
      name: f.name,
      classification: 'generate',
      reason: null,
      handle: handleType,
      method: methodName,
      expected: { params: [], returns: returnType },
    });
  }
  return out;
}

function canonicalHandleFieldReturn(ifaceName, f) {
  if (ifaceName === 'GPUDevice' && f.name === 'queue') return 'Queue';
  if (ifaceName === 'GPUDevice' && f.name === 'adapterInfo') return 'GpuAdapterInfo';
  if (f.type.kind === 'ref' && f.type.name === 'WGSLLanguageFeatures') return 'Array[String]';
  const r = unionOrCoreType(f.type, ifaceName, f.name);
  if (f.optional && !r.type.endsWith('?')) return `${r.type}?`;
  if (r.nullable && !r.type.endsWith('?')) return `${r.type}?`;
  return r.type;
}

// Specification of every descriptor converter emitted into
// `generated_webgpu_descriptors.mbt`. Custom field-level helpers live in
// `convert.mbt` (small, focused functions only; no full descriptors).
export const DESCRIPTOR_GENERATION_SPECS = [
  { fnName: 'js_origin3d', structName: 'Origin3D', source: 'GPUOrigin3DDict' },
  { fnName: 'js_origin2d', structName: 'Origin2D', source: 'GPUOrigin2DDict' },
  { fnName: 'js_extent3d', structName: 'Extent3D', source: 'GPUExtent3DDict' },
  { fnName: 'js_color', structName: 'Color', source: 'GPUColorDict' },
  { fnName: 'js_limits', structName: 'GpuLimits', source: 'GPUSupportedLimits' },
  { fnName: 'js_request_adapter_options', structName: 'RequestAdapterOptions', source: 'GPURequestAdapterOptions' },
  { fnName: 'js_request_device_descriptor', structName: 'RequestDeviceDescriptor', source: 'GPUDeviceDescriptor' },
  { fnName: 'js_buffer_descriptor', structName: 'BufferDescriptor', source: 'GPUBufferDescriptor' },
  { fnName: 'js_texel_copy_buffer_layout', structName: 'TexelCopyBufferLayout', source: 'GPUTexelCopyBufferLayout' },
  { fnName: 'js_texture_descriptor', structName: 'TextureDescriptor', source: 'GPUTextureDescriptor' },
  { fnName: 'js_texture_view_descriptor', structName: 'TextureViewDescriptor', source: 'GPUTextureViewDescriptor' },
  { fnName: 'js_sampler_descriptor', structName: 'SamplerDescriptor', source: 'GPUSamplerDescriptor' },
  { fnName: 'js_shader_module_descriptor', structName: 'ShaderModuleDescriptor', source: 'GPUShaderModuleDescriptor' },
  { fnName: 'js_buffer_binding_layout', structName: 'BufferBindingLayout', source: 'GPUBufferBindingLayout' },
  { fnName: 'js_sampler_binding_layout', structName: 'SamplerBindingLayout', source: 'GPUSamplerBindingLayout' },
  { fnName: 'js_texture_binding_layout', structName: 'TextureBindingLayout', source: 'GPUTextureBindingLayout' },
  { fnName: 'js_storage_texture_binding_layout', structName: 'StorageTextureBindingLayout', source: 'GPUStorageTextureBindingLayout' },
  { fnName: 'js_bind_group_layout_entry', structName: 'BindGroupLayoutEntry', source: 'GPUBindGroupLayoutEntry' },
  { fnName: 'js_bind_group_layout_descriptor', structName: 'BindGroupLayoutDescriptor', source: 'GPUBindGroupLayoutDescriptor' },
  { fnName: 'js_buffer_binding', structName: 'BufferBinding', source: 'GPUBufferBinding' },
  { fnName: 'js_bind_group_entry', structName: 'BindGroupEntry', source: 'GPUBindGroupEntry' },
  { fnName: 'js_bind_group_descriptor', structName: 'BindGroupDescriptor', source: 'GPUBindGroupDescriptor' },
  { fnName: 'js_pipeline_layout_descriptor', structName: 'PipelineLayoutDescriptor', source: 'GPUPipelineLayoutDescriptor' },
  { fnName: 'js_blend_component', structName: 'BlendComponent', source: 'GPUBlendComponent' },
  { fnName: 'js_blend_state', structName: 'BlendState', source: 'GPUBlendState' },
  { fnName: 'js_color_target_state', structName: 'ColorTargetState', source: 'GPUColorTargetState' },
  { fnName: 'js_vertex_attribute', structName: 'VertexAttribute', source: 'GPUVertexAttribute' },
  { fnName: 'js_vertex_buffer_layout', structName: 'VertexBufferLayout', source: 'GPUVertexBufferLayout' },
  { fnName: 'js_vertex_state', structName: 'VertexState', source: 'GPUVertexState' },
  { fnName: 'js_fragment_state', structName: 'FragmentState', source: 'GPUFragmentState' },
  { fnName: 'js_primitive_state', structName: 'PrimitiveState', source: 'GPUPrimitiveState' },
  { fnName: 'js_stencil_face_state', structName: 'StencilFaceState', source: 'GPUStencilFaceState' },
  { fnName: 'js_depth_stencil_state', structName: 'DepthStencilState', source: 'GPUDepthStencilState' },
  { fnName: 'js_multisample_state', structName: 'MultisampleState', source: 'GPUMultisampleState' },
  { fnName: 'js_render_pipeline_descriptor', structName: 'RenderPipelineDescriptor', source: 'GPURenderPipelineDescriptor' },
  { fnName: 'js_compute_pipeline_descriptor', structName: 'ComputePipelineDescriptor', source: 'GPUComputePipelineDescriptor' },
  { fnName: 'js_command_encoder_descriptor', structName: 'CommandEncoderDescriptor', source: 'GPUCommandEncoderDescriptor', sourceIface: 'GPUObjectDescriptorBase' },
  { fnName: 'js_command_buffer_descriptor', structName: 'CommandBufferDescriptor', source: 'GPUCommandBufferDescriptor', sourceIface: 'GPUObjectDescriptorBase' },
  { fnName: 'js_render_pass_color_attachment', structName: 'RenderPassColorAttachment', source: 'GPURenderPassColorAttachment' },
  { fnName: 'js_render_pass_depth_stencil_attachment', structName: 'RenderPassDepthStencilAttachment', source: 'GPURenderPassDepthStencilAttachment' },
  { fnName: 'js_pass_timestamp_writes', structName: 'PassTimestampWrites', source: 'GPURenderPassTimestampWrites' },
  { fnName: 'js_render_pass_descriptor', structName: 'RenderPassDescriptor', source: 'GPURenderPassDescriptor' },
  { fnName: 'js_compute_pass_descriptor', structName: 'ComputePassDescriptor', source: 'GPUComputePassDescriptor' },
  { fnName: 'js_query_set_descriptor', structName: 'QuerySetDescriptor', source: 'GPUQuerySetDescriptor' },
  { fnName: 'js_texel_copy_buffer_info', structName: 'TexelCopyBufferInfo', source: 'GPUTexelCopyBufferInfo' },
  { fnName: 'js_texel_copy_texture_info', structName: 'TexelCopyTextureInfo', source: 'GPUTexelCopyTextureInfo' },
  { fnName: 'js_surface_configuration', structName: 'SurfaceConfiguration', source: 'GPUCanvasConfiguration' },
  { fnName: 'js_external_texture_descriptor', structName: 'ExternalTextureDescriptor', source: 'GPUExternalTextureDescriptor' },
  { fnName: 'js_render_bundle_encoder_descriptor', structName: 'RenderBundleEncoderDescriptor', source: 'GPURenderBundleEncoderDescriptor' },
  { fnName: 'js_render_bundle_descriptor', structName: 'RenderBundleDescriptor', source: 'GPURenderBundleDescriptor', sourceIface: 'GPUObjectDescriptorBase' },
  { fnName: 'js_compilation_hint', structName: 'ShaderModuleCompilationHint', source: 'GPUShaderModuleCompilationHint' },
  { fnName: 'js_copy_external_image_source_info', structName: 'CopyExternalImageSourceInfo', source: 'GPUCopyExternalImageSourceInfo' },
  { fnName: 'js_copy_external_image_dest_info', structName: 'CopyExternalImageDestInfo', source: 'GPUCopyExternalImageDestInfo' },
];

// Handle type names by their MoonBit struct name (for lookup in converters).
export const HANDLE_MOONBIT_NAMES = new Set([...Object.values(HANDLE_MAP), 'ExternalImageSource']);
export const ENUM_MOONBIT_NAMES = new Set([
  ...ENUM_SPECS.map(([, m]) => m),
  'ColorSpace',
]);

// Code generators for MoonBit WebGPU schema, descriptor converters and raw
// method/property call shells from the normalized TypeScript AST model and the
// shared contract mapping (`webgpu_contract_map.mjs`).

import {
  resolveInterface,
  fieldsForSource,
  splitNullable,
  typeText,
  snakeCase,
} from './webgpu_schema.mjs';
import {
  HANDLE_MAP,
  DATA_STRUCT,
  ENUM_TYPE_MAP,
  HANDLE_MOONBIT_NAMES,
  ENUM_MOONBIT_NAMES,
  ASYNC_METHOD_RULES,
  METHOD_OVERRIDES,
  DESCRIPTOR_GENERATION_SPECS,
  REF_TYPE_ALIASES,
  expectedFieldSpec,
  CUSTOM_METHOD_REASONS,
} from './webgpu_contract_map.mjs';

export const CUSTOM_DESCRIPTOR_HELPERS = [
  'js_constants',
  'set_bind_group_layout_resource_fields',
  'js_binding_resource',
  'opt_queue_descriptor',
  'opt_tone_mapping_object',
];

export function contractTypeRef(t) {
  if (['String', 'Int32', 'Int64', 'Double', 'Bool', 'Bytes'].includes(t)) return t;
  return `@gpu.${t}`;
}

function valueExpr(innerType, expr, structToConv) {
  switch (innerType) {
    case 'String':
      return { code: `@mjs.JsValue::from_string(${expr})`, self: false };
    case 'Int32':
      return { code: `@mjs.JsValue::from_int(${expr})`, self: false };
    case 'Int64':
      return { code: `int64_to_js(${expr})`, self: false };
    case 'Double':
      return { code: `@mjs.JsValue::from_double(${expr})`, self: false };
    case 'Bool':
      return { code: `@mjs.JsValue::from_bool(${expr})`, self: false };
    case 'Bytes':
      return { code: `@mjs.JsValue::from_bytes(${expr})`, self: false };
    case 'BindingResource':
      return { code: `js_binding_resource(self, ${expr})`, self: true };
    default:
      break;
  }
  if (ENUM_MOONBIT_NAMES.has(innerType)) {
    return { code: `@mjs.JsValue::from_string(${expr}.to_string())`, self: false };
  }
  if (HANDLE_MOONBIT_NAMES.has(innerType)) {
    return { code: `self.lookup(${expr}.id)`, self: true };
  }
  const conv = structToConv.get(innerType);
  if (conv) {
    const prefix = conv.needsSelf ? 'self, ' : '';
    return { code: `${conv.fnName}(${prefix}${expr})`, self: conv.needsSelf };
  }
  if (innerType.startsWith('Array[') && innerType.endsWith(']')) {
    const itemType = innerType.slice(6, -1);
    const nullableItem = itemType.endsWith('?');
    const baseItem = nullableItem ? itemType.slice(0, -1) : itemType;
    const inner = valueExpr(baseItem, 'v', structToConv);
    const helper = nullableItem ? 'js_nullable_array' : 'js_array_of';
    return {
      code: `${helper}(${expr}, fn(v : ${contractTypeRef(baseItem)}) { ${inner.code} })`,
      self: inner.self,
    };
  }
  throw new Error(`valueExpr: unsupported canonical type ${innerType} for expr ${expr}`);
}

function isOptionType(t) {
  return t.endsWith('?') && !t.startsWith('Array[');
}

function fieldStatement(jsKey, fieldName, type, structToConv) {
  const fieldExpr = `d.${fieldName}`;
  if (isOptionType(type)) {
    const inner = type.slice(0, -1);
    const innerJs = valueExpr(inner, 'v', structToConv);
    return {
      line: `  set_if_some(o, "${jsKey}", map_opt(${fieldExpr}, fn(v : ${contractTypeRef(inner)}) { ${innerJs.code} }))`,
      self: innerJs.self,
    };
  }
  switch (type) {
    case 'String':
      return { line: `  set_str(o, "${jsKey}", ${fieldExpr})`, self: false };
    case 'Int32':
      return { line: `  set_i32(o, "${jsKey}", ${fieldExpr})`, self: false };
    case 'Int64':
      return { line: `  set_i64(o, "${jsKey}", ${fieldExpr})`, self: false };
    case 'Double':
      return { line: `  set_f64(o, "${jsKey}", ${fieldExpr})`, self: false };
    case 'Bool':
      return { line: `  set_bool(o, "${jsKey}", ${fieldExpr})`, self: false };
    default:
      break;
  }
  const inner = valueExpr(type, fieldExpr, structToConv);
  return {
    line: `  set_val(o, "${jsKey}", ${inner.code})`,
    self: inner.self,
  };
}

const UNSIGNED_U32_TYPEDEFS = new Set([
  'GPUSize32',
  'GPUSize32Out',
  'GPUStencilValue',
  'GPUSampleMask',
  'GPUFlagsConstant',
  'GPUBufferUsageFlags',
  'GPUTextureUsageFlags',
  'GPUShaderStageFlags',
  'GPUMapModeFlags',
  'GPUColorWriteFlags',
]);

function isUnsignedU32Typedef(typeNode) {
  return !!typeNode && typeNode.kind === 'ref' && UNSIGNED_U32_TYPEDEFS.has(typeNode.name);
}

function fieldLinesForSpec(model, spec, structToConv) {
  const fields = fieldsForSource(model, spec.source);
  const expIface = spec.sourceIface || spec.source;
  const lines = [];
  let selfDep = false;
  for (const f of fields) {
    const exp = expectedFieldSpec(expIface, f);
    if (exp.skipEnumField) {
      if (f.name === 'buffer') {
        lines.push(`  set_bind_group_layout_resource_fields(o, d.resource)`);
      }
      continue;
    }
    if (exp.flatten) {
      lines.push(`  let compute = @mjs.JsValue::object()`);
      const flatKeys = { shader_module: 'module', entry_point: 'entryPoint', constants: 'constants' };
      for (const sub of exp.flatten) {
        const key = flatKeys[sub.field];
        if (!key) throw new Error(`unknown flatten target ${sub.field}`);
        if (sub.type === 'Array[ConstantEntry]') {
          lines.push(`  set_val(compute, "${key}", js_constants(d.${sub.field}))`);
        } else {
          const st = fieldStatement(key, sub.field, sub.type, structToConv, '  ');
          lines.push(st.line.replace('set_if_some(o,', 'set_if_some(compute,').replace('set_val(o,', 'set_val(compute,'));
          if (st.self) selfDep = true;
        }
      }
      lines.push(`  set_val(o, "compute", compute)`);
      selfDep = true;
      continue;
    }
    const key = f.name;
    // Field-specific canonicalizations with custom value expressions:
    if (key === 'defaultQueue' && expIface === 'GPUDeviceDescriptor') {
      lines.push(`  set_if_some(o, "defaultQueue", opt_queue_descriptor(d.${exp.fieldName}))`);
      continue;
    }
    if (key === 'toneMapping' && expIface === 'GPUCanvasConfiguration') {
      lines.push(`  set_if_some(o, "toneMapping", opt_tone_mapping_object(d.${exp.fieldName}))`);
      continue;
    }
    if (exp.type === 'GpuFeatures' && key === 'requiredFeatures') {
      lines.push(`  set_val(o, "requiredFeatures", js_array_of(@gpu.feature_names_of_bits(d.${exp.fieldName}.bits()), @mjs.JsValue::from_string))`);
      continue;
    }
    if (exp.type === 'GpuLimits' && key === 'requiredLimits') {
      lines.push(`  set_val(o, "requiredLimits", js_limits(d.${exp.fieldName}))`);
      continue;
    }
    if (exp.type === 'Array[ConstantEntry]') {
      lines.push(`  set_val(o, "${key}", js_constants(d.${exp.fieldName}))`);
      continue;
    }
    if (exp.type === 'Int32' && isUnsignedU32Typedef(f.type)) {
      lines.push(`  set_u32(o, "${key}", d.${exp.fieldName})`);
      continue;
    }
    const st = fieldStatement(key, exp.fieldName, exp.type, structToConv);
    lines.push(st.line);
    if (st.self) {
      selfDep = true;
    }
  }
  return { lines, selfDep };
}

function converterNeedsSelfMap(model) {
  // Fixed-point over converter DAG: starts all false, iterates with accurate deps.
  const structToConv = new Map();
  for (const spec of DESCRIPTOR_GENERATION_SPECS) {
    structToConv.set(spec.structName, { fnName: spec.fnName, needsSelf: false });
  }
  for (let iter = 0; iter < 16; iter++) {
    let changed = false;
    for (const spec of DESCRIPTOR_GENERATION_SPECS) {
      const { selfDep } = fieldLinesForSpec(model, spec, structToConv, false);
      const entry = structToConv.get(spec.structName);
      if (entry.needsSelf !== selfDep) {
        entry.needsSelf = selfDep;
        changed = true;
      }
    }
    if (!changed) return structToConv;
  }
  throw new Error('converter needsSelf fixed point did not converge');
}

export function buildDescriptorsCode(model, header) {
  const structToConv = converterNeedsSelfMap(model);
  const out = [
    header.trimEnd(),
    '// Generated MoonBit descriptor -> WebGPU JS object converters. Custom field-level',
    '// helpers live in convert.mbt; resource lookup uses self.lookup (resource table).',
    '',
  ];
  const names = [];
  for (const spec of DESCRIPTOR_GENERATION_SPECS) {
    const { lines } = fieldLinesForSpec(model, spec, structToConv, false);
    const conv = structToConv.get(spec.structName);
    const params = conv.needsSelf
      ? `(self : JsBackend, d : @gpu.${spec.structName})`
      : `(d : @gpu.${spec.structName})`;
    out.push(`///|`);
    out.push(`/// Generated converter for ${spec.source} -> @gpu.${spec.structName}.`);
    out.push(`fn ${spec.fnName}${params} -> @mjs.JsValue {`);
    out.push(`  let o = @mjs.JsValue::object()`);
    for (const l of lines) out.push(l);
    out.push(`  o`);
    out.push(`}`);
    out.push('');
    names.push(spec.fnName);
  }
  return { code: out.join('\n'), fnNames: names };
}

// --- method & property raw call shells -------------------------------------

export function callShellName(iface, methodName, ordinal, totalOverloads) {
  const base = `call_${snakeCase(iface)}_${snakeCase(methodName)}`;
  return totalOverloads > 1 ? `${base}_ov${ordinal}` : base;
}

export function propShellName(iface, fieldName) {
  return `prop_${snakeCase(iface)}_${snakeCase(fieldName)}`;
}

export const PROP_SHELL_SKIP = {
  onuncapturederror:
    'event handler property wired via addEventListener/removeEventListener lifecycle in device_set_uncaptured_error_handler',
};

function rawScalar(name, type, optionalArg) {
  switch (type) {
    case 'Int32':
      return optionalArg
        ? { decl: `${name} : Int32?`, js: `opt_i32_js(${name})` }
        : { decl: `${name} : Int32`, js: `@mjs.JsValue::from_int(${name})` };
    case 'Int64':
      return optionalArg
        ? { decl: `${name} : Int64?`, js: `opt_i64_js(${name})` }
        : { decl: `${name} : Int64`, js: `int64_to_js(${name})` };
    case 'Double':
      return optionalArg
        ? { decl: `${name} : Double?`, js: `opt_js(map_opt(${name}, @mjs.JsValue::from_double))` }
        : { decl: `${name} : Double`, js: `@mjs.JsValue::from_double(${name})` };
    case 'Bool':
      return optionalArg
        ? { decl: `${name} : Bool?`, js: `opt_js(map_opt(${name}, @mjs.JsValue::from_bool))` }
        : { decl: `${name} : Bool`, js: `@mjs.JsValue::from_bool(${name})` };
    case 'String':
      return optionalArg
        ? { decl: `${name} : String?`, js: `opt_js(map_opt(${name}, @mjs.JsValue::from_string))` }
        : { decl: `${name} : String`, js: `@mjs.JsValue::from_string(${name})` };
    default:
      return null;
  }
}

function rawParamFor(nameRaw, tsType, optional, iface, structToConv, methodName) {
  const varName = snakeCase(nameRaw) === 'type' ? 'type_' : snakeCase(nameRaw);
  if (methodName === 'setBindGroup' && nameRaw === 'dynamicOffsets') {
    return { decl: `${varName} : Array[Int32]?`, js: `opt_offsets_js(${varName})` };
  }
  if (methodName === 'setBindGroup' && nameRaw === 'dynamicOffsetsData') {
    return { decl: `${varName} : Array[Int32]?`, js: `u32_offsets_js(${varName})` };
  }
  const un = splitNullable(tsType);
  const optionalArg = optional && !un.hasNull;
  // Handle references (including `GPUBindGroup | null`) are passed as JsValue by backend.
  const core = un.core || tsType;
  if (core.kind === 'ref' && Object.prototype.hasOwnProperty.call(HANDLE_MAP, core.name)) {
    return { decl: `${varName} : @mjs.JsValue`, js: varName };
  }
  if (tsType.kind === 'array') {
    return { decl: `${varName} : @mjs.JsValue`, js: varName };
  }
  // Scalars from canonical type aliases (GPUSize32 etc.)
  const scalarBase = canonicalScalarBase(core);
  if (scalarBase) {
    const s = rawScalar(varName, scalarBase, optionalArg);
    if (s) return s;
  }
  // Descriptor / value struct with generated converter
  const structName = structNameForType(core);
  if (structName === 'Bytes') {
    return { decl: `${varName} : Bytes`, js: `@mjs.JsValue::from_bytes(${varName})` };
  }
  if (structName && structToConv.has(structName)) {
    const conv = structToConv.get(structName);
    const prefix = conv.needsSelf ? 'self, ' : '';
    if (optionalArg) {
      return {
        decl: `${varName} : @gpu.${structName}?`,
        js: `opt_js(map_opt(${varName}, fn(v : @gpu.${structName}) { ${conv.fnName}(${prefix}v) }))`,
      };
    }
    return {
      decl: `${varName} : @gpu.${structName}`,
      js: `${conv.fnName}(${prefix}${varName})`,
    };
  }
  if (structName && ENUM_MOONBIT_NAMES.has(structName)) {
    if (optionalArg) {
      return {
        decl: `${varName} : @gpu.${structName}?`,
        js: `opt_js(map_opt(${varName}, fn(v : @gpu.${structName}) { @mjs.JsValue::from_string(v.to_string()) }))`,
      };
    }
    return {
      decl: `${varName} : @gpu.${structName}`,
      js: `@mjs.JsValue::from_string(${varName}.to_string())`,
    };
  }
  throw new Error(`unmapped raw param ${nameRaw}: type=${typeText(tsType)} optional=${optional} on ${iface}`);
}

function canonicalScalarBase(core) {
  if (core.kind === 'number') return 'Double';
  if (core.kind === 'string' || core.kind === 'literal') return 'String';
  if (core.kind === 'boolean') return 'Bool';
  if (core.kind === 'ref') {
    const alias = {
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
      GPUIntegerCoordinate: 'Int32',
      GPUIntegerCoordinateOut: 'Int32',
      GPUStencilValue: 'Int32',
      GPUSignedOffset32: 'Int32',
      GPUSize64: 'Int64',
    };
    return alias[core.name] || null;
  }
  return null;
}

function structNameForType(core) {
  if (core.kind !== 'ref') return null;
  if (core.name === 'GPUAllowSharedBufferSource') return 'Bytes';
  if (ENUM_TYPE_MAP.has(core.name)) return ENUM_TYPE_MAP.get(core.name);
  if (core.name === 'PredefinedColorSpace') return 'ColorSpace';
  if (DATA_STRUCT[core.name]) return DATA_STRUCT[core.name];
  const valueAliases = {
    GPUColor: 'Color',
    GPUExtent3D: 'Extent3D',
    GPUExtent3DStrict: 'Extent3D',
    GPUOrigin2D: 'Origin2D',
    GPUOrigin3D: 'Origin3D',
  };
  if (valueAliases[core.name]) return valueAliases[core.name];
  const aliasTarget = REF_TYPE_ALIASES[core.name];
  if (aliasTarget) return aliasTarget;
  return null;
}

export function buildCallsCode(model, header) {
  const structToConv = converterNeedsSelfMap(model);
  const out = [
    header.trimEnd(),
    '// Generated per-overload WebGPU method and property raw call shells.',
    '// Synchronous error dispatch goes through self.invoke / self.get_prop; Promise,',
    '// error scope and event lifecycle semantics stay in handwritten backend.mbt.',
    '',
  ];
  const fnNames = [];
  for (const [ifaceName, handleName] of Object.entries(HANDLE_MAP)) {
    const r = resolveInterface(model, ifaceName);
    for (const m of r.methods) {
      const key = `${ifaceName}.${m.name}`;
      const ovRule = METHOD_OVERRIDES[key];
      if (ovRule && ovRule.classification === 'exclude') continue;
      if (ASYNC_METHOD_RULES[key] || CUSTOM_METHOD_REASONS[key]) continue; // custom-adapter semantics
      for (const ov of m.overloads) {
        const fname = callShellName(ifaceName, m.name, ov.ordinal, m.overloads.length);
        const params = ov.params.map((p) => {
          // Canonical adjustments matching overloadExpectation in contract map:
          if (m.name === 'getBindGroupLayout' && p.name === 'index') {
            return { decl: 'index : Int32', js: '@mjs.JsValue::from_int(index)' };
          }
          return rawParamFor(p.name, p.type, p.optional, ifaceName, structToConv, m.name);
        });
        const args = params.map((p) => p.js).join(', ');
        out.push(`///|`);
        out.push(`/// ${ifaceName}.${m.name} (overload ${ov.ordinal}) on ${handleName}.`);
        out.push(`fn ${fname}(`);
        out.push(`  self : JsBackend,`);
        out.push(`  context_id : Int32,`);
        out.push(`  obj : @mjs.JsValue,`);
        for (const p of params) out.push(`  ${p.decl},`);
        out.push(`) -> @mjs.JsValue {`);
        out.push(`  self.invoke(context_id, obj, "${m.name}", [${args}])`);
        out.push(`}`);
        out.push('');
        fnNames.push(fname);
      }
    }
    for (const f of r.fields) {
      if (f.name === 'label' || (ifaceName === 'GPUCanvasContext' && f.name === 'canvas')) continue;
      if (PROP_SHELL_SKIP[f.name]) continue;
      const pname = propShellName(ifaceName, f.name);
      out.push(`///|`);
      out.push(`/// ${ifaceName}.${f.name} property getter raw shell.`);
      out.push(`fn ${pname}(self : JsBackend, context_id : Int32, obj : @mjs.JsValue) -> @mjs.JsValue {`);
      out.push(`  self.get_prop(context_id, obj, "${f.name}")`);
      out.push(`}`);
      out.push('');
      fnNames.push(pname);
    }
  }
  return { code: out.join('\n'), fnNames };
}

export function buildSchemaCode(model, header) {
  const q = (s) => JSON.stringify(s);
  const b = (v) => (v ? 'true' : 'false');
  const out = [
    header.trimEnd(),
    '',
    '///|',
    'pub struct WebgpuParamInfo {',
    '  name : String',
    '  type_text : String',
    '  optional : Bool',
    '  nullable : Bool',
    '}',
    '',
    '///|',
    'pub struct WebgpuOverloadInfo {',
    '  ordinal : Int32',
    '  params : Array[WebgpuParamInfo]',
    '  return_type : String',
    '  has_type_parameters : Bool',
    '}',
    '',
    '///|',
    'pub struct WebgpuMethodInfo {',
    '  name : String',
    '  overloads : Array[WebgpuOverloadInfo]',
    '}',
    '',
    '///|',
    'pub struct WebgpuFieldInfo {',
    '  name : String',
    '  type_text : String',
    '  optional : Bool',
    '  nullable : Bool',
    '  is_readonly : Bool',
    '}',
    '',
    '///|',
    'pub struct WebgpuInterfaceInfo {',
    '  name : String',
    '  heritage : Array[String]',
    '  methods : Array[WebgpuMethodInfo]',
    '  fields : Array[WebgpuFieldInfo]',
    '}',
    '',
    '///|',
    'pub fn webgpu_source_version() -> String {',
    `  ${q(model.sourceVersion)}`,
    '}',
    '',
    '///|',
    'pub fn webgpu_parser_version() -> String {',
    `  ${q(model.parserVersion)}`,
    '}',
    '',
    '///|',
    'pub fn webgpu_interfaces() -> Array[WebgpuInterfaceInfo] {',
    '  [',
  ];
  for (const raw of model.interfaces) {
    const it = resolveInterface(model, raw.name);
    const heritage = raw.heritageNames.map(q).join(', ');
    const methods = it.methods.map((m) => {
      const ovs = m.overloads.map((ov) => {
        const ps = ov.params.map((p) => {
          const un = splitNullable(p.type);
          return `{ name: ${q(p.name)}, type_text: ${q(typeText(p.type))}, optional: ${b(p.optional)}, nullable: ${b(un.hasNull)} }`;
        });
        const rt = typeText(ov.returnType);
        return `{ ordinal: ${ov.ordinal}, params: [${ps.join(', ')}], return_type: ${q(rt)}, has_type_parameters: ${b(ov.hasTypeParameters)} }`;
      });
      return `{ name: ${q(m.name)}, overloads: [${ovs.join(', ')}] }`;
    });
    const fields = it.fields.map(
      (f) => `{ name: ${q(f.name)}, type_text: ${q(typeText(f.type))}, optional: ${b(f.optional)}, nullable: ${b(splitNullable(f.type).hasNull)}, is_readonly: ${b(f.readonly)} }`,
    );
    out.push(
      `    { name: ${q(it.name)}, heritage: [${heritage}], methods: [${methods.join(', ')}], fields: [${fields.join(', ')}] },`,
    );
  }
  out.push('  ]', '}', '');
  return out.join('\n');
}

// Unit tests for the TypeScript AST declaration parser, normalized WebGPU
// model, shared contract mapping and MoonBit `.mbti` signature parser.
// Run: node --test tools/webgpu_generator_test.mjs

import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  loadTypeScript,
  loadWebgpuModel,
  parseWebgpuSource,
  resolveInterface,
  typeText,
} from './webgpu_schema.mjs';
import * as map from './webgpu_contract_map.mjs';
import { parseMbti, normalizeType } from './mbti.mjs';
import {
  buildSchemaCode,
  buildDescriptorsCode,
  buildCallsCode,
} from './webgpu_codegen.mjs';
import { runSurfaceCheck } from './check_webgpu_surface.mjs';
import fs from 'node:fs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const ts = loadTypeScript(root);

function parseFixture(source) {
  return parseWebgpuSource(ts, source, {
    sourceVersion: 'fixture',
    parserVersion: ts.version,
    fileName: 'fixture.d.ts',
  });
}

test('AST parser handles multiline unions, declaration merging, heritage, Omit/Required, overloads and aliases', () => {
  const model = parseFixture(`
    type GPUFlagsConstant = number;
    type GPUAlpha = "x" | "y";
    interface GPUBase { readonly __brand: "GPUBase"; label?: string; }
    interface GPUMixed { setBindGroup(index: number, group: GPUSampler | null | undefined, offsets?: Iterable<number>): undefined; }
    interface GPUBuffer extends GPUBase {
      size: number;
      mapAsync(offset?: number, size?: number): Promise<undefined>;
      mapAsync(mode: number): Promise<undefined>;
      copy(a: string,
           b: number): undefined;
      copy(a: string, b?: number): undefined;
    }
    interface GPUBuffer {
      extra?: GPUAlpha | null;
    }
    interface GPUOut extends Required<Omit<GPUBuffer, "extra">> {
      extra?: GPUAlpha | null;
    }
    interface GPUDesc {
      constants?: Record<string, number>;
      entries: Iterable<GPUAlpha | null | undefined>;
      code: string;
    }
  `);
  assert.equal(model.unions.GPUAlpha.length, 2);
  assert.deepEqual([...model.unions.GPUAlpha].sort(), ['x', 'y']);
  const buf = resolveInterface(model, 'GPUBuffer');
  assert.equal(buf.declarations === undefined, true);
  const sizeField = buf.fields.find((f) => f.name === 'size');
  assert.equal(sizeField.type.kind, 'number');
  const extra = buf.fields.find((f) => f.name === 'extra');
  assert.equal(extra.optional, true);
  assert.equal(extra.type.kind, 'union'); // GPUAlpha | null preserved for nullability check
  const copy = buf.methods.find((m) => m.name === 'copy');
  assert.equal(copy.overloads.length, 2);
  assert.equal(copy.overloads[0].params[1].optional, false);
  assert.equal(copy.overloads[1].params[1].optional, true);
  assert.equal(typeText(copy.overloads[0].returnType), 'undefined');

  const out = resolveInterface(model, 'GPUOut');
  const outSize = out.fields.find((f) => f.name === 'size');
  assert.equal(outSize.optional, false);
  assert.equal(out.fields.filter((f) => f.name === 'label').length, 1);
  const outExtra = out.fields.find((f) => f.name === 'extra');
  assert.equal(outExtra.optional, true);

  const desc = resolveInterface(model, 'GPUDesc');
  const constants = desc.fields.find((f) => f.name === 'constants');
  assert.equal(constants.type.kind, 'record');
  const entries = desc.fields.find((f) => f.name === 'entries');
  assert.equal(entries.type.kind, 'array');
  assert.equal(entries.type.item.kind, 'union');

  const mixed = resolveInterface(model, 'GPUMixed');
  const sbg = mixed.methods.find((m) => m.name === 'setBindGroup');
  assert.equal(sbg.overloads[0].params[1].type.kind, 'union');
  assert.equal(sbg.overloads[0].params[2].type.kind, 'array');
});

test('parser is fail-closed on unsupported syntax, any params, rest params and conflicting merges', () => {
  assert.throws(() => parseFixture('interface GPUBad { f(x: any): undefined; }'), /explicit any/);
  assert.throws(() => parseFixture('interface GPUBad { f(...x: string[]): undefined; }'), /rest or default/);
  assert.throws(() => parseFixture('interface GPUBad { f({ a }: { a: string }): undefined; }'), /destructured/);
  assert.throws(() => parseFixture('interface GPUBad { f(x: string | number & {}): undefined; }'), /unsupported type syntax/);
  assert.throws(() => parseFixture('interface GPUBad { f(x: keyof typeof x): undefined; }'), /qualified type reference|unsupported/);
  assert.throws(() => parseFixture('interface GPUBad { f(): unknown; }'), /unsupported type syntax/);
  assert.throws(() => parseFixture('interface GPUBad { x: string; } interface GPUBad { x: number; }'), /conflicting/);
  const mergedOverloads = parseFixture('interface GPUBad { f(): undefined; } interface GPUBad { f(x: string): undefined; }');
  assert.equal(resolveInterface(mergedOverloads, 'GPUBad').methods[0].overloads.length, 2);
  assert.throws(() => parseFixture('interface GPUBad { f(): undefined; } interface GPUBad { f(x: string): undefined; } interface GPUBad { [k: string]: string; }'), /unsupported interface member/);
  assert.throws(() => parseFixture('interface GPUBad implements GPUBase { }'), /non-extends heritage/);
  assert.throws(() => parseFixture('interface GPUBad { f(x: A.B): undefined; }'), /qualified type reference/);
});

test('pinned @webgpu/types model contains root GPU interface, merged GPUDevice and exact overloads', () => {
  const model = loadWebgpuModel(root);
  assert.equal(model.interfaces.length, 106);
  const names = new Set(model.interfaces.map((i) => i.name));
  assert.ok(names.has('GPU'));
  assert.equal(Object.keys(model.unions).length, 34);

  const cmdEnc = resolveInterface(model, 'GPUCommandEncoder');
  const copy = cmdEnc.methods.find((m) => m.name === 'copyBufferToBuffer');
  assert.equal(copy.overloads.length, 2);
  assert.deepEqual(copy.overloads[0].params.map((p) => p.name), ['source', 'destination', 'size']);
  assert.deepEqual(copy.overloads[1].params.map((p) => p.name), ['source', 'sourceOffset', 'destination', 'destinationOffset', 'size']);
  assert.equal(copy.overloads[1].params[4].optional, true);

  const rp = resolveInterface(model, 'GPURenderPassEncoder');
  const sbg = rp.methods.find((m) => m.name === 'setBindGroup');
  assert.equal(sbg.overloads.length, 2);
  assert.equal(sbg.overloads[0].params.length, 3);
  assert.equal(sbg.overloads[1].params.length, 5);

  const prog = resolveInterface(model, 'GPUProgrammableStage');
  const entryPoint = prog.fields.find((f) => f.name === 'entryPoint');
  assert.equal(entryPoint.optional, true);
  const cfg = resolveInterface(model, 'GPUCanvasConfigurationOut');
  assert.equal(cfg.fields.find((f) => f.name === 'viewFormats').optional, false);
  assert.equal(cfg.fields.find((f) => f.name === 'colorSpace').optional, false);
});

test('shared mapping classifies all 106 interfaces and derives field/handle expectations without gaps', () => {
  const model = loadWebgpuModel(root);
  for (const it of model.interfaces) {
    const cls = map.interfaceClassification(model, it.name);
    assert.ok(cls.classification, `${it.name} classification`);
  }
  // Enum mapping matches every string-union alias from the model except GPUFeatureName.
  for (const u of Object.keys(model.unions)) {
    if (u === 'GPUFeatureName') continue;
    assert.ok(map.ENUM_TYPE_MAP.has(u), `enum ${u} mapped`);
  }
  for (const [iface, structName] of Object.entries(map.DATA_STRUCT)) {
    const r = resolveInterface(model, iface);
    for (const f of r.fields) {
      const spec = map.expectedFieldSpec(iface, f);
      if (spec.skipEnumField) continue;
      if (spec.flatten) {
        for (const sub of spec.flatten) assert.equal(typeof sub.type, 'string');
        continue;
      }
      assert.equal(typeof spec.type, 'string');
      assert.ok(!spec.type.includes('undefined'), `${structName}.${spec.fieldName}`);
      if (f.optional && !spec.type.endsWith('?')) {
        assert.ok(spec.mbDefault, `${iface}.${f.name} needs a MoonBit default`);
        assert.ok(spec.webgpuDefault, `${iface}.${f.name} needs its WebGPU default evidence`);
        assert.ok(spec.testEvidence, `${iface}.${f.name} needs test evidence for its default expansion`);
      }
    }
  }
  for (const [iface, handleType] of Object.entries(map.HANDLE_MAP)) {
    const r = resolveInterface(model, iface);
    const rules = map.expectedHandleMethodRules(model, iface, handleType, r.methods);
    for (const rule of rules) {
      if (rule.classification === 'exclude') {
        assert.ok(rule.reason && rule.reason.length > 10);
        continue;
      }
      assert.equal(typeof rule.mbtiReturns, 'string');
      for (const p of rule.mbtiParams) assert.equal(typeof p.type, 'string');
    }
  }

  // Optional -> non-optional canonicalization without a proven default must
  // fail closed rather than silently inventing a value.
  const featureRule = map.FIELD_TYPE_RULES['GPUDeviceDescriptor.requiredFeatures'];
  const savedDefault = featureRule.mbDefault;
  try {
    delete featureRule.mbDefault;
    const device = resolveInterface(model, 'GPUDeviceDescriptor');
    const field = device.fields.find((f) => f.name === 'requiredFeatures');
    assert.throws(() => map.expectedFieldSpec('GPUDeviceDescriptor', field), /without registered defaults and test evidence/);
  } finally {
    featureRule.mbDefault = savedDefault;
  }
});

test('check_model completeness: adding an unclassified schema interface fails classification', () => {
  const model = loadWebgpuModel(root);
  const cloned = { ...model, interfaces: [...model.interfaces, { name: 'GPUNewUnreviewedThing', heritage: [], heritageNames: [], methods: [], fields: [], declarations: 1 }] };
  assert.throws(() => map.interfaceClassification(cloned, 'GPUNewUnreviewedThing'), /unclassified schema interface/);
});

test('mbti parser reads struct fields, enums, consts and method parameter shapes', () => {
  const parsed = parseMbti(`
package "andares/moonbaby/gpu"

pub const BUFFER_USAGE_MAP_READ : Int32

pub(all) enum BindingResource {
  Buffer(BufferBinding)
  Sampler(Sampler)
  ExternalTexture(ExternalTexture)
}

pub(all) struct Demo {
  name : String
  items : Array[Item?]
}

pub fn Buffer::map_async(Self, Int32, on_done~ : () -> Unit, on_error? : (GpuError) -> Unit, offset? : Int64) -> Unit
`);
  assert.equal(parsed.structs.get('Demo').get('items'), 'Array[Item?]');
  assert.equal(parsed.enums.get('BindingResource').length, 3);
  assert.deepEqual(parsed.enums.get('BindingResource')[0].params, ['BufferBinding']);
  assert.deepEqual(parsed.consts.get('BUFFER_USAGE_MAP_READ'), { type: 'Int32', value: null });
  const fn = parsed.fns.get('Buffer::map_async');
  assert.equal(fn.params.length, 5);
  assert.equal(fn.params[2].mode, 'label');
  assert.equal(fn.params[2].label, 'on_done');
  assert.equal(fn.params[3].mode, 'optlabel');
  assert.equal(fn.params[4].type, 'Int64');
  assert.equal(normalizeType('( GpuError ) -> Unit'), '(GpuError) -> Unit');
});

test('code generators emit full signature schema, real converters and per-overload call shells deterministically', () => {
  const model = loadWebgpuModel(root);
  const header = '// provenance test\n';
  const s1 = buildSchemaCode(model, header);
  const s2 = buildSchemaCode(model, header);
  assert.equal(s1, s2);
  assert.ok(s1.includes('"copyBufferToBuffer"'));
  assert.ok(s1.includes('webgpu_parser_version'));

  const d = buildDescriptorsCode(model, header);
  assert.equal(d.fnNames.length, 53);
  assert.ok(d.code.includes('fn js_buffer_descriptor(d : @gpu.BufferDescriptor)'));
  assert.ok(d.code.includes('fn js_compute_pipeline_descriptor(self : JsBackend'));
  assert.ok(d.code.includes('js_binding_resource(self, d.resource)'));

  const c = buildCallsCode(model, header);
  assert.ok(c.fnNames.includes('call_gpu_command_encoder_copy_buffer_to_buffer_ov0'));
  assert.ok(c.fnNames.includes('call_gpu_command_encoder_copy_buffer_to_buffer_ov1'));
  assert.ok(c.fnNames.includes('call_gpu_render_pass_encoder_set_bind_group_ov1'));
  // custom-adapter Promise methods do not generate parallel sync shells
  assert.ok(!c.fnNames.includes('call_gpu_device_request_device'));
  assert.ok(!c.fnNames.includes('call_gpu_buffer_map_async'));
});

test('signature gate catches type, optionality, return, enum, flag and reachability violations (negative tests)', () => {
  const load = (p) => fs.readFileSync(path.join(root, p), 'utf8');
  const base = {
    model: loadWebgpuModel(root),
    mbtiText: load('moonbaby/gpu/pkg.generated.mbti'),
    backendText: load('moonbaby/gpu/js/backend.mbt'),
    convertText: load('moonbaby/gpu/js/convert.mbt'),
    genDescText: load('moonbaby/gpu/js/generated_webgpu_descriptors.mbt'),
    genCallsText: load('moonbaby/gpu/js/generated_webgpu_calls.mbt'),
  };
  const baseline = runSurfaceCheck(base);
  assert.equal(baseline.errors.length, 0, 'baseline must pass');
  assert.equal(baseline.summary.counts['data-struct'], Object.keys(map.DATA_STRUCT).length);

  // 1. struct field type mismatch
  const m1 = structuredClone(base);
  m1.mbtiText = m1.mbtiText.replace('  entry_point : String?', '  entry_point : String');
  assert.ok(runSurfaceCheck(m1).errors.some((e) => e.includes('struct field type mismatch')));

  // 2. handle method parameter optional / type mismatch
  const m2 = structuredClone(base);
  m2.mbtiText = m2.mbtiText.replace(
    'pub fn CommandEncoder::copy_buffer_to_buffer(Self, Buffer, Int64, Buffer, Int64, size? : Int64) -> Unit',
    'pub fn CommandEncoder::copy_buffer_to_buffer(Self, Buffer, Int64, Buffer, Int64, Int64) -> Unit',
  );
  assert.ok(runSurfaceCheck(m2).errors.some((e) => e.includes('CommandEncoder::copy_buffer_to_buffer')));

  // 3. wrong return type
  const m3 = structuredClone(base);
  m3.mbtiText = m3.mbtiText.replace('pub fn Texture::width(Self) -> Int32', 'pub fn Texture::width(Self) -> Int64');
  assert.ok(runSurfaceCheck(m3).errors.some((e) => e.includes('Texture::width')));

  // 4. enum variant payload mismatch
  const m4 = structuredClone(base);
  m4.mbtiText = m4.mbtiText.replace('  Buffer(BufferBinding)\n', '  Buffer(Buffer)\n');
  assert.ok(runSurfaceCheck(m4).errors.some((e) => e.includes('enum variant payload mismatch')));

  // 5. flag constant missing
  const m5 = structuredClone(base);
  m5.mbtiText = m5.mbtiText.replace(/pub const BUFFER_USAGE_COPY_DST : Int32[^\n]*\n/, '');
  assert.ok(runSurfaceCheck(m5).errors.some((e) => e.includes('BUFFER_USAGE_COPY_DST')));

  // 6. handwritten parallel converter duplication is rejected
  const m6 = structuredClone(base);
  m6.convertText += '\nfn js_buffer_descriptor(d : Int32) -> Int32 { d }\n';
  assert.ok(runSurfaceCheck(m6).errors.some((e) => e.includes('handwritten duplicate')));

  // 7. direct backend self.invoke bypassing generated shell is rejected
  const m7 = structuredClone(base);
  m7.backendText += '\nfn bypass(self : JsBackend, device : Int32) -> @mjs.JsValue {\n  let _ = self.invoke(device, self.lookup(device), "draw", [])\n  self.get_prop(device, self.lookup(device), "features")\n}\n';
  const bypassErrors = runSurfaceCheck(m7).errors;
  assert.ok(bypassErrors.some((e) => e.includes('draw') && e.includes('directly')));
  assert.ok(bypassErrors.some((e) => e.includes('features') && e.includes('property')));

  // 8. dead generated island is rejected
  const m8 = structuredClone(base);
  m8.genCallsText += '\nfn call_unused_island(self : JsBackend, context_id : Int32, obj : @mjs.JsValue) -> @mjs.JsValue { self.get_prop(context_id, obj, "x") }\n';
  assert.ok(runSurfaceCheck(m8).errors.some((e) => e.includes('not reachable from handwritten')));

  // 9. removing any WebGPU string enum variant is rejected, not just the
  // resource-union enums used by descriptor tests.
  const m9 = structuredClone(base);
  m9.mbtiText = m9.mbtiText.replace('  Rgba8Unorm\n', '');
  const enumErrors = runSurfaceCheck(m9).errors;
  assert.ok(enumErrors.some((e) => e.includes('TextureFormat') && e.includes('Rgba8Unorm')));

  // 10. a positive but incorrect flag value is also a signature/contract
  // regression; checking only Int32 and > 0 is insufficient.
  const m10 = structuredClone(base);
  m10.mbtiText = m10.mbtiText.replace(
    'pub const BUFFER_USAGE_COPY_DST : Int32 = 0x0008',
    'pub const BUFFER_USAGE_COPY_DST : Int32 = 0x0004',
  );
  assert.ok(runSurfaceCheck(m10).errors.some((e) => e.includes('BUFFER_USAGE_COPY_DST value mismatch')));
});

test('unsigned 32-bit WebGPU typedefs emit set_u32 (unsigned JS number, not sign-extended Int32)', () => {
  const model = loadWebgpuModel(root);
  const { code } = buildDescriptorsCode(model, '// u32 test\n');
  assert.ok(code.includes('set_u32(o, "stencilReadMask", d.stencil_read_mask)'));
  assert.ok(code.includes('set_u32(o, "stencilWriteMask", d.stencil_write_mask)'));
  assert.ok(code.includes('set_u32(o, "mask", d.mask)'));
  assert.ok(!code.includes('set_i32(o, "stencilReadMask"'));
  // Signed Int32 fields (depthBias) still use set_i32, and Int64 (GPUSize64) uses set_i64.
  assert.ok(code.includes('set_i32(o, "depthBias", d.depth_bias)'));
});

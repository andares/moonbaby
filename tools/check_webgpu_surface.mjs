#!/usr/bin/env node
// Signature-level completeness gate for the WebGPU-shaped `gpu` contract and
// `gpu/js` generated bindings. Parses the pinned @webgpu/types via TypeScript
// AST (normalized model), reads public `pkg.generated.mbti` signatures and
// verifies parameter/field types, optionality, return types, overloads,
// nullable collection slots, enums, flags, generated-function reachability,
// and absence of parallel handwritten conversion/invocation tables.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadWebgpuModel, resolveInterface } from './webgpu_schema.mjs';
import {
  HANDLE_MAP,
  DATA_STRUCT,
  ENUM_SPECS,
  enumVariantIdent,
  FLAG_SPECS,
  FLAG_VALUES,
  ABSTRACT_HANDLE_MAP,
  SPECIAL_INTERFACE_RULES,
  ENUM_RESOURCE_FIELD_RULES,
  DESCRIPTOR_GENERATION_SPECS,
  interfaceClassification,
  expectedFieldSpec,
  expectedHandleMethodRules,
  expectedHandleFieldSpecs,
  expectedEnumVariants,
  ASYNC_METHOD_RULES,
  CUSTOM_METHOD_REASONS,
} from './webgpu_contract_map.mjs';
import { parseMbti, normalizeType, normalizeExpectedParam } from './mbti.mjs';
import { callShellName, propShellName } from './webgpu_codegen.mjs';

function slimParam(p) {
  return { mode: p.mode, label: p.label, type: normalizeType(p.type) };
}

function paramsEqual(actualParams, expectedSpecs) {
  const exp = expectedSpecs.map(normalizeExpectedParam).map(slimParam);
  const act = actualParams.map(slimParam);
  if (act.length !== exp.length) return false;
  for (let i = 0; i < exp.length; i++) {
    if (act[i].mode !== exp[i].mode) return false;
    if (act[i].type !== exp[i].type) return false;
    if (exp[i].label !== null && act[i].label !== exp[i].label) return false;
  }
  return true;
}

function checkMethodSig(mbti, errors, handle, method, expectedParams, expectedReturns, label) {
  const fn = mbti.fns.get(`${handle}::${method}`);
  if (!fn) {
    errors.push(`missing contract method: ${handle}::${method} (${label})`);
    return;
  }
  if (fn.params.length === 0 || fn.params[0].type !== 'Self' && fn.params[0].type !== handle) {
    errors.push(`method missing Self receiver: ${handle}::${method}`);
    return;
  }
  const rest = fn.params.slice(1);
  if (!paramsEqual(rest, expectedParams) || fn.returns !== normalizeType(expectedReturns)) {
    const expText = expectedParams
      .map((p) => {
        const e = normalizeExpectedParam(p);
        if (e.mode === 'pos') return e.type;
        if (e.mode === 'optlabel') return `${e.label}? : ${e.type}`;
        return `${e.label}~ : ${e.type}`;
      })
      .join(', ');
    errors.push(
      `signature mismatch: ${handle}::${method} (${label}) expected (${expText}) -> ${expectedReturns}, got ${JSON.stringify(rest.map(slimParam))} -> ${fn.returns}`,
    );
  }
}

// Parse top-level function definitions inside a MoonBit source file into a map
// name -> body text (used to verify generated functions have real call sites).
function extractFnBodies(source) {
  const out = new Map();
  const re = /^fn ([A-Za-z0-9_]+)\(/gm;
  let m;
  while ((m = re.exec(source))) {
    const name = m[1];
    const open = source.indexOf('{', m.index);
    if (open === -1) continue;
    let depth = 0;
    let i = open;
    for (; i < source.length; i++) {
      if (source[i] === '{') depth++;
      else if (source[i] === '}') {
        depth--;
        if (depth === 0) break;
      }
    }
    out.set(name, source.slice(open + 1, i));
  }
  return out;
}

function checkHandwrittenBypasses(backendText, errors) {
  const customAllowedMethods = new Set();
  for (const k of Object.keys(ASYNC_METHOD_RULES)) customAllowedMethods.add(k.split('.')[1]);
  for (const key of Object.keys(CUSTOM_METHOD_REASONS)) customAllowedMethods.add(key.split('.')[1]);

  // Match across nested receiver/argument calls such as
  // `self.invoke(device, self.lookup(device), "draw", [])`. Restricting the
  // prefix to `[^)]*` silently misses the realistic bypass shape.
  const methodNameCalls = [
    ...backendText.matchAll(/\bself\.invoke\([\s\S]*?,\s*"([A-Za-z]+)"\s*,/g),
    ...backendText.matchAll(/\bjs_invoke\([\s\S]*?,\s*"([A-Za-z]+)"\s*,/g),
  ];
  for (const m of methodNameCalls) {
    const methodName = m[1];
    if (!customAllowedMethods.has(methodName)) {
      errors.push(`backend.mbt invokes WebGPU method "${methodName}" directly instead of generated call shell`);
    }
  }

  // No ordinary property read should bypass a generated property shell. The
  // literal js_prop keys below belong to the custom GPUCompilationInfo DTO
  // adapter; js_prop(obj, key) inside the shared error-catching helper has no
  // literal key and is therefore not flagged.
  for (const m of backendText.matchAll(/\bself\.get_prop\([\s\S]*?,\s*"([A-Za-z]+)"\s*\)/g)) {
    errors.push(`backend.mbt reads WebGPU property "${m[1]}" directly instead of generated property shell`);
  }
  const customCompilationInfoProps = new Set(['messages', 'type', 'message', 'lineNum', 'linePos', 'offset', 'length']);
  for (const m of backendText.matchAll(/\bjs_prop\([\s\S]*?,\s*"([A-Za-z]+)"\s*\)/g)) {
    if (!customCompilationInfoProps.has(m[1])) {
      errors.push(`backend.mbt reads property "${m[1]}" through unregistered custom js_prop adapter`);
    }
  }
}

export function runSurfaceCheck(inputs) {
  const { model, mbtiText, backendText, convertText, genDescText, genCallsText } = inputs;
  const mbti = parseMbti(mbtiText);
  const errors = [];

  // 1. Interface classification: no interface can be dropped or unclassified.
  const counts = { handle: 0, 'data-struct': 0, flags: 0, other: 0 };
  for (const it of model.interfaces) {
    try {
      const cls = interfaceClassification(model, it.name);
      if (cls.classification === 'handle') counts.handle++;
      else if (cls.classification === 'data-struct') counts['data-struct']++;
      else if (cls.classification === 'flags') counts.flags++;
      else counts.other++;
      const resolved = resolveInterface(model, it.name);
      const allowedBases = new Set(['EventTarget', 'Event', 'DOMException']);
      if (Object.prototype.hasOwnProperty.call(SPECIAL_INTERFACE_RULES, it.name)) {
        allowedBases.add('EventInit');
      }
      for (const base of resolved.externalBases) {
        if (!allowedBases.has(base)) {
          errors.push(`unaccounted external heritage ${base} on ${it.name}`);
        }
      }
    } catch (e) {
      errors.push(`interface classification error: ${e.message}`);
    }
  }

  // 2. Handle interfaces: methods, overloads and object properties vs .mbti.
  for (const [iface, handle] of Object.entries(HANDLE_MAP)) {
    const r = resolveInterface(model, iface);
    let mRules;
    try {
      mRules = expectedHandleMethodRules(model, iface, handle, r.methods);
    } catch (e) {
      errors.push(`method rule derivation failed for ${iface}: ${e.message}`);
      continue;
    }
    for (const mr of mRules) {
      if (mr.classification === 'exclude') {
        if (!mr.reason || mr.reason.length < 15) {
          errors.push(`exclude method without concrete reason: ${mr.key}`);
        }
        continue;
      }
      // For generate methods, verify the MoonBit method signature AND each generated raw shell.
      checkMethodSig(
        mbti,
        errors,
        mr.targetHandle,
        mr.targetMethod,
        mr.mbtiParams,
        mr.mbtiReturns,
        `${mr.key} [${mr.classification}]`,
      );
      if (mr.classification === 'generate') {
        const ifaceInHandle = Object.keys(HANDLE_MAP).find((k) => HANDLE_MAP[k] === mr.targetHandle && k === iface) || iface;
        const resolvedForOverloadCount = r.methods.find((m) => m.name === mr.methodName);
        for (const ov of resolvedForOverloadCount ? resolvedForOverloadCount.overloads : []) {
          const rawName = callShellName(ifaceInHandle, mr.methodName, ov.ordinal, resolvedForOverloadCount.overloads.length);
          if (!genCallsText.includes(`fn ${rawName}(`)) {
            errors.push(`missing generated raw call shell: ${rawName} for ${mr.key} overload ${ov.ordinal}`);
          }
        }
      }
    }
    const fRules = expectedHandleFieldSpecs(iface, handle, r.fields);
    for (const fr of fRules) {
      if (fr.classification === 'exclude') {
        if (!fr.reason) errors.push(`excluded handle field without reason: ${iface}.${fr.name}`);
        continue;
      }
      checkMethodSig(
        mbti,
        errors,
        fr.handle,
        fr.method,
        fr.expected.params,
        fr.expected.returns,
        `${iface}.${fr.name} [property]`,
      );
      if (fr.classification === 'generate') {
        const pname = propShellName(iface, fr.name);
        if (!genCallsText.includes(`fn ${pname}(`)) {
          errors.push(`missing generated property shell: ${pname}`);
        }
      }
    }
  }

  // Abstract pipeline base interface inheritance explicitly checked on targets.
  for (const handleType of ABSTRACT_HANDLE_MAP.GPUPipelineBase) {
    checkMethodSig(
      mbti,
      errors,
      handleType,
      'get_bind_group_layout',
      [{ positional: true, type: 'Int32' }],
      'BindGroupLayout',
      'GPUPipelineBase.getBindGroupLayout inherited',
    );
  }

  // 3. Data / descriptor structs vs .mbti struct fields and enums.
  for (const [iface, structName] of Object.entries(DATA_STRUCT)) {
    const fields = mbti.structs.get(structName);
    if (!fields) {
      errors.push(`missing contract struct ${structName} for ${iface}`);
      continue;
    }
    const r = resolveInterface(model, iface);
    for (const f of r.fields) {
      let exp;
      try {
        exp = expectedFieldSpec(iface, f);
      } catch (e) {
        errors.push(`field expectation error ${iface}.${f.name}: ${e.message}`);
        continue;
      }
      if (exp.skipEnumField) continue;
      if (exp.flatten) {
        for (const sub of exp.flatten) {
          const got = fields.get(sub.field);
          if (got !== sub.type) {
            errors.push(`flattened field mismatch ${structName}.${sub.field} (${iface}.${f.name}): expected ${sub.type}, got ${got}`);
          }
        }
        continue;
      }
      const got = fields.get(exp.fieldName);
      if (got === undefined) {
        errors.push(`missing struct field ${structName}.${exp.fieldName} (for ${iface}.${fieldLabel(f)})`);
      } else if (normalizeType(got) !== normalizeType(exp.type)) {
        errors.push(`struct field type mismatch ${structName}.${exp.fieldName} (${iface}.${fieldLabel(f)}): expected ${exp.type}, got ${got}`);
      }
    }
  }

  // Enum-backed union representations (closed one-of enums).
  const enumExpectations = expectedEnumVariants();
  for (const [iface, rule] of Object.entries(ENUM_RESOURCE_FIELD_RULES)) {
    const structName = DATA_STRUCT[iface];
    const fields = mbti.structs.get(structName) || new Map();
    if (fields.get(rule.field) !== rule.type) {
      errors.push(`enum resource field mismatch ${structName}.${rule.field}: expected ${rule.type}, got ${fields.get(rule.field)}`);
    }
  }
  checkEnumVariants(mbti, errors, 'BindGroupLayoutEntryResource', enumExpectations.BindGroupLayoutEntryResource);
  checkEnumVariants(mbti, errors, 'BindingResource', enumExpectations.BindingResource);

  // Every generated WebGPU string enum must exactly match the pinned source
  // union, not merely contain one or two variants used by the current tests.
  for (const [tsName, mbName] of ENUM_SPECS) {
    const values = model.unions[tsName];
    if (!values) {
      errors.push(`missing source string union ${tsName} for ${mbName}`);
      continue;
    }
    checkEnumVariants(
      mbti,
      errors,
      mbName,
      values.map((value) => ({ name: enumVariantIdent(value), params: [] })),
    );
  }

  // Special adapter interfaces: verify their concrete target signatures exist.
  for (const [iface, rule] of Object.entries(SPECIAL_INTERFACE_RULES)) {
    if (rule.classification === 'custom-adapter' && rule.struct) {
      const fields = mbti.structs.get(rule.struct);
      if (!fields || fields.get('message') !== 'String') {
        errors.push(`custom error target ${rule.struct} missing message : String (${iface})`);
      }
    }
    if (rule.classification === 'custom-adapter' && rule.targetMethod) {
      const { handle, method } = rule.targetMethod;
      if (!mbti.fns.has(`${handle}::${method}`)) {
        errors.push(`custom adapter target method missing: ${handle}::${method} (${iface})`);
      }
    }
  }
  // Also verify concrete custom-adapter method contracts against ASYNC_METHOD_RULES already covered via handles.

  // 4. Flag constants in .mbti (Int32).
  for (const [iface, prefix] of Object.entries(FLAG_SPECS)) {
    const it = model.interfaces.find((x) => x.name === iface);
    for (const f of it ? it.fields : []) {
      const cname = `${prefix}_${f.name}`;
      const info = mbti.consts.get(cname);
      if (!info || info.type !== 'Int32') {
        errors.push(`flag constant ${cname} missing or wrong type in .mbti (expected Int32, got ${JSON.stringify(info)})`);
        continue;
      }
      const expectedValue = FLAG_VALUES[iface] && FLAG_VALUES[iface][f.name];
      if (typeof expectedValue !== 'number') {
        errors.push(`flag ${iface}.${f.name} has no registered value in webgpu_contract_map`);
        continue;
      }
      const actualValue = info.value === null ? NaN : Number(info.value);
      if (!Number.isFinite(actualValue) || actualValue !== expectedValue) {
        errors.push(`flag constant ${cname} value mismatch: expected ${expectedValue}, got ${info.value}`);
      }
    }
  }

  // 5. Generated descriptors & call shells: real, reachable from handwritten
  // backend/adapter code, and not duplicated by handwritten functions.
  const descFns = extractFnBodies(genDescText);
  const callFns = extractFnBodies(genCallsText);
  for (const spec of DESCRIPTOR_GENERATION_SPECS) {
    if (!descFns.has(spec.fnName)) {
      errors.push(`generated descriptor missing from file: ${spec.fnName}`);
    }
    if (convertText.includes(`fn ${spec.fnName}(`) || backendText.includes(`fn ${spec.fnName}(`)) {
      errors.push(`handwritten duplicate of generated descriptor: ${spec.fnName}`);
    }
  }
  // Reachability from handwritten roots (`backend.mbt` + `convert.mbt` bodies).
  const handwrittenRootsText = backendText + '\n' + convertText;
  const allGenerated = new Map([...descFns, ...callFns]);
  const reachable = new Set();
  const queue = [];
  for (const name of allGenerated.keys()) {
    if (handwrittenRootsText.includes(name)) {
      reachable.add(name);
      queue.push(name);
    }
  }
  while (queue.length > 0) {
    const cur = queue.pop();
    const body = allGenerated.get(cur) || '';
    for (const next of allGenerated.keys()) {
      if (!reachable.has(next) && body.includes(next)) {
        reachable.add(next);
        queue.push(next);
      }
    }
  }
  for (const name of allGenerated.keys()) {
    if (!reachable.has(name)) {
      errors.push(`generated function is not reachable from handwritten backend/converters: ${name}`);
    }
  }
  for (const name of descFns.keys()) {
    if (!name.startsWith('js_')) errors.push(`unexpected symbol in generated_webgpu_descriptors.mbt: ${name}`);
  }

  // 6. Handwritten backend must not bypass generated method/property shells.
  checkHandwrittenBypasses(backendText, errors);

  // Provenance must mention both pinned sources.
  for (const [label, text] of [
    ['schema', genDescText],
    ['calls', genCallsText],
  ]) {
    if (!text.includes('@webgpu/types@0.1.74') || !text.includes('typescript@5.9.3')) {
      errors.push(`provenance header missing pinned versions in ${label}`);
    }
  }

  return {
    errors,
    summary: {
      interfaces: model.interfaces.length,
      handleInterfaces: Object.keys(HANDLE_MAP).length,
      dataStructs: new Set(Object.values(DATA_STRUCT)).size,
      flags: Object.keys(FLAG_SPECS).length,
      descriptorFns: descFns.size,
      callFns: callFns.size,
      counts,
    },
  };
}

function fieldLabel(f) {
  return f.name;
}

function checkEnumVariants(mbti, errors, enumName, expected) {
  const actual = mbti.enums.get(enumName);
  if (!actual) {
    errors.push(`missing enum ${enumName}`);
    return;
  }
  if (actual.length !== expected.length) {
    errors.push(`enum variant count mismatch ${enumName}: expected ${expected.length}, got ${actual.length}`);
  }
  for (const exp of expected) {
    const found = actual.find((v) => v.name === exp.name);
    if (!found) {
      errors.push(`missing enum variant ${enumName}.${exp.name}`);
      continue;
    }
    if (JSON.stringify(found.params.map(normalizeType)) !== JSON.stringify(exp.params.map(normalizeType))) {
      errors.push(`enum variant payload mismatch ${enumName}.${exp.name}: expected ${exp.params.join(',')}, got ${found.params.join(',')}`);
    }
  }
}

export function loadGateInputs(rootDir) {
  const model = loadWebgpuModel(rootDir);
  const read = (rel) => fs.readFileSync(path.join(rootDir, rel), 'utf8');
  return {
    model,
    mbtiText: read('moonbaby/gpu/pkg.generated.mbti'),
    backendText: read('moonbaby/gpu/js/backend.mbt'),
    convertText: read('moonbaby/gpu/js/convert.mbt'),
    genDescText: read('moonbaby/gpu/js/generated_webgpu_descriptors.mbt'),
    genCallsText: read('moonbaby/gpu/js/generated_webgpu_calls.mbt'),
  };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
  const res = runSurfaceCheck(loadGateInputs(root));
  if (res.errors.length > 0) {
    console.error(`check_webgpu_surface: FAIL (${res.errors.length} issues)`);
    for (const e of res.errors.slice(0, 80)) console.error('  ' + e);
    process.exit(1);
  }
  const s = res.summary;
  console.log(
    `check_webgpu_surface: OK (${s.interfaces} interfaces, ${s.handleInterfaces} handles, ${s.dataStructs} structs, ${s.descriptorFns} generated descriptors, ${s.callFns} generated call/prop shells verified against .mbti signatures)`,
  );
}

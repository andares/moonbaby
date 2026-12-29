// Normalized WebGPU declaration model parsed from the pinned
// @webgpu/types index.d.ts via the pinned TypeScript compiler API.
// Fail-closed: unsupported declaration/type syntax throws with line:column.

import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

export const WEBGPU_TYPES_VERSION = '0.1.74';
export const TYPESCRIPT_VERSION = '5.9.3';

export function loadTypeScript(rootDir) {
  const entry = path.resolve(rootDir, '.repos/typescript/lib/typescript.js');
  if (!fs.existsSync(entry)) {
    throw new Error('typescript compiler not found; run tools/fetch_typescript.sh');
  }
  const require = createRequire(import.meta.url);
  return require(entry);
}

function posOf(sourceFile, node) {
  const pos = node.getStart(sourceFile);
  const { line, character } = sourceFile.getLineAndCharacterOfPosition(pos);
  return `${line + 1}:${character + 1}`;
}

function fail(sourceFile, node, message) {
  throw new Error(`${message} at ${posOf(sourceFile, node)}`);
}

function canonicalJson(value) {
  return JSON.stringify(value);
}

export function snakeCase(name) {
  let out = '';
  for (let i = 0; i < name.length; i++) {
    const c = name[i];
    if (i > 0 && c >= 'A' && c <= 'Z') {
      const prev = name[i - 1];
      const next = name[i + 1];
      const boundary =
        (prev >= 'a' && prev <= 'z') ||
        ((prev >= 'A' && prev <= 'Z') && next && next >= 'a' && next <= 'z') ||
        (prev >= '0' && prev <= '9' && next && next >= 'a' && next <= 'z');
      if (boundary) out += '_';
    }
    out += c.toLowerCase();
  }
  return out;
}

export function typeText(t) {
  switch (t.kind) {
    case 'number':
    case 'string':
    case 'boolean':
    case 'void':
    case 'undefined':
    case 'null':
      return t.kind;
    case 'any-callback-result':
      return 'callback-any';
    case 'literal':
      return JSON.stringify(t.value);
    case 'ref':
    case 'type-param':
      return t.name;
    case 'array': {
      const inner = typeText(t.item);
      return t.item.kind === 'union' || t.item.kind === 'function' ? `(${inner})[]` : `${inner}[]`;
    }
    case 'set':
      return `ReadonlySet<${typeText(t.item)}>`;
    case 'record':
      return `Record<${typeText(t.key)}, ${typeText(t.value)}>`;
    case 'promise':
      return `Promise<${typeText(t.value)}>`;
    case 'operator':
      return `${t.op} ${typeText(t.target)}`;
    case 'indexed':
      return `${typeText(t.target)}[${typeText(t.index)}]`;
    case 'function':
      return `(${t.params.map((p) => `${p.name}${p.optional ? '?' : ''}: ${typeText(p.type)}`).join(', ')}) => ${typeText(t.result)}`;
    case 'union':
      return t.types.map(typeText).join(' | ');
    default:
      throw new Error(`unknown TypeExpr kind ${t.kind}`);
  }
}

export function splitNullable(type) {
  if (type.kind === 'null') {
    return { core: null, hasNull: true, hasUndefined: false };
  }
  if (type.kind === 'undefined' || type.kind === 'void') {
    return { core: null, hasNull: false, hasUndefined: true };
  }
  if (type.kind !== 'union') {
    return { core: type, hasNull: false, hasUndefined: false };
  }
  const others = type.types.filter(
    (x) => x.kind !== 'null' && x.kind !== 'undefined' && x.kind !== 'void',
  );
  const hasNull = type.types.some((x) => x.kind === 'null');
  const hasUndefined = type.types.some(
    (x) => x.kind === 'undefined' || x.kind === 'void',
  );
  let core = null;
  if (others.length === 1) core = others[0];
  else if (others.length > 1) core = makeUnion(others);
  return { core, hasNull, hasUndefined };
}

export function makeUnion(types) {
  const flat = [];
  const seen = new Set();
  const push = (t) => {
    if (t.kind === 'union') {
      for (const sub of t.types) push(sub);
      return;
    }
    const key = canonicalJson(t);
    if (!seen.has(key)) {
      seen.add(key);
      flat.push(t);
    }
  };
  for (const t of types) push(t);
  flat.sort((a, b) => canonicalJson(a).localeCompare(canonicalJson(b)));
  if (flat.length === 1) return flat[0];
  return { kind: 'union', types: flat };
}

function extractStringLiterals(type) {
  if (type.kind === 'literal' && typeof type.value === 'string') return [type.value];
  if (type.kind === 'union') {
    const out = [];
    for (const t of type.types) out.push(...extractStringLiterals(t));
    return out;
  }
  throw new Error(`expected string literal union, got ${typeText(type)}`);
}

function parseParam(ts, sourceFile, param, typeParams) {
  if (!ts.isIdentifier(param.name)) {
    fail(sourceFile, param.name, 'destructured parameter');
  }
  if (param.dotDotDotToken || param.initializer) {
    fail(sourceFile, param, 'rest or default-initializer parameter');
  }
  const rawType = parseTypeNode(ts, sourceFile, param.type, typeParams);
  const undefinedInUnion =
    rawType.kind === 'undefined' ||
    rawType.kind === 'void' ||
    (rawType.kind === 'union' &&
      rawType.types.some((t) => t.kind === 'undefined' || t.kind === 'void'));
  const optional = Boolean(param.questionToken) || undefinedInUnion;
  let type = rawType;
  if (optional && rawType.kind === 'union') {
    type = makeUnion(
      rawType.types.filter((t) => t.kind !== 'undefined' && t.kind !== 'void'),
    );
  }
  return { name: param.name.text, type, optional };
}

function parseField(ts, sourceFile, member) {
  if (!ts.isIdentifier(member.name) && !ts.isStringLiteral(member.name)) {
    fail(sourceFile, member, 'non-identifier property name');
  }
  const name = member.name.text;
  if (name === '__brand') return null;
  if (!member.type) fail(sourceFile, member, 'field without type');
  const rawType = parseTypeNode(ts, sourceFile, member.type);
  const optional =
    Boolean(member.questionToken) ||
    rawType.kind === 'undefined' ||
    (rawType.kind === 'union' &&
      rawType.types.some((t) => t.kind === 'undefined'));
  let type = rawType;
  if (optional && rawType.kind === 'union') {
    type = makeUnion(
      rawType.types.filter((t) => t.kind !== 'undefined'),
    );
  } else if (optional && rawType.kind === 'undefined') {
    type = { kind: 'undefined' };
  }
  return {
    name,
    type,
    optional,
    readonly: Boolean(
      member.modifiers &&
        member.modifiers.some((m) => m.kind === ts.SyntaxKind.ReadonlyKeyword),
    ),
  };
}

export function parseTypeNode(ts, sourceFile, node, typeParams = new Set()) {
  if (!node) fail(sourceFile, sourceFile, 'missing type annotation');
  switch (node.kind) {
    case ts.SyntaxKind.NumberKeyword:
      return { kind: 'number' };
    case ts.SyntaxKind.StringKeyword:
      return { kind: 'string' };
    case ts.SyntaxKind.BooleanKeyword:
      return { kind: 'boolean' };
    case ts.SyntaxKind.VoidKeyword:
      return { kind: 'void' };
    case ts.SyntaxKind.UndefinedKeyword:
      return { kind: 'undefined' };
    case ts.SyntaxKind.AnyKeyword:
      // Only used by addEventListener callback return in the schema; never
      // mapped to any MoonBit type.
      return { kind: 'any-callback-result' };
    case ts.SyntaxKind.LiteralType: {
      const lit = node.literal;
      if (ts.isStringLiteral(lit)) return { kind: 'literal', value: lit.text };
      if (ts.isNumericLiteral(lit)) return { kind: 'literal', value: Number(lit.text) };
      if (lit.kind === ts.SyntaxKind.NullKeyword) return { kind: 'null' };
      if (lit.kind === ts.SyntaxKind.TrueKeyword) return { kind: 'literal', value: true };
      if (lit.kind === ts.SyntaxKind.FalseKeyword) return { kind: 'literal', value: false };
      return fail(sourceFile, lit, 'unsupported literal type');
    }
    case ts.SyntaxKind.ParenthesizedType:
      return parseTypeNode(ts, sourceFile, node.type, typeParams);
    case ts.SyntaxKind.ArrayType:
      return {
        kind: 'array',
        item: parseTypeNode(ts, sourceFile, node.elementType, typeParams),
      };
    case ts.SyntaxKind.UnionType:
      return makeUnion(
        node.types.map((t) => parseTypeNode(ts, sourceFile, t, typeParams)),
      );
    case ts.SyntaxKind.TypeOperator: {
      const op =
        node.operator === ts.SyntaxKind.KeyOfKeyword
          ? 'keyof'
          : node.operator === ts.SyntaxKind.ReadonlyKeyword
            ? 'readonly'
            : null;
      if (!op) fail(sourceFile, node, 'unsupported type operator');
      return {
        kind: 'operator',
        op,
        target: parseTypeNode(ts, sourceFile, node.type, typeParams),
      };
    }
    case ts.SyntaxKind.IndexedAccessType:
      return {
        kind: 'indexed',
        target: parseTypeNode(ts, sourceFile, node.objectType, typeParams),
        index: parseTypeNode(ts, sourceFile, node.indexType, typeParams),
      };
    case ts.SyntaxKind.FunctionType: {
      const params = node.parameters.map((p) => parseParam(ts, sourceFile, p, typeParams));
      const result = parseTypeNode(ts, sourceFile, node.type, typeParams);
      return { kind: 'function', params, result };
    }
    case ts.SyntaxKind.TypeReference: {
      if (!ts.isIdentifier(node.typeName)) {
        fail(sourceFile, node.typeName, 'qualified type reference');
      }
      const name = node.typeName.text;
      if (typeParams.has(name)) {
        if (node.typeArguments) {
          fail(sourceFile, node, 'generic type argument on type parameter');
        }
        return { kind: 'type-param', name };
      }
      const args = node.typeArguments
        ? node.typeArguments.map((a) => parseTypeNode(ts, sourceFile, a, typeParams))
        : [];
      if (name === 'Array' || name === 'ReadonlyArray' || name === 'Iterable') {
        if (args.length !== 1) fail(sourceFile, node, `${name} arity`);
        return { kind: 'array', item: args[0] };
      }
      if (name === 'ReadonlySet') {
        if (args.length !== 1) fail(sourceFile, node, 'ReadonlySet arity');
        return { kind: 'set', item: args[0] };
      }
      if (name === 'Record') {
        if (args.length !== 2 || args[0].kind !== 'string') {
          fail(sourceFile, node, 'Record requires string keys');
        }
        return { kind: 'record', key: args[0], value: args[1] };
      }
      if (name === 'Promise') {
        if (args.length !== 1) fail(sourceFile, node, 'Promise arity');
        return { kind: 'promise', value: args[0] };
      }
      return { kind: 'ref', name, ...(args.length ? { args } : {}) };
    }
    default:
      return fail(sourceFile, node, `unsupported type syntax (${ts.SyntaxKind[node.kind]})`);
  }
}

function parseHeritageType(ts, sourceFile, typeNode) {
  if (!ts.isIdentifier(typeNode.expression)) {
    fail(sourceFile, typeNode, 'unsupported heritage expression');
  }
  const name = typeNode.expression.text;
  const args = (typeNode.typeArguments || []).map((a) => {
    // `Required<Omit<T, K>>`: T can itself be Omit<...>; parse via AST as a
    // structured heritage-ref so Omit fields are resolved accurately.
    if (ts.isTypeReferenceNode(a) && ts.isIdentifier(a.typeName) && (a.typeName.text === 'Omit' || a.typeName.text === 'Required')) {
      const argName = a.typeName.text;
      const subArgs = (a.typeArguments || []).map((x) => parseTypeNode(ts, sourceFile, x));
      return { kind: 'type-form', name: argName, args: subArgs };
    }
    return parseTypeNode(ts, sourceFile, a);
  });
  return { kind: 'heritage', name, args };
}

export function parseWebgpuSource(ts, sourceText, opts = {}) {
  const fileName = opts.fileName || 'index.d.ts';
  const sourceFile = ts.createSourceFile(
    fileName,
    sourceText,
    ts.ScriptTarget.Latest,
    true,
    ts.ScriptKind.TS,
  );
  const ifaceMap = new Map();
  const aliasMap = new Map();

  for (const node of sourceFile.statements) {
    if (ts.isInterfaceDeclaration(node)) {
      const name = node.name.text;
      if (!name.startsWith('GPU')) continue;
      if (!ifaceMap.has(name)) {
        ifaceMap.set(name, {
          name,
          heritage: [],
          methods: new Map(),
          fields: new Map(),
          declarations: 0,
        });
      }
      const entry = ifaceMap.get(name);
      entry.declarations += 1;
      for (const clause of node.heritageClauses || []) {
        if (clause.token !== ts.SyntaxKind.ExtendsKeyword) {
          fail(sourceFile, clause, 'non-extends heritage clause');
        }
        for (const h of clause.types) {
          entry.heritage.push(parseHeritageType(ts, sourceFile, h));
        }
      }
      for (const m of node.members) {
        if (ts.isPropertySignature(m)) {
          const field = parseField(ts, sourceFile, m);
          if (field) {
            const prev = entry.fields.get(field.name);
            if (prev && typeText(prev.type) !== typeText(field.type)) {
              fail(sourceFile, m, `conflicting merged field ${field.name}`);
            }
            entry.fields.set(field.name, field);
          }
        } else if (ts.isMethodSignature(m)) {
          if (!ts.isIdentifier(m.name)) {
            fail(sourceFile, m, 'computed method name');
          }
          const methodName = m.name.text;
          if (!entry.methods.has(methodName)) entry.methods.set(methodName, []);
          const typeParams = new Set((m.typeParameters || []).map((tp) => tp.name.text));
          const params = (m.parameters || []).map((p) => {
            if (p.type && p.type.kind === ts.SyntaxKind.AnyKeyword) {
              fail(sourceFile, p, 'explicit any method parameter');
            }
            return parseParam(ts, sourceFile, p, typeParams);
          });
          const returnType = m.type
            ? parseTypeNode(ts, sourceFile, m.type, typeParams)
            : fail(sourceFile, m, `method ${methodName} without return type`);
          entry.methods.get(methodName).push({
            params,
            returnType,
            hasTypeParameters: Boolean(m.typeParameters && m.typeParameters.length > 0),
          });
        } else {
          fail(sourceFile, m, `unsupported interface member ${ts.SyntaxKind[m.kind]}`);
        }
      }
    } else if (ts.isTypeAliasDeclaration(node)) {
      const name = node.name.text;
      if (name.startsWith('GPU') || name === 'PredefinedColorSpace') {
        const type = parseTypeNode(ts, sourceFile, node.type);
        let strings;
        if (node.type.kind === ts.SyntaxKind.LiteralType && ts.isStringLiteral(node.type.literal)) {
          strings = [node.type.literal.text];
        } else if (node.type.kind === ts.SyntaxKind.UnionType) {
          const lits = node.type.types.filter((t) => t.kind === ts.SyntaxKind.LiteralType && ts.isStringLiteral(t.literal));
          if (lits.length === node.type.types.length) {
            strings = lits.map((t) => t.literal.text);
          }
        }
        aliasMap.set(name, { name, kind: 'type-alias', type, ...(strings ? { strings } : {}) });
      }
    }
  }

  const interfaces = [...ifaceMap.values()]
    .map((it) => {
      const methods = [...it.methods.entries()]
        .sort((a, b) => a[0].localeCompare(b[0]))
        .map(([name, list]) => ({
          name,
          overloads: list.map((ov, ordinal) => ({ ordinal, ...ov })),
        }));
      const fields = [...it.fields.values()];
      return {
        name: it.name,
        heritage: it.heritage,
        heritageNames: it.heritage.map((h) => h.name),
        methods,
        fields,
        declarations: it.declarations,
      };
    })
    .sort((a, b) => a.name.localeCompare(b.name));

  const aliases = [...aliasMap.values()].sort((a, b) => a.name.localeCompare(b.name));
  const unions = {};
  for (const alias of aliases) {
    if (alias.strings) unions[alias.name] = [...alias.strings];
  }

  return {
    sourceVersion: opts.sourceVersion || WEBGPU_TYPES_VERSION,
    parserVersion: opts.parserVersion || TYPESCRIPT_VERSION,
    aliases,
    unions,
    interfaces,
  };
}

function expandTypeForm(model, form, resolveFn) {
  // Returns a list of { kind: 'fields', fields } or { kind: 'method-set', methods }
  // abstractly as a resolved `{ fields, methods, externalBases }` fragment.
  if (form.kind === 'heritage') {
    if (form.name === 'Omit' && form.args.length === 2) {
      const baseForm = form.args[0].kind === 'ref' ? { kind: 'type-form', name: form.args[0].name, args: form.args[0].args } : form.args[0];
      const base = expandTypeForm(model, baseForm, resolveFn);
      const omitNames = new Set(extractStringLiterals(form.args[1]));
      return {
        fields: base.fields.filter((f) => !omitNames.has(f.name)),
        methods: base.methods.filter((m) => !omitNames.has(m.name)),
        externalBases: base.externalBases,
      };
    }
    if (form.name === 'Required' && form.args.length === 1) {
      const inner = expandTypeForm(model, form.args[0], resolveFn);
      return {
        fields: inner.fields.map((f) => ({ ...f, optional: false })),
        methods: inner.methods,
        externalBases: inner.externalBases,
      };
    }
    if (model.interfaces.some((it) => it.name === form.name)) {
      return resolveFn(form.name);
    }
    return { fields: [], methods: [], externalBases: [form.name] };
  }
  if (form.kind === 'ref' || form.kind === 'type-form') {
    const fakeHeritage = { kind: 'heritage', name: form.name, args: form.args || [] };
    return expandTypeForm(model, fakeHeritage, resolveFn);
  }
  throw new Error(`unsupported heritage form ${JSON.stringify(form)}`);
}

export function resolveInterface(model, rootName) {
  const byName = new Map(model.interfaces.map((it) => [it.name, it]));
  const memo = new Map();

  const mergeMethods = (target, source) => {
    for (const m of source) {
      if (!target.has(m.name)) {
        target.set(m.name, m);
      } else {
        const combined = [...m.overloads, ...target.get(m.name).overloads];
        const dedup = [];
        const seen = new Set();
        for (const ov of combined) {
          const key = canonicalJson([
            ov.params.map((p) => [p.name, p.optional, typeText(p.type)]),
            typeText(ov.returnType),
          ]);
          if (!seen.has(key)) {
            seen.add(key);
            dedup.push({
              params: ov.params,
              returnType: ov.returnType,
              hasTypeParameters: ov.hasTypeParameters,
            });
          }
        }
        target.set(m.name, {
          name: m.name,
          overloads: dedup.map((ov, ordinal) => ({ ordinal, ...ov })),
        });
      }
    }
  };

  const resolveOne = (name) => {
    if (memo.has(name)) return memo.get(name);
    const it = byName.get(name);
    if (!it) throw new Error(`unknown GPU interface ${name}`);
    const fields = new Map();
    let methods = new Map();
    const externalBases = new Set();
    const resolveFn = (childName) => {
      const sub = resolveOne(childName);
      return { fields: sub.fields, methods: sub.methods, externalBases: sub.externalBases };
    };
    for (const h of it.heritage) {
      const part = expandTypeForm(model, h, resolveFn);
      for (const f of part.fields) fields.set(f.name, f);
      mergeMethods(methods, part.methods);
      for (const b of part.externalBases) externalBases.add(b);
    }
    for (const f of it.fields) fields.set(f.name, f);
    mergeMethods(methods, it.methods);
    const out = {
      name: it.name,
      heritage: it.heritageNames,
      externalBases: [...externalBases].sort(),
      fields: [...fields.values()],
      methods: [...methods.values()].sort((a, b) => a.name.localeCompare(b.name)),
    };
    memo.set(name, out);
    return out;
  };

  return resolveOne(rootName);
}

export function loadWebgpuModel(rootDir) {
  const ts = loadTypeScript(rootDir);
  const tsPkg = JSON.parse(
    fs.readFileSync(path.join(rootDir, '.repos/typescript/package.json'), 'utf8'),
  );
  if (tsPkg.version !== TYPESCRIPT_VERSION) {
    throw new Error(`TypeScript version mismatch: ${tsPkg.version} != ${TYPESCRIPT_VERSION}`);
  }
  const pkgJsonPath = path.join(rootDir, '.repos/@webgpu/types/package.json');
  const webgpuPkg = JSON.parse(fs.readFileSync(pkgJsonPath, 'utf8'));
  if (webgpuPkg.version !== WEBGPU_TYPES_VERSION) {
    throw new Error(`@webgpu/types version mismatch: ${webgpuPkg.version} != ${WEBGPU_TYPES_VERSION}`);
  }
  const input = path.join(rootDir, '.repos/@webgpu/types/dist/index.d.ts');
  return parseWebgpuSource(ts, fs.readFileSync(input, 'utf8'), {
    sourceVersion: webgpuPkg.version,
    parserVersion: tsPkg.version,
    fileName: 'index.d.ts',
  });
}

// Fields for a descriptor source that may be an interface or a type alias
// referencing an interface (e.g. `type GPUCommandBufferDescriptor = GPUObjectDescriptorBase`).
export function fieldsForSource(model, sourceName) {
  if (model.interfaces.some((it) => it.name === sourceName)) {
    return resolveInterface(model, sourceName).fields;
  }
  const alias = model.aliases.find((a) => a.name === sourceName);
  if (!alias) throw new Error(`descriptor source ${sourceName} not found in schema`);
  if (alias.type.kind === 'ref') return fieldsForSource(model, alias.type.name);
  throw new Error(`descriptor source alias ${sourceName} is not an interface ref`);
}

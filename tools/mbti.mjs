// Parser for MoonBit `pkg.generated.mbti` public interface files.
// Used by the signature-level WebGPU surface gate so parameter/field types,
// optionality and callback signatures are compared structurally.

export function normalizeType(s) {
  return s
    .trim()
    .replace(/\s+/g, ' ')
    .replace(/\(\s+/g, '(')
    .replace(/\s+\)/g, ')')
    .replace(/\[\s+/g, '[')
    .replace(/\s+\]/g, ']')
    .replace(/\s*,\s*/g, ', ');
}

function splitTopLevel(s, sep = ',') {
  const out = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (c === '[' || c === '(' || c === '{') depth++;
    else if (c === ']' || c === ')' || c === '}') depth--;
    else if (c === sep && depth === 0) {
      out.push(s.slice(start, i));
      start = i + 1;
    }
  }
  if (s.slice(start).trim() !== '') out.push(s.slice(start));
  return out;
}

function findTopLevelColon(s) {
  let depth = 0;
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (c === '[' || c === '(' || c === '{') depth++;
    else if (c === ']' || c === ')' || c === '}') depth--;
    else if (c === ':' && depth === 0) {
      // Skip `->` contexts (already inside parens) and `::` paths.
      if (s[i + 1] !== ':') return i;
    }
  }
  return -1;
}

export function parseFnParams(paramText) {
  return splitTopLevel(paramText)
    .map((raw) => raw.trim())
    .filter((x) => x !== '')
    .map((part) => {
      const colon = findTopLevelColon(part);
      if (colon === -1) {
        return {
          mode: 'pos',
          label: null,
          type: normalizeType(part),
          optionalArg: false,
          labeled: false,
        };
      }
      const namePart = part.slice(0, colon).trim();
      const type = normalizeType(part.slice(colon + 1));
      if (namePart.endsWith('?')) {
        const label = namePart.slice(0, -1);
        return { mode: 'optlabel', label, type, optionalArg: true, labeled: true };
      }
      if (namePart.endsWith('~')) {
        const label = namePart.slice(0, -1);
        return { mode: 'label', label, type, optionalArg: false, labeled: true };
      }
      return { mode: 'poslabel', label: namePart, type, optionalArg: false, labeled: false };
    });
}

function findMatchingParen(s, openIdx) {
  let depth = 0;
  for (let i = openIdx; i < s.length; i++) {
    if (s[i] === '(') depth++;
    else if (s[i] === ')') {
      depth--;
      if (depth === 0) return i;
    }
  }
  throw new Error(`unbalanced parentheses in mbti line: ${s}`);
}

export function parseMbti(text) {
  const structs = new Map();
  const enums = new Map();
  const fns = new Map();
  const consts = new Map();
  const lines = text.split('\n');
  let current = null;
  let currentKind = null;

  for (const raw of lines) {
    const line = raw.trimEnd();
    const structM = /^pub(?:\(all\))? struct (\w+)\s*\{/.exec(line.trim());
    const enumM = /^pub(?:\(all\))? enum (\w+)\s*\{/.exec(line.trim());
    if (structM) {
      current = new Map();
      currentKind = 'struct';
      structs.set(structM[1], current);
      continue;
    }
    if (enumM) {
      current = [];
      currentKind = 'enum';
      enums.set(enumM[1], current);
      continue;
    }
    if (line.trim() === '}' && current !== null) {
      current = null;
      currentKind = null;
      continue;
    }
    if (current !== null && line.startsWith('  ')) {
      const item = line.trim();
      if (currentKind === 'struct') {
        const fm = /^(?:mut )?(\w+)\s*:\s*(.+)$/.exec(item);
        if (fm) current.set(fm[1], normalizeType(fm[2]));
      } else if (currentKind === 'enum') {
        const vm = /^(\w+)(?:\((.*)\))?$/.exec(item);
        if (vm) {
          current.push({
            name: vm[1],
            params: vm[2] ? splitTopLevel(vm[2]).map(normalizeType) : [],
          });
        }
      }
      continue;
    }
    if (line.startsWith('pub const ')) {
      const cm = /^pub const (\w+)\s*:\s*([^=]+?)(?:\s*=\s*(.+))?$/.exec(line.trim());
      if (cm) {
        consts.set(cm[1], {
          type: normalizeType(cm[2]),
          value: cm[3] ? cm[3].trim() : null,
        });
      }
      continue;
    }
    if (line.startsWith('pub fn ')) {
      const rest = line.slice('pub fn '.length);
      const open = rest.indexOf('(');
      if (open === -1) continue;
      const close = findMatchingParen(rest, open);
      const name = rest.slice(0, open).trim();
      const paramText = rest.slice(open + 1, close);
      const tail = rest.slice(close + 1).trim();
      const rm = /^->\s*(.+)$/.exec(tail);
      const returns = rm ? normalizeType(rm[1]) : 'Unit';
      fns.set(name, { params: parseFnParams(paramText), returns });
    }
  }

  return { structs, enums, fns, consts };
}

// Convert a param expectation produced by webgpu_contract_map into the same
// normalized shape produced by parseFnParams.
export function normalizeExpectedParam(p) {
  if (p.positional) return { mode: 'pos', label: null, type: normalizeType(p.type) };
  const mode = p.optionalArg ? 'optlabel' : 'label';
  return { mode, label: p.name, type: normalizeType(p.type) };
}

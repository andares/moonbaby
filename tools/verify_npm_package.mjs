#!/usr/bin/env node
/**
 * Validates the built npm package directory (the output of
 * tools/build_npm_package.sh) before it is staged/published.
 *
 *   node tools/verify_npm_package.mjs <package-dir> <expected-version>
 *
 * Checks the fields npm trusted publishing relies on (name, version,
 * repository.url, license) and that every file referenced by exports/types
 * actually exists in the package directory.
 */
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const [dir, expectedVersion] = process.argv.slice(2);
if (!dir || !expectedVersion) {
  console.error('usage: node tools/verify_npm_package.mjs <dir> <expected-version>');
  process.exit(2);
}

const fail = (message) => {
  console.error(`verify_npm_package: ${message}`);
  process.exit(1);
};

const pkgPath = join(dir, 'package.json');
if (!existsSync(pkgPath)) fail(`missing ${pkgPath}`);
let pkg;
try {
  pkg = JSON.parse(readFileSync(pkgPath, 'utf8'));
} catch (error) {
  fail(`package.json is not valid JSON: ${error.message}`);
}

if (pkg.name !== 'moonbaby') fail(`name is ${pkg.name}, expected moonbaby`);
if (pkg.version !== expectedVersion) fail(`version is ${pkg.version}, expected ${expectedVersion}`);
if (pkg.repository?.url !== 'https://github.com/andares/moonbaby') {
  fail(`repository.url is ${pkg.repository?.url}, expected https://github.com/andares/moonbaby`);
}
if (pkg.license !== 'Apache-2.0') fail(`license is ${pkg.license}, expected Apache-2.0`);
if (pkg.type !== 'module') fail(`type is ${pkg.type}, expected module`);

const files = new Set(pkg.files ?? []);
for (const need of ['dist', 'README.md', 'LICENSE', 'NOTICE']) {
  if (!files.has(need)) fail(`files[] is missing ${need}`);
}

const referenced = new Set();
if (typeof pkg.types === 'string') referenced.add(pkg.types);
const collect = (value) => {
  if (typeof value === 'string') referenced.add(value);
  else if (value && typeof value === 'object') Object.values(value).forEach(collect);
};
collect(pkg.exports ?? {});

for (const rel of referenced) {
  const path = join(dir, rel);
  if (!existsSync(path)) fail(`exports/types reference a missing file: ${rel}`);
}
for (const rel of ['README.md', 'LICENSE', 'NOTICE', 'dist/moonbaby.js']) {
  if (!existsSync(join(dir, rel))) fail(`missing ${rel}`);
}

console.log(`verify_npm_package: OK (${pkg.name}@${pkg.version}, ${referenced.size} exported paths checked)`);

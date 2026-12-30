import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { buildGltfGoldens, EXPECTED_VERSION, emitGoldens } from './gen_gltf_goldens.mjs';
import { buildGltfFixtures, root } from './gen_gltf_fixtures.mjs';

test('pinned upstream version is 1.48.0', () => {
  const pkg = JSON.parse(fs.readFileSync(path.join(root, '.repos/@babylonjs/lite/package.json'), 'utf8'));
  assert.equal(pkg.version, EXPECTED_VERSION);
});

test('fixtures are deterministic and GLB magic is stable', () => {
  const a = buildGltfFixtures();
  const b = buildGltfFixtures();
  assert.deepEqual(Object.keys(a), Object.keys(b));
  for (const key of Object.keys(a)) {
    if (a[key] == null) continue;
    assert.ok(Buffer.compare(Buffer.from(a[key]), Buffer.from(b[key])) === 0, key);
    if (key.endsWith('_gltf')) assert.equal(a[key][0], 0x7b);
    else if (key.endsWith('_bin') || key.endsWith('_png')) assert.ok(a[key].length > 0);
    else assert.equal(a[key].readUInt32LE(0), 0x46546c67);
  }
});

test('golden ids are unique and include expected upstream cases', async () => {
  const entries = await buildGltfGoldens();
  const ids = entries.map((e) => e.id);
  assert.equal(new Set(ids).size, ids.length);
  for (const expected of [
    'core_position', 'core_indices', 'sparse_position',
    'interleave_p_stride', 'smooth_normals', 'color_vec4_u16', 'uv_u8',
  ]) {
    assert.ok(ids.includes(expected), expected);
  }
  assert.ok(entries.every((e) => e.values.every(Number.isFinite)));
  const output = emitGoldens(entries);
  assert.ok(output.includes('GltfNumberGolden'));
  assert.equal(output, emitGoldens(entries));
});

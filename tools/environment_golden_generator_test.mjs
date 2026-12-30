import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  EXPECTED_VERSION,
  assertPinnedVersion,
  assertUniqueIds,
  moonbitString,
  moonbitBytes,
  buildGoldens,
  renderGoldens,
} from './gen_environment_goldens.mjs';
import {
  root,
  encodePngRgba,
  encodeHdrRle,
  encodeHdrFlat,
  buildSyntheticEnv,
  buildKtx1Bc1,
  buildKtx2Uastc,
  formatMoonBitText,
} from './gen_environment_fixtures.mjs';

test('pinned upstream version check fails closed on mismatch', () => {
  assert.equal(assertPinnedVersion({ version: EXPECTED_VERSION }), EXPECTED_VERSION);
  assert.throws(() => assertPinnedVersion({ version: '9.99.0' }), /version mismatch/);
});

test('assertUniqueIds rejects duplicate or empty case ids', () => {
  assert.doesNotThrow(() => assertUniqueIds([{ id: 'a' }, { id: 'b' }]));
  assert.throws(() => assertUniqueIds([{ id: 'a' }, { id: 'a' }]), /duplicate golden case id/);
  assert.throws(() => assertUniqueIds([{ id: '' }]), /missing string id/);
});

test('MoonBit escaping rejects control characters and encodes bytes', () => {
  assert.equal(moonbitString('a"b\\c\nd'), '"a\\"b\\\\c\\nd"');
  assert.throws(() => moonbitString('a\x01b'), /control character/);
  assert.equal(moonbitBytes(Buffer.from([0, 255])), 'b"\\x00\\xff"');
});

test('fixture builders are deterministic and structurally valid', () => {
  const png1 = encodePngRgba(2, 1, new Uint8Array([1, 2, 3, 255, 4, 5, 6, 128]));
  const png2 = encodePngRgba(2, 1, new Uint8Array([1, 2, 3, 255, 4, 5, 6, 128]));
  assert.ok(png1.equals(png2));
  assert.throws(() => encodePngRgba(2, 1, new Uint8Array(3)), /bad data length/);

  assert.ok(encodeHdrRle(16, 2, () => [1, 2, 3, 128]).length > 40);
  assert.ok(encodeHdrFlat(2, 2, () => [1, 2, 3, 128]).length > 20);
  const env1 = buildSyntheticEnv(4);
  const env2 = buildSyntheticEnv(4);
  assert.ok(env1.equals(env2));
  assert.ok(buildKtx1Bc1(16, 8).length > 64);
  assert.equal(buildKtx2Uastc().length, 288);
});

test('generated golden files on disk reproduce byte-for-byte from upstream runtime', async () => {
  const g = await buildGoldens();
  const r = renderGoldens(g);
  const read = (p) => fs.readFileSync(path.join(root, p), 'utf8');
  assert.equal(read('moonbaby/environment/generated_environment_goldens.mbt'), r.environmentGolden);
  assert.equal(read('moonbaby/core/generated_background_goldens.mbt'), r.coreGolden);
  assert.equal(read('moonbaby/texture/generated_ktx_goldens.mbt'), r.textureGolden);
  assert.equal(read('moonbaby/core/generated_background_wgsl.mbt'), r.backgroundWgsl);
  assert.equal(read('moonbaby/material/generated_ibl_wgsl.mbt'), r.iblWgsl);
  // Sanity: golden arrays are non-empty and negative cases were verified against upstream.
  assert.ok(g.hdrGoldens.length >= 5);
  assert.ok(g.hdrErrors.length >= 10);
  assert.ok(g.ktxErrors.length >= 12);
  assert.ok(g.envErrCases.length >= 6);
  assert.ok(g.prefilterCases.length >= 3);
  assert.ok(g.skyGoldens.length >= 5);
});

test('formatMoonBitText formats MoonBit source deterministically', () => {
  const out = formatMoonBitText('pub let a:Int=1\npub let b:String="x"\n');
  assert.match(out, /pub let a : Int32 = 1/);
  assert.equal(out, formatMoonBitText('pub let a:Int=1\npub let b:String="x"\n'));
});

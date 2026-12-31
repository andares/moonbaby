import crypto from 'node:crypto';
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { buildGltfGoldens, assertPinnedVersion, EXPECTED_VERSION, emitGoldens } from './gen_gltf_goldens.mjs';
import {
  buildGltfFixtures,
  FIXTURE_SPECS,
  glbImageBytes,
  readGlbChunks,
  root,
  verifyOrmKtx2Fixture,
} from './gen_gltf_fixtures.mjs';

const EXPECTED_FIXTURE_FILES = [
  'core-triangle.glb',
  'interleaved-quad.glb',
  'sparse-triangle.glb',
  'instancing.glb',
  'texture-transform.glb',
  'basisu.glb',
  'orm-composite.glb',
  'orm-composite-ktx2.glb',
  'external.gltf',
  'external0.bin',
  'external1.bin',
  'external.png',
  'texture.webp',
  'webp.glb',
  'emissive-strength.glb',
  'unlit.glb',
  'punctual-lights.glb',
  'node-visibility.glb',
  'texture-transform-uv2.glb',
  'normal-scale.glb',
  'interleaved-attributes.glb',
  'bad-light.glb',
  'animation/animation-rig.glb',
  'animation/skin4-normalized.glb',
  'animation/skin8-interleaved.glb',
  'animation/anim-error-rotation-arity.glb',
  'animation/anim-error-cubic-layout.glb',
  'animation/anim-error-nonmonotonic-input.glb',
  'animation/anim-error-weights-arity.glb',
];

function sha256(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex');
}

test('pinned upstream version is 1.48.0', () => {
  const pkg = JSON.parse(fs.readFileSync(path.join(root, '.repos/@babylonjs/lite/package.json'), 'utf8'));
  assert.equal(pkg.version, EXPECTED_VERSION);
});

test('fixtures are deterministic and binary magic is stable', () => {
  const a = buildGltfFixtures();
  const b = buildGltfFixtures();
  const keys = FIXTURE_SPECS.map((s) => s.key);
  assert.deepEqual(FIXTURE_SPECS.map((s) => s.file), EXPECTED_FIXTURE_FILES);
  assert.deepEqual(Object.keys(a), keys);
  assert.deepEqual(Object.keys(b), keys);
  for (const spec of FIXTURE_SPECS) {
    const key = spec.key;
    assert.ok(Buffer.isBuffer(a[key]) && a[key].length > 0, key);
    assert.equal(Buffer.compare(Buffer.from(a[key]), Buffer.from(b[key])), 0, key);
    if (spec.kind === 'json') assert.equal(a[key][0], 0x7b);
    else if (spec.kind === 'webp') {
      assert.equal(a[key].toString('ascii', 0, 4), 'RIFF');
      assert.equal(a[key].toString('ascii', 8, 12), 'WEBP');
      assert.equal(a[key].toString('ascii', 12, 16), 'VP8L');
    } else if (spec.kind === 'png') assert.equal(a[key].toString('hex', 0, 4), '89504e47');
    else if (spec.kind === 'bin') assert.ok(a[key].length > 0);
    else {
      assert.equal(a[key].readUInt32LE(0), 0x46546c67, key);
      assert.equal(readGlbChunks(a[key]).json.asset.version, '2.0', key);
    }
  }
});

test('orm-composite-ktx2 embeds two real-decoder-valid distinct KTX2 containers', async () => {
  const fixtures = buildGltfFixtures();
  const summary = await verifyOrmKtx2Fixture(fixtures.orm_composite_ktx2);
  assert.equal(summary.transcoder, 'UncompressedRGBA32Transcoder');
  assert.equal(summary.transcodedFormat, 32856);
  assert.notEqual(
    Buffer.compare(glbImageBytes(fixtures.orm_composite_ktx2, 0), glbImageBytes(fixtures.orm_composite_ktx2, 1)),
    0,
  );
});

test('webp and feature/error GLB fixtures have expected structure', () => {
  const f = buildGltfFixtures();
  const webpJson = readGlbChunks(f.webp).json;
  assert.ok(webpJson.extensionsUsed.includes('EXT_texture_webp'));
  assert.equal(webpJson.textures[0].extensions.EXT_texture_webp.source, 0);
  assert.equal(webpJson.images[0].mimeType, 'image/webp');
  assert.ok(Buffer.from(glbImageBytes(f.webp, 0)).equals(f.texture_webp));

  const emissive = readGlbChunks(f.emissive_strength).json;
  assert.ok(emissive.extensionsUsed.includes('KHR_materials_emissive_strength'));
  assert.deepEqual(emissive.materials[0].emissiveFactor, [1, 0.75, 0.5]);
  assert.equal(emissive.materials[0].emissiveTexture.index, 0);
  assert.equal(emissive.materials[0].extensions.KHR_materials_emissive_strength.emissiveStrength, 3.5);

  const unlit = readGlbChunks(f.unlit).json;
  assert.ok(unlit.extensionsUsed.includes('KHR_materials_unlit'));
  assert.deepEqual(unlit.materials[0].pbrMetallicRoughness.baseColorFactor, [0.2, 0.7, 0.9, 1]);
  assert.deepEqual(unlit.materials[0].extensions.KHR_materials_unlit, {});

  const lights = readGlbChunks(f.punctual_lights).json;
  assert.ok(lights.extensionsUsed.includes('KHR_lights_punctual'));
  assert.deepEqual(lights.extensions.KHR_lights_punctual.lights.map((l) => l.type), ['point', 'directional', 'spot']);
  assert.ok(lights.extensions.KHR_lights_punctual.lights.every((l) => l.color && l.intensity > 0 && l.range > 0));
  assert.ok(lights.extensions.KHR_lights_punctual.lights[2].spot.outerConeAngle > 0);
  assert.deepEqual(lights.nodes[0].children, [1, 2, 3]);
  assert.deepEqual(lights.nodes.slice(1, 4).map((n) => n.extensions.KHR_lights_punctual.light), [0, 1, 2]);

  const vis = readGlbChunks(f.node_visibility).json;
  assert.ok(vis.extensionsUsed.includes('KHR_node_visibility'));
  assert.equal(vis.nodes[0].extensions.KHR_node_visibility.visible, false);
  assert.deepEqual(vis.nodes[0].children, [1]);
  assert.equal(vis.nodes[1].mesh, 0);
  assert.equal(vis.nodes[1].extensions, undefined);

  const tt = readGlbChunks(f.texture_transform_uv2).json;
  const prim = tt.meshes[0].primitives[0];
  assert.notEqual(prim.attributes.TEXCOORD_0, prim.attributes.TEXCOORD_1);
  const bc = tt.materials[0].pbrMetallicRoughness.baseColorTexture;
  assert.equal(bc.texCoord, 0);
  assert.equal(bc.extensions.KHR_texture_transform.texCoord, 1);
  const occ = tt.materials[0].occlusionTexture;
  assert.equal(occ.texCoord, 1);
  assert.ok(occ.extensions.KHR_texture_transform.offset && occ.extensions.KHR_texture_transform.rotation !== 0);

  const bad = readGlbChunks(f.bad_light).json;
  assert.equal(bad.nodes[0].mesh, 0);
  assert.ok(bad.meshes[0].primitives[0].material === 0);
  assert.equal(bad.nodes[1].extensions.KHR_lights_punctual.light, 0);
  assert.equal(bad.extensions.KHR_lights_punctual.lights[0].type, 'area');
  assert.deepEqual(bad.scenes[0].nodes, [0, 1]);
});

test('generated files, MoonBit constants and SOURCES.md are complete and current', () => {
  const f = buildGltfFixtures();
  const dir = path.join(root, 'demo/assets/gltf');
  for (const spec of FIXTURE_SPECS) {
    assert.ok(fs.readFileSync(path.join(dir, spec.file)).equals(f[spec.key]), spec.file);
  }
  const mbt = fs.readFileSync(path.join(root, 'moonbaby/gltf/generated_gltf_fixtures.mbt'), 'utf8');
  assert.ok(mbt.endsWith('\n') && !mbt.endsWith('\n\n'), 'no extra trailing blank line');
  assert.equal((mbt.match(/^pub let /gm) || []).length, FIXTURE_SPECS.length);
  for (const spec of FIXTURE_SPECS) assert.ok(mbt.includes(`pub let ${spec.constName} : Bytes = b"`), spec.constName);

  const sources = fs.readFileSync(path.join(dir, 'SOURCES.md'), 'utf8');
  for (const name of [...EXPECTED_FIXTURE_FILES, 'SOURCES.md', 'boombox.glb', 'LICENSE.boombox.md']) {
    assert.ok(sources.includes(`\`${name}\``), `SOURCES.md missing ${name}`);
  }
  const boombox = fs.readFileSync(path.join(dir, 'boombox.glb'));
  assert.equal(boombox.length, 10614184);
  assert.equal(sha256(boombox), 'f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15');
  assert.ok(sources.includes(`- Size: ${boombox.length} bytes`));
  assert.ok(sources.includes(sha256(boombox)));
  assert.ok(fs.existsSync(path.join(dir, 'LICENSE.boombox.md')));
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

test('animation rig fixture exposes skin, 6 morph targets and three clips', () => {
  const f = buildGltfFixtures();
  const { json } = readGlbChunks(f.animation_rig);
  assert.equal(json.animations.length, 3);
  assert.deepEqual(json.animations.map((a) => a.name), ['MoveRight', 'BoneMove', 'MorphPulse']);
  assert.equal(json.skins[0].joints.length, 2);
  assert.equal(json.meshes[1].primitives[0].targets.length, 6);
  assert.deepEqual(json.meshes[1].extras.targetNames, ['smile', 'frown', 'wide', 'tall', 'puff', 'twist']);
  const attrs = json.meshes[0].primitives[0].attributes;
  for (const name of ['JOINTS_0', 'WEIGHTS_0', 'JOINTS_1', 'WEIGHTS_1']) assert.ok(attrs[name] !== undefined, name);
});

test('pinned version assertion and golden id uniqueness fail closed', async () => {
  assert.equal(assertPinnedVersion({ version: '1.48.0' }), '1.48.0');
  assert.throws(() => assertPinnedVersion({ version: '1.49.0' }), /pinned upstream version mismatch/);
  assert.throws(() => assertPinnedVersion(null), /pinned upstream version mismatch/);
  assert.throws(() => emitGoldens([{ id: 'dup', values: [1] }, { id: 'dup', values: [2] }]), /duplicate glTF golden id: dup/);
  assert.throws(() => emitGoldens([{ id: 'x', values: [Number.NaN], text: '' }]), /non-finite golden value/);
});

test('independent skin4-normalized and skin8-interleaved fixtures and animation error fixtures', async () => {
  const f = buildGltfFixtures();
  const s4 = readGlbChunks(f.skin4_normalized);
  assert.equal(s4.json.skins.length, 1);
  assert.deepEqual(s4.json.skins[0].joints, [2, 3, 4, 5]);
  assert.equal(s4.json.skins[0].inverseBindMatrices, undefined);
  const p4 = s4.json.meshes[0].primitives[0];
  assert.ok(p4.attributes.JOINTS_1 === undefined && p4.attributes.WEIGHTS_1 === undefined);
  const j4 = s4.json.accessors[p4.attributes.JOINTS_0];
  const w4 = s4.json.accessors[p4.attributes.WEIGHTS_0];
  assert.equal(j4.componentType, 5123);
  assert.notEqual(j4.normalized, true);
  assert.equal(w4.componentType, 5121);
  assert.equal(w4.normalized, true);
  assert.equal(p4.targets.length, 3);
  assert.equal(s4.json.animations.length, 2);

  const s8 = readGlbChunks(f.skin8_interleaved);
  assert.deepEqual(s8.json.skins[0].joints, [2, 3, 4, 5, 6, 7, 8, 9]);
  assert.ok(s8.json.skins[0].inverseBindMatrices !== undefined);
  const p8 = s8.json.meshes[0].primitives[0];
  const bvIdxs = new Set();
  const offsets = [];
  for (const name of ['POSITION', 'NORMAL', 'JOINTS_0', 'JOINTS_1', 'WEIGHTS_0', 'WEIGHTS_1']) {
    const acc = s8.json.accessors[p8.attributes[name]];
    bvIdxs.add(acc.bufferView);
    offsets.push(acc.byteOffset);
  }
  assert.equal(bvIdxs.size, 1, 'all six attributes share one interleaved bufferView');
  assert.deepEqual(offsets, [0, 12, 24, 28, 32, 40]);
  const bv = s8.json.bufferViews[[...bvIdxs][0]];
  assert.equal(bv.byteStride, 48);
  assert.ok(bv.byteOffset > 0);
  assert.equal(s8.json.accessors[p8.attributes.WEIGHTS_0].componentType, 5123);
  assert.equal(s8.json.accessors[p8.attributes.WEIGHTS_0].normalized, true);
  assert.equal(s8.json.accessors[p8.attributes.WEIGHTS_1].normalized, true);

  const er = readGlbChunks(f.anim_error_rotation_arity).json;
  assert.equal(er.accessors[er.animations[0].samplers[er.animations[0].channels[0].sampler].output].type, 'VEC3');
  assert.equal(er.animations[0].channels[0].target.path, 'rotation');
  const ec = readGlbChunks(f.anim_error_cubic_layout).json;
  const cs = ec.animations[0].samplers[0];
  assert.equal(cs.interpolation, 'CUBICSPLINE');
  assert.equal(ec.accessors[cs.output].count, 2); // CUBICSPLINE needs 2*3 = 6 VEC4
  assert.equal(ec.accessors[cs.input].count, 2);
  const en = readGlbChunks(f.anim_error_nonmonotonic_input).json;
  const ein = en.accessors[en.animations[0].samplers[0].input];
  assert.equal(ein.count, 3);
  const ew = readGlbChunks(f.anim_error_weights_arity).json;
  assert.equal(ew.meshes[0].primitives[0].targets.length, 2);
  assert.equal(ew.accessors[ew.animations[0].samplers[0].output].type, 'VEC3');

  const entries = await buildGltfGoldens();
  const ids = new Set(entries.map((e) => e.id));
  assert.equal(ids.size, entries.length, 'no duplicate numeric/text golden ids');
  for (const required of [
    'skin4_joints', 'skin4_weights', 'skin4_ibm', 'skin4_bone_matrices', 'skin4_groups',
    'skin8_joints1', 'skin8_weights1', 'skin8_morph_deltas', 'skin8_structure', 'skin8_groups',
  ]) assert.ok(ids.has(required), required);
});

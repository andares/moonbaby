#!/usr/bin/env node
// tools/gen_environment_goldens.mjs — executes pinned @babylonjs/lite@1.48.0
// runtime functions (CPU parsers, SH math, compute pipelines, skybox builders,
// scene sizing and environment skybox patches) against Node + a recording fake
// GPU device, and emits MoonBit golden tables and exact runtime WGSL strings.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import {
  root,
  formatMoonBitText,
  buildKtx1Bc1,
  encodeHdrRle,
  encodeHdrFlat,
  buildSyntheticEnv,
} from './gen_environment_fixtures.mjs';

export const EXPECTED_VERSION = '1.48.0';

globalThis.GPUTextureUsage ??= {
  COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8,
  RENDER_ATTACHMENT: 16, TRANSIENT_ATTACHMENT: 32,
};
globalThis.GPUBufferUsage ??= {
  MAP_READ: 1, MAP_WRITE: 2, COPY_SRC: 4, COPY_DST: 8, INDEX: 16,
  VERTEX: 32, UNIFORM: 64, STORAGE: 128, INDIRECT: 256, QUERY_RESOLVE: 512,
};
globalThis.GPUShaderStage ??= { VERTEX: 1, FRAGMENT: 2, COMPUTE: 4 };

export function assertPinnedVersion(pkg) {
  if (pkg.version !== EXPECTED_VERSION) {
    throw new Error(`pinned upstream version mismatch: expected ${EXPECTED_VERSION}, found ${pkg.version}`);
  }
  return pkg.version;
}

const upstreamRoot = path.join(root, '.repos/@babylonjs/lite');
const upstreamLib = path.join(upstreamRoot, 'lib');
const imp = (rel) => import(pathToFileURL(path.join(upstreamLib, rel)).href);
const { decodeLiteError } = await imp('error-messages.js');
const { _setLiteErrorDecoder } = await imp('lite-error.js');
_setLiteErrorDecoder(decodeLiteError);


export function moonbitString(value) {
  let out = '';
  for (const ch of value) {
    const code = ch.codePointAt(0);
    if (ch === '\\') out += '\\\\';
    else if (ch === '"') out += '\\"';
    else if (ch === '\n') out += '\\n';
    else if (ch === '\r') out += '\\r';
    else if (ch === '\t') out += '\\t';
    else if (code < 0x20 || code === 0x7f) {
      throw new Error(`control character U+${code.toString(16)} in golden string`);
    } else out += ch;
  }
  return `"${out}"`;
}

export function moonbitBytes(buf) {
  let out = 'b"';
  for (const b of buf) out += '\\x' + b.toString(16).padStart(2, '0');
  return out + '"';
}

function numLit(v) {
  const s = String(v);
  return (s.includes('.') || s.includes('e')) ? s : `${s}.0`;
}

function f32ArrayLiteral(arr) {
  return 'FixedArray::from_array([' + Array.from(arr).map(numLit).join(', ') + '])';
}

function intArrayLiteral(arr) {
  return '[' + arr.map((v) => String(v)).join(', ') + ']';
}

function tupleArrayLiteral(arr) {
  return '[' + arr.map((t) => `(${t.join(', ')})`).join(', ') + ']';
}

function sizeWH(sz) {
  if (Array.isArray(sz)) return [sz[0], sz[1], sz[2] ?? 1];
  return [sz.width, sz.height, sz.depthOrArrayLayers ?? 1];
}

export function makeRecordingDevice() {
  const rec = {
    shaderCodes: [],
    dispatches: [],
    copies: [],
    writeBuffers: [],
    writeTextures: [],
    renderPipelines: [],
    computePipelines: [],
  };
  let nextId = 1;
  function mkTexture(desc) {
    const [w, h, layers] = sizeWH(desc.size);
    const id = nextId++;
    return {
      id,
      label: desc.label ?? '',
      width: w,
      height: h,
      depthOrArrayLayers: layers,
      mipLevelCount: desc.mipLevelCount ?? 1,
      format: desc.format,
      usage: desc.usage,
      createView(opts = {}) {
        return {
          __viewId: nextId++,
          __tex: id,
          dimension: opts.dimension ?? (layers === 6 ? '2d-array' : '2d'),
          baseMipLevel: opts.baseMipLevel ?? 0,
          mipLevelCount: opts.mipLevelCount,
          baseArrayLayer: opts.baseArrayLayer ?? 0,
          arrayLayerCount: opts.arrayLayerCount,
        };
      },
      destroy() {},
    };
  }
  const device = {
    features: { has: () => true },
    createTexture(desc) {
      return mkTexture(desc);
    },
    createBuffer(desc) {
      const id = nextId++;
      const data = desc.mappedAtCreation ? new Uint8Array(desc.size) : null;
      return {
        id,
        size: desc.size,
        usage: desc.usage ?? 0,
        getMappedRange() { return data.buffer; },
        unmap() {
          rec.writeBuffers.push({ id, offset: 0, usage: desc.usage ?? 0, bytes: Buffer.from(data.buffer.slice(0)), floats: Array.from(new Float32Array(data.buffer.slice(0))) });
        },
        destroy() {},
      };
    },
    createShaderModule(desc) {
      rec.shaderCodes.push(desc.code);
      return { __shaderId: nextId++, code: desc.code };
    },
    createComputePipeline(desc) {
      const id = nextId++;
      rec.computePipelines.push(desc);
      return {
        __pipeId: id,
        getBindGroupLayout: () => ({ __bgl: id }),
      };
    },
    createRenderPipeline(desc) {
      const id = nextId++;
      rec.renderPipelines.push(desc);
      return { __pipeId: id };
    },
    createSampler: (d) => ({ __samplerId: nextId++, desc: d }),
    createBindGroupLayout: () => ({ __bglId: nextId++ }),
    createPipelineLayout: () => ({ __plId: nextId++ }),
    createBindGroup: () => ({ __bgId: nextId++ }),
    createCommandEncoder() {
      const encId = nextId++;
      void encId;
      return {
        beginComputePass() {
          const dispatches = [];
          return {
            setPipeline() {},
            setBindGroup() {},
            dispatchWorkgroups(x, y = 1, z = 1) {
              dispatches.push([x, y, z]);
              rec.dispatches.push([x, y, z]);
            },
            end() {},
          };
        },
        beginRenderPass() {
          return { setPipeline() {}, setBindGroup() {}, setVertexBuffer() {}, draw() {}, end() {} };
        },
        copyTextureToTexture(_src, _dst, size) {
          rec.copies.push(sizeWH(size));
        },
        finish: () => ({ __cmd: nextId++ }),
      };
    },
    queue: {
      writeBuffer(buf, offset, data, dataOffset = 0, size) {
        const byteOff = ArrayBuffer.isView(data) ? data.byteOffset + Number(dataOffset) : Number(dataOffset);
        const byteLen = size !== undefined ? Number(size) : (ArrayBuffer.isView(data) ? data.byteLength - Number(dataOffset) : data.byteLength - Number(dataOffset));
        const srcBuf = ArrayBuffer.isView(data) ? data.buffer : data;
        const floats = Array.from(new Float32Array(srcBuf.slice(byteOff, byteOff + byteLen)));
        const byteCopy = Buffer.alloc(byteLen);
        Buffer.from(srcBuf.slice(byteOff, byteOff + byteLen)).copy(byteCopy);
        rec.writeBuffers.push({ id: buf.id, offset, usage: buf.usage ?? 0, bytes: byteCopy, floats });
      },
      writeTexture(_dest, _data, layout, size) {
        rec.writeTextures.push({ size: sizeWH(size), bytesPerRow: layout.bytesPerRow ?? null });
      },
      copyExternalImageToTexture() {},
      submit() {},
    },
  };
  return { device, rec, engine: { _device: device, _dlr: null } };
}

const buildKtx1Bc1ForGoldens = buildKtx1Bc1;

export function assertUniqueIds(entries) {
  const seen = new Set();
  for (const e of entries) {
    if (!e.id || typeof e.id !== 'string') throw new Error('golden entry missing string id');
    if (seen.has(e.id)) throw new Error(`duplicate golden case id: ${e.id}`);
    seen.add(e.id);
  }
}

export async function buildGoldens() {
  const pkg = JSON.parse(fs.readFileSync(path.join(upstreamRoot, 'package.json'), 'utf8'));
  assertPinnedVersion(pkg);

  const hdrMod = await imp('loader-hdr/hdr-parser.js');
  const envParseMod = await imp('loader-env/env-parse.js');
  const envLoadMod = await imp('loader-env/load-env.js');
  const hdrGpuMod = await imp('loader-hdr/hdr-ibl-pipeline.js');
  const preMod = await imp('texture/prefilter-cube-texture.js');
  const rgbdMod = await imp('loader-env/rgbd-decode.js');
  const sizeMod = await imp('material/pbr/scene-size.js');
  const hdrSkyMod = await imp('material/pbr/background-hdr-skybox.js');
  const solidSkyMod = await imp('material/pbr/background-solid-skybox.js');
  const stdSkyMod = await imp('material/standard/skybox-cubemap.js');
  const setRotMod = await imp('scene/set-environment-rotation.js');
  const setBlurMod = await imp('scene/set-environment-blur.js');

  // ── HDR positive cases ──
  const mkHdrRleMixed = () => {
    const header = Buffer.from('#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +X 8\n', 'utf8');
    const body = [2, 2, 0, 8];
    for (const base of [120, 140, 160, 136]) {
      body.push(133, base, 3, base + 1, base + 2, base + 3);
    }
    body.push(2, 2, 0, 8);
    for (const [base, step] of [[120, 2], [100, 3], [90, 4], [129, 1]]) {
      body.push(8, ...Array.from({ length: 8 }, (_, i) => base + i * step));
    }
    return Buffer.concat([header, Buffer.from(body)]);
  };
  const hdrInputs = [
    { id: 'hdr_flat_8x1', bytes: encodeHdrFlat(8, 1, () => [1, 2, 3, 129]) },
    { id: 'hdr_rle_run_and_literal', bytes: mkHdrRleMixed() },
    { id: 'hdr_flat_exponent_mix', bytes: encodeHdrFlat(4, 3, (x, y) => [20 + x * 10, 30 + y * 12, 40 + x, y === 1 ? 0 : 134]) },
    { id: 'hdr_generated_rle_fixture', bytes: encodeHdrRle(16, 4, (x, y) => [(x * 13 + y * 7) % 256, (x * 5 + y * 31) % 256, (x * 9 + y * 3) % 256, 128 + ((x + y) % 8)]) },
    { id: 'hdr_exponent_zero', bytes: encodeHdrFlat(2, 1, (x) => (x === 0 ? [255, 255, 255, 0] : [128, 128, 128, 255])) },
  ];
  const hdrGoldens = hdrInputs.map(({ id, bytes }) => {
    const img = hdrMod.parseRGBE(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
    return { id, bytes, width: img.width, height: img.height, data: Array.from(img.data) };
  });
  assertUniqueIds(hdrGoldens);

  // ── HDR negative cases ──
  const rawHdr = (body) => Buffer.concat([Buffer.from('#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1 +X 8\n', 'utf8'), Buffer.from(body)]);
  const hdrErrors = [
    { id: 'hdr_err_sig', bytes: Buffer.from('XXRADIANCE\n\n-Y 1 +X 1\n', 'utf8'), message_part: 'missing #? signature' },
    { id: 'hdr_err_format', bytes: Buffer.from('#?RADIANCE\nFORMAT=32-bit_rle_xyz\n\n-Y 1 +X 1\n', 'utf8'), message_part: 'Unsupported HDR format' },
    { id: 'hdr_err_res', bytes: Buffer.from('#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n+Y 1 +X 1\n', 'utf8'), message_part: 'Invalid HDR resolution' },
    { id: 'hdr_err_width_mismatch', bytes: rawHdr([2, 2, 0, 9, 1, 1]), message_part: 'width does not match' },
    { id: 'hdr_err_zero_packet', bytes: rawHdr([2, 2, 0, 8, 0]), message_part: 'zero-length RLE packet' },
    { id: 'hdr_err_run_exceeds', bytes: rawHdr([2, 2, 0, 8, 137, 1]), message_part: 'RLE run exceeds scanline' },
    { id: 'hdr_err_run_truncated', bytes: rawHdr([2, 2, 0, 8, 136]), message_part: 'RLE run exceeds scanline' },
    { id: 'hdr_err_lit_exceeds', bytes: rawHdr([2, 2, 0, 8, 8, 1, 2]), message_part: 'RLE literal exceeds scanline' },
    { id: 'hdr_err_rle_truncated', bytes: rawHdr([2, 2, 0, 8, 129, 5]), message_part: 'truncated RLE scanline' },
    { id: 'hdr_err_flat_truncated', bytes: encodeHdrFlat(1, 1, () => [1, 2, 3, 129]).subarray(0, -2), message_part: 'truncated scanline' },
  ];
  for (const e of hdrErrors) {
    let threw = null;
    try { hdrMod.parseRGBE(e.bytes.buffer.slice(e.bytes.byteOffset, e.bytes.byteOffset + e.bytes.byteLength)); } catch (err) { threw = String(err.message ?? err); }
    if (!threw || !threw.includes(e.message_part)) {
      throw new Error(`HDR negative case ${e.id} expected '${e.message_part}', got ${threw}`);
    }
  }
  assertUniqueIds(hdrErrors);

  // ── SH goldens ──
  const shGoldens = [];
  for (const hg of hdrGoldens) {
    const img = hdrMod.parseRGBE(hg.bytes.buffer.slice(hg.bytes.byteOffset, hg.bytes.byteOffset + hg.bytes.byteLength));
    const poly = hdrMod.computeSHFromEquirect(img.data, img.width, img.height);
    const sh36 = envLoadMod.polynomialToPreScaledHarmonics(poly);
    shGoldens.push({ id: hg.id, input: Array.from(img.data), width: img.width, height: img.height, poly: Array.from(poly), harmonics: Array.from(sh36) });
  }
  const extreme = new Float32Array([5000, 10000, 20000, 1, 2, 3, 4, 5, 6, 1, 1, 1, 2, 2, 2, 3, 3, 3]);
  const extremePoly = hdrMod.computeSHFromEquirect(extreme, 3, 2);
  shGoldens.push({ id: 'sh_extreme_clamp', input: Array.from(extreme), width: 3, height: 2, poly: Array.from(extremePoly), harmonics: Array.from(envLoadMod.polynomialToPreScaledHarmonics(extremePoly)) });
  assertUniqueIds(shGoldens);

  // ── .env positive & negative ──
  const envBytes = buildSyntheticEnv(8);
  const ab = envBytes.buffer.slice(envBytes.byteOffset, envBytes.byteOffset + envBytes.byteLength);
  const p = envParseMod.parseEnvFile(ab);
  const faces = await Promise.all(p.faceBlobs.map(async (blob) => {
    const b = Buffer.from(await blob.arrayBuffer());
    return { start: envBytes.indexOf(b), length: b.length, sum: b.reduce((a, x) => a + x, 0) % 1000003 };
  }));
  const envGoldens = [{
    id: 'env_synthetic_8', bytes: envBytes, width: p.width, mip_count: p.mipCount,
    irradiance: Array.from(p.irradianceSH),
    face_offsets: faces.map((f) => f.start), face_lengths: faces.map((f) => f.length), face_sums: faces.map((f) => f.sum),
  }];
  assertUniqueIds(envGoldens);

  const badMagic = Buffer.from(envBytes);
  badMagic[0] ^= 0xff;
  const badJson = Buffer.concat([Buffer.from([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36]), Buffer.from('{bad json\0')]);
  const envErrCases = [
    { id: 'env_err_magic', bytes: badMagic, message_part: 'magic' },
    { id: 'env_err_json', bytes: badJson, message_part: 'JSON' },
    { id: 'env_err_no_nul', bytes: Buffer.concat([Buffer.from([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36]), Buffer.from('{"width":8}')]), message_part: 'NUL' },
    { id: 'env_err_width', bytes: Buffer.concat([Buffer.from([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36]), Buffer.from('{"width":0,"imageType":"image/png","irradiance":{},"specular":{"mipmaps":[]}}\0')]), message_part: 'width' },
    { id: 'env_err_irradiance', bytes: Buffer.concat([Buffer.from([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36]), Buffer.from('{"width":8,"imageType":"image/png","irradiance":{"x":[1]},"specular":{"mipmaps":[]}}\0')]), message_part: 'irradiance' },
    { id: 'env_err_slice', bytes: Buffer.concat([Buffer.from([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36]), Buffer.from('{"width":8,"imageType":"image/png","irradiance":{"x":[1,1,1],"y":[1,1,1],"z":[1,1,1],"xx":[1,1,1],"yy":[1,1,1],"zz":[1,1,1],"yz":[1,1,1],"zx":[1,1,1],"xy":[1,1,1]},"specular":{"mipmaps":[{"position":99999,"length":20}]}}\0')]), message_part: 'mipmap' },
  ];
  assertUniqueIds(envErrCases);

  // ── GPU compute WGSL strings ──
  const { engine: eEq, rec: rEq } = makeRecordingDevice();
  hdrGpuMod.equirectToCubemapGPU(eEq, { width: 8, height: 4, data: new Float32Array(8 * 4 * 3).fill(0.5) }, 32);
  const eqWgsl = rEq.shaderCodes[0];
  const { engine: eBrdf, rec: rBrdf } = makeRecordingDevice();
  hdrGpuMod.generateBrdfLut(eBrdf);
  const brdfWgsl = rBrdf.shaderCodes[0];
  const { engine: ePre, rec: rPre } = makeRecordingDevice();
  const tmpT = ePre._device.createTexture({ size: [16, 16, 6], format: 'rgba16float', mipLevelCount: 5, usage: 5 });
  preMod.prefilterCubeTexture(ePre, { _texture: tmpT, _view: tmpT.createView({ dimension: 'cube' }) }, { gammaSpace: false });
  const preWgsl = rPre.shaderCodes[0];
  const { engine: eRgbd, rec: rRgbd } = makeRecordingDevice();
  rgbdMod.decodeBrdfPng(eRgbd, { width: 8, height: 8 });
  const rgbdWgsl = rRgbd.shaderCodes[0];

  // ── Prefilter GPU golden sequences ──
  const prefilterCases = [];
  for (const spec of [
    { id: 'pf_linear_copy_src', size: 32, mips: 6, gammaSpace: false, format: 'rgba16float', usage: 4 | 2 | 1 },
    { id: 'pf_gamma_no_copy', size: 32, mips: 6, gammaSpace: true, format: 'rgba8unorm', usage: 4 | 2 | 16 },
    { id: 'pf_nomips_1024', size: 8, mips: 1, gammaSpace: true, format: 'rgba8unorm', usage: 4 | 2 },
  ]) {
    const { engine: e, rec: r } = makeRecordingDevice();
    const t = e._device.createTexture({ size: [spec.size, spec.size, 6], format: spec.format, mipLevelCount: spec.mips, usage: spec.usage });
    preMod.prefilterCubeTexture(e, { _texture: t, _view: t.createView({ dimension: 'cube' }) }, { gammaSpace: spec.gammaSpace });
    prefilterCases.push({
      id: spec.id,
      size: spec.size,
      source_mips: spec.mips,
      gamma_space: spec.gammaSpace,
      expected_copy: r.copies.length > 0,
      params: r.writeBuffers.map((w) => w.floats.slice(0, 6)),
      dispatches: r.dispatches,
    });
  }
  assertUniqueIds(prefilterCases);

  // ── Skybox WGSL & UBOs ──
  const makeFakeEnvTex = (dev) => {
    const cube = dev.createTexture({ size: [64, 64, 6], format: 'rgba16float', mipLevelCount: 7, usage: 4 | 2 | 8 | 1 });
    const brdf = dev.createTexture({ size: [256, 256], format: 'rgba16float', usage: 4 | 8 });
    return {
      specularCube: cube,
      specularCubeView: cube.createView({ dimension: 'cube' }),
      brdfLut: brdf,
      brdfLutView: brdf.createView(),
      cubeSampler: { __sampler: 'trilinear' },
      brdfSampler: { __sampler: 'bilinear' },
      irradianceSH: new Float32Array(27),
      sphericalHarmonics: new Float32Array(36),
      lodGenerationScale: 0.8,
    };
  };
  const makeFakeScene = (dev, env) => ({
    surface: { engine: { _device: dev, _dlr: null } },
    _envTextures: env,
    clearColor: { r: 0.125, g: 0.25, b: 0.375, a: 1 },
    environmentPrimaryColor: undefined,
    imageProcessing: { exposure: 0.8, contrast: 1.2, toneMappingEnabled: false },
    meshes: [],
    camera: undefined,
    _frameGraph: { _tasks: [] },
  });

  const { device: ds, rec: rs } = makeRecordingDevice();
  const envS = makeFakeEnvTex(ds);
  const sceneS = makeFakeScene(ds, envS);
  const sigS = { _colorFormat: 'rgba8unorm', _depthStencilFormat: 'depth24plus', _depthCompare: 'greater-equal', _sampleCount: 4 };
  const rSolid = solidSkyMod.buildSolidSkyboxRenderable(sceneS, envS, 10, [1, 2, 3], [0.05, 0.06, 0.07]);
  rSolid.bind(sceneS.surface.engine, sigS);
  const solidCodes = rs.shaderCodes.slice(-2);
  const solidUboRec = rs.writeBuffers.filter((w) => (w.usage & 64) !== 0).pop();
  const solidUbo = solidUboRec ? Array.from(new Float32Array(solidUboRec.bytes.buffer.slice(solidUboRec.bytes.byteOffset, solidUboRec.bytes.byteOffset + solidUboRec.bytes.byteLength))) : null;
  const solidUboBytes = solidUboRec ? solidUboRec.bytes : null;
  const skyGoldens = [{ id: 'sky_solid', vertex_wgsl: solidCodes[0], fragment_wgsl: solidCodes[1] }];

  const { device: dh, rec: rh } = makeRecordingDevice();
  const envH = makeFakeEnvTex(dh);
  const sceneH = makeFakeScene(dh, envH);
  const rHdr = await hdrSkyMod.buildHdrSkyboxRenderable(sceneH, envH, 12, [0.5, 1.5, -2.5], [0.086, 0.086, 0.212]);
  rHdr.bind(sceneH.surface.engine, sigS);
  skyGoldens.push({ id: 'sky_hdr_plain', vertex_wgsl: rh.shaderCodes.slice(-2)[0], fragment_wgsl: rh.shaderCodes.slice(-2)[1] });
  const hdrUboRec = rh.writeBuffers.filter((w) => (w.usage & 64) !== 0).pop();
  const hdrUbo = hdrUboRec ? Array.from(new Float32Array(hdrUboRec.bytes.buffer.slice(hdrUboRec.bytes.byteOffset, hdrUboRec.bytes.byteOffset + hdrUboRec.bytes.byteLength))) : null;
  const hdrUboBytes = hdrUboRec ? hdrUboRec.bytes : null;

  const { device: dr, rec: rr } = makeRecordingDevice();
  const envR = makeFakeEnvTex(dr);
  const sceneR = makeFakeScene(dr, envR);
  setRotMod.setEnvironmentRotation(sceneR, 0.7);
  setBlurMod.setEnvironmentBlur(sceneR, 0.35);
  const rHR = await hdrSkyMod.buildHdrSkyboxRenderable(sceneR, envR, 12, [0, 0, 0], [0.086, 0.086, 0.212]);
  rHR.bind(sceneR.surface.engine, sigS);
  skyGoldens.push({ id: 'sky_hdr_rot_blur', vertex_wgsl: rr.shaderCodes.slice(-2)[0], fragment_wgsl: rr.shaderCodes.slice(-2)[1] });

  const { device: dsr, rec: rsr } = makeRecordingDevice();
  const envSR = makeFakeEnvTex(dsr);
  const sceneSR = makeFakeScene(dsr, envSR);
  setRotMod.setEnvironmentSkyboxRotation(sceneSR, 0.5);
  const rHSR = await hdrSkyMod.buildHdrSkyboxRenderable(sceneSR, envSR, 12, [0, 0, 0], [0.086, 0.086, 0.212]);
  rHSR.bind(sceneSR.surface.engine, sigS);
  skyGoldens.push({ id: 'sky_hdr_fixed_rot', vertex_wgsl: rsr.shaderCodes.slice(-2)[0], fragment_wgsl: rsr.shaderCodes.slice(-2)[1] });

  const { device: dc, rec: rc } = makeRecordingDevice();
  stdSkyMod.buildSkyboxCubeMapGPU({ _device: dc }, new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), { __cubeView: 1 }, { __samp: 1 });
  skyGoldens.push({ id: 'sky_std_cubemap', vertex_wgsl: rc.shaderCodes[0], fragment_wgsl: rc.shaderCodes[1] });
  assertUniqueIds(skyGoldens);

  // ── computeSceneSize goldens ──
  const sizeCases = [
    { id: 'size_empty', bounds: [], skyboxSize: undefined, upper: undefined },
    { id: 'size_unit_box', bounds: [[-1, -1, -1, 1, 1, 1, 1, 0, 0, 0]], skyboxSize: undefined, upper: undefined },
    { id: 'size_explicit_sky', bounds: [[-1, -1, -1, 1, 1, 1, 1, 0, 0, 0]], skyboxSize: 50, upper: undefined },
    { id: 'size_large_diag', bounds: [[-20, -5, -10, 20, 5, 10, 1, 2, 3, 0.5]], skyboxSize: undefined, upper: undefined },
    { id: 'size_upper_limit', bounds: [[-2, -2, -2, 2, 2, 2, 1, 0, 0, 0]], skyboxSize: undefined, upper: 30 },
    { id: 'size_rotated_scaled', bounds: [[-1, -2, -3, 1, 2, 3, 1, 3, 4, 5]], skyboxSize: 40, upper: 12 },
  ];
  const sceneSizeGoldens = sizeCases.map((c) => {
    const meshes = c.bounds.map((b) => {
      const world = c.id === 'size_rotated_scaled'
        ? new Float32Array([0, 0, 2, 0, -2, 0, 0, 0, 0, 1.5, 0, 0, b[7], b[8], b[9], 1])
        : new Float32Array([b[6], 0, 0, 0, 0, b[6], 0, 0, 0, 0, b[6], 0, b[7], b[8], b[9], 1]);
      return { boundMin: [b[0], b[1], b[2]], boundMax: [b[3], b[4], b[5]], worldMatrix: world };
    });
    const cam = c.upper !== undefined ? { upperRadiusLimit: c.upper } : undefined;
    const res = sizeMod.computeSceneSize({ meshes, camera: cam }, c.skyboxSize);
    return {
      id: c.id,
      has_bounds: c.bounds.length > 0,
      user_skybox_size: c.skyboxSize ?? 0,
      has_user_size: c.skyboxSize !== undefined,
      upper_limit: c.upper ?? 0,
      has_upper_limit: c.upper !== undefined,
      ground_size: res.groundSize,
      skybox_size: res.skyboxSize,
      root: res.rootPosition,
    };
  });

  // ── Background base WGSL constants (verbatim from upstream runtime) ──
  const bgWgsl = {
    solid_vert: skyGoldens.find((x) => x.id === 'sky_solid').vertex_wgsl,
    solid_frag: skyGoldens.find((x) => x.id === 'sky_solid').fragment_wgsl,
    hdr_vert: skyGoldens.find((x) => x.id === 'sky_hdr_plain').vertex_wgsl,
    hdr_frag: skyGoldens.find((x) => x.id === 'sky_hdr_plain').fragment_wgsl,
    std_cube_vert: skyGoldens.find((x) => x.id === 'sky_std_cubemap').vertex_wgsl,
    std_cube_frag: skyGoldens.find((x) => x.id === 'sky_std_cubemap').fragment_wgsl,
  };

  // ── KTX1 goldens via upstream loadKtxTexture2D + stubbed fetch ──
  const ktxMod = await imp('texture/ktx-loader.js');
  const makeKtx1Bytes = (mut) => {
    const b = Buffer.from(buildKtx1Bc1ForGoldens());
    if (mut) mut(b);
    return b;
  };
  const ktxInputs = [
    { id: 'ktx1_bc1_mips', bytes: makeKtx1Bytes(null) },
  ];
  const ktxGoldens = [];
  for (const ki of ktxInputs) {
    const { engine: e, rec: r } = makeRecordingDevice();
    const fetched = [];
    const prevFetch = globalThis.fetch;
    globalThis.fetch = async (url) => {
      fetched.push(String(url));
      const u = String(url);
      return { ok: !u.includes('missing'), status: u.includes('missing') ? 404 : 200, arrayBuffer: async () => ki.bytes.buffer.slice(ki.bytes.byteOffset, ki.bytes.byteOffset + ki.bytes.byteLength), blob: async () => ki.bytes };
    };
    try {
      const tex = await ktxMod.loadKtxTexture2D(e, '/tex/color.png', ['-bc.ktx'], {});
      const fmtWrites = r.writeTextures.map((w) => w.size);
      ktxGoldens.push({
        id: ki.id, bytes: ki.bytes, width: tex.width, height: tex.height, mip_count: r.createTextures ? 0 : 0,
      });
      // Capture texture mipLevelCount and format directly from device.createTexture:
      void fmtWrites;
    } finally { globalThis.fetch = prevFetch; }
  }
  // Capture format & mip count & per-level copy sizes cleanly:
  const ktxUploads = [];
  {
    const { engine: e, rec: r } = makeRecordingDevice();
    const created = [];
    const origCreateTex = e._device.createTexture.bind(e._device);
    e._device.createTexture = (d) => { created.push(d); return origCreateTex(d); };
    const prevFetch = globalThis.fetch;
    globalThis.fetch = async () => ({ ok: true, status: 200, arrayBuffer: async () => ktxInputs[0].bytes.buffer.slice(ktxInputs[0].bytes.byteOffset, ktxInputs[0].bytes.byteOffset + ktxInputs[0].bytes.byteLength) });
    try {
      const tex = await ktxMod.loadKtxTexture2D(e, '/tex/color.png', ['-bc.ktx'], {});
      ktxUploads.push({ id: 'ktx1_bc1_mips', bytes: ktxInputs[0].bytes, width: tex.width, height: tex.height, mip_count: created[0].mipLevelCount, format: created[0].format, sizes: r.writeTextures.map((w) => w.size), row_bytes: r.writeTextures.map((w) => w.bytesPerRow) });
    } finally { globalThis.fetch = prevFetch; }
  }
  ktxGoldens.length = 0;
  ktxGoldens.push(...ktxUploads);

  const hdrKtx = (mut) => { const b = Buffer.alloc(64 + 8); Buffer.from([0xab,0x4b,0x54,0x58,0x20,0x31,0x31,0xbb,0x0d,0x0a,0x1a,0x0a]).copy(b,0); b.writeUInt32LE(0x04030201,12); b.writeUInt32LE(0x83f0,28); b.writeUInt32LE(8,36); b.writeUInt32LE(8,40); b.writeUInt32LE(1,52); b.writeUInt32LE(1,56); b.writeUInt32LE(8,64); if (mut) mut(b); return b; };
  const rawKtxErrs = [
    { id: 'ktx_err_small', bytes: Buffer.from([1,2,3]), msg: 'file too small' },
    { id: 'ktx_err_magic', bytes: hdrKtx((b) => { b[0] = 0; }), msg: 'invalid magic' },
    { id: 'ktx_err_endian', bytes: hdrKtx((b) => { b.writeUInt32LE(1, 12); }), msg: 'endianness' },
    { id: 'ktx_err_gltype', bytes: hdrKtx((b) => { b.writeUInt32LE(5121, 16); }), msg: 'glType != 0' },
    { id: 'ktx_err_glformat', bytes: hdrKtx((b) => { b.writeUInt32LE(6408, 24); }), msg: 'glFormat != 0' },
    { id: 'ktx_err_unknown_fmt', bytes: hdrKtx((b) => { b.writeUInt32LE(0xdead, 28); }), msg: 'unknown glInternalFormat' },
    { id: 'ktx_err_3d', bytes: hdrKtx((b) => { b.writeUInt32LE(8, 44); }), msg: '3D textures not supported' },
    { id: 'ktx_err_array', bytes: hdrKtx((b) => { b.writeUInt32LE(2, 48); }), msg: 'texture arrays not supported' },
    { id: 'ktx_err_cube', bytes: hdrKtx((b) => { b.writeUInt32LE(6, 52); }), msg: 'cubemaps not supported' },
    { id: 'ktx_err_kv_over', bytes: hdrKtx((b) => { b.writeUInt32LE(9999, 60); }), msg: 'key/value data overflows' },
    { id: 'ktx_err_size_field', bytes: hdrKtx((b) => { b.writeUInt32LE(1, 56); }).subarray(0, 64), msg: 'size field' },
    { id: 'ktx_err_mip_over', bytes: hdrKtx((b) => { b.writeUInt32LE(999, 64); }), msg: 'data overflows' },
  ];
  const ktxErrors = [];
  for (const ke of rawKtxErrs) {
    // Upstream loadKtxTexture2D catches parse errors and falls back to loadTexture2D; count fallback fetch to confirm parse failure, and independently capture message by running loadKtxTexture2D with warn hook? Upstream parseKtx1 throws before warn; capture via console.warn interception!
    let warnText = '';
    const origWarn = console.warn;
    console.warn = (...args) => { warnText = args.map((a) => String(a && a.message ? a.message : a)).join(' '); };
    const { engine: e } = makeRecordingDevice();
    const prevFetch = globalThis.fetch;
    const prevCIB = globalThis.createImageBitmap;
    globalThis.fetch = async (url) => ({ ok: !String(url).includes('missing'), status: 200, arrayBuffer: async () => ke.bytes.buffer.slice(ke.bytes.byteOffset, ke.bytes.byteOffset + ke.bytes.byteLength), blob: async () => ke.bytes });
    globalThis.createImageBitmap = async () => ({ width: 2, height: 2, close() {} });
    try {
      await ktxMod.loadKtxTexture2D(e, '/tex/base.png', ['-bc.ktx'], {});
    } finally {
      console.warn = origWarn;
      globalThis.fetch = prevFetch;
      globalThis.createImageBitmap = prevCIB;
    }
    // Decode LiteError code in warnText if needed (decoder already installed globally so messages are decoded).
    if (!warnText.includes(ke.msg)) throw new Error(`KTX1 error case ${ke.id}: expected '${ke.msg}', warn='${warnText}'`);
    ktxErrors.push({ id: ke.id, bytes: ke.bytes, message_part: ke.msg });
  }
  assertUniqueIds(ktxErrors);
  assertUniqueIds(ktxGoldens);

  // ── IBL and Standard cube reflection fragment strings (upstream runtime) ──
  const tmMod = await imp('material/pbr/tone-mapping.js');
  const iblMod = await imp('material/pbr/fragments/ibl-fragment.js');
  const stdCubeMod = await imp('material/standard/fragments/std-cube-reflection-fragment.js');
  const iblNoN = iblMod.createIblFragment(false);
  const iblWN = iblMod.createIblFragment(true);
  const stdCubeFrag = stdCubeMod.createStdCubeReflectionFragment();
  const iblWgsl = {
    tonemap_call: tmMod.StandardToneMapping.callWGSL,
    helpers: iblNoN._helperFunctions,
    ai_no_normal: iblNoN._fragmentSlots.AI,
    ai_with_normal: iblWN._fragmentSlots.AI,
    ba: iblNoN._fragmentSlots.BA,
    std_cube_ad: stdCubeFrag._fragmentSlots.AD,
  };

  return {
    hdrGoldens, hdrErrors, shGoldens, envGoldens, envErrCases,
    prefilterCases, bgWgsl, ktxGoldens, ktxErrors, iblWgsl,
    wgsl: { eqWgsl, brdfWgsl, preWgsl, rgbdWgsl },
    skyGoldens, solidUbo, hdrUbo, solidUboBytes, hdrUboBytes, sceneSizeGoldens,
  };
}

export function renderGoldens(g) {
  const envLines = [
    '// Generated by tools/gen_environment_goldens.mjs — DO NOT EDIT.',
    '// Source: pinned @babylonjs/lite@1.48.0 runtime functions executed in Node.',
    '',
    `pub let eq_cube_wgsl : String = ${moonbitString(g.wgsl.eqWgsl)}`,
    '',
    `pub let brdf_lut_wgsl : String = ${moonbitString(g.wgsl.brdfWgsl)}`,
    '',
    `pub let golden_prefilter_wgsl : String = ${moonbitString(g.wgsl.preWgsl)}`,
    '',
    `pub let rgbd_decode_wgsl : String = ${moonbitString(g.wgsl.rgbdWgsl)}`,
    '',
    'pub let hdr_goldens : Array[HdrGoldenCase] = [',
  ];
  for (const h of g.hdrGoldens) {
    envLines.push(`  { id: ${moonbitString(h.id)}, bytes: ${moonbitBytes(h.bytes)}, width: ${h.width}, height: ${h.height}, data: ${f32ArrayLiteral(h.data)} },`);
  }
  envLines.push(']');
  envLines.push('');
  envLines.push('pub let hdr_error_cases : Array[HdrErrorCase] = [');
  for (const e of g.hdrErrors) {
    envLines.push(`  { id: ${moonbitString(e.id)}, bytes: ${moonbitBytes(e.bytes)}, message_part: ${moonbitString(e.message_part)} },`);
  }
  envLines.push(']');
  envLines.push('');
  envLines.push('pub let sh_goldens : Array[ShGoldenCase] = [');
  for (const s of g.shGoldens) {
    envLines.push(`  { id: ${moonbitString(s.id)}, input: ${f32ArrayLiteral(s.input)}, width: ${s.width}, height: ${s.height}, poly: ${f32ArrayLiteral(s.poly)}, harmonics: ${f32ArrayLiteral(s.harmonics)} },`);
  }
  envLines.push(']');
  envLines.push('');
  envLines.push('pub let env_file_goldens : Array[EnvFileGoldenCase] = [');
  for (const e of g.envGoldens) {
    envLines.push(`  { id: ${moonbitString(e.id)}, bytes: ${moonbitBytes(e.bytes)}, width: ${e.width}, mip_count: ${e.mip_count}, irradiance: ${f32ArrayLiteral(e.irradiance)}, face_offsets: ${intArrayLiteral(e.face_offsets)}, face_lengths: ${intArrayLiteral(e.face_lengths)}, face_sums: ${intArrayLiteral(e.face_sums)} },`);
  }
  envLines.push(']');
  envLines.push('');
  envLines.push('pub let env_error_cases : Array[EnvErrorCase] = [');
  for (const e of g.envErrCases) {
    envLines.push(`  { id: ${moonbitString(e.id)}, bytes: ${moonbitBytes(e.bytes)}, message_part: ${moonbitString(e.message_part)} },`);
  }
  envLines.push(']');
  envLines.push('');
  envLines.push('pub let prefilter_goldens : Array[PrefilterGoldenCase] = [');
  for (const p of g.prefilterCases) {
    const params = '[' + p.params.map((row) => f32ArrayLiteral(row)).join(', ') + ']';
    envLines.push(`  { id: ${moonbitString(p.id)}, size: ${p.size}, source_mips: ${p.source_mips}, gamma_space: ${p.gamma_space}, expected_copy: ${p.expected_copy}, params: ${params}, dispatches: ${tupleArrayLiteral(p.dispatches)} },`);
  }
  envLines.push(']');
  envLines.push('');

  const coreLines = [
    '// Generated by tools/gen_environment_goldens.mjs — DO NOT EDIT.',
    '// Source: pinned @babylonjs/lite@1.48.0 runtime skybox builders and scene-size helper.',
    '',
    'pub let skybox_shader_goldens : Array[SkyboxShaderGolden] = [',
  ];
  for (const s of g.skyGoldens) {
    coreLines.push(`  { id: ${moonbitString(s.id)}, vertex_wgsl: ${moonbitString(s.vertex_wgsl)}, fragment_wgsl: ${moonbitString(s.fragment_wgsl)} },`);
  }
  coreLines.push(']');
  coreLines.push('');
  coreLines.push(`pub let golden_solid_sky_ubo_bytes : Bytes = ${moonbitBytes(g.solidUboBytes ?? Buffer.alloc(0))}`);
  coreLines.push('');
  coreLines.push(`pub let golden_hdr_sky_ubo_bytes : Bytes = ${moonbitBytes(g.hdrUboBytes ?? Buffer.alloc(0))}`);
  coreLines.push('');
  coreLines.push('pub let scene_size_goldens : Array[SceneSizeGoldenCase] = [');
  for (const s of g.sceneSizeGoldens) {
    coreLines.push(`  { id: ${moonbitString(s.id)}, has_bounds: ${s.has_bounds}, user_skybox_size: ${s.user_skybox_size}.0, has_user_size: ${s.has_user_size}, upper_limit: ${s.upper_limit}.0, has_upper_limit: ${s.has_upper_limit}, ground_size: ${s.ground_size}, skybox_size: ${s.skybox_size}, root: ${f32ArrayLiteral(s.root)} },`);
  }
  coreLines.push(']');
  coreLines.push('');

  const texLines = [
    '// Generated by tools/gen_environment_goldens.mjs — DO NOT EDIT.',
    '',
    'pub let ktx1_goldens : Array[Ktx1GoldenCase] = [',
  ];
  for (const k of g.ktxGoldens) {
    texLines.push(`  { id: ${moonbitString(k.id)}, bytes: ${moonbitBytes(k.bytes)}, width: ${k.width}, height: ${k.height}, mip_count: ${k.mip_count}, format: ${moonbitString(k.format)}, copy_widths: ${intArrayLiteral(k.sizes.map((s) => s[0]))}, copy_heights: ${intArrayLiteral(k.sizes.map((s) => s[1]))}, row_bytes: ${intArrayLiteral(k.row_bytes)} },`);
  }
  texLines.push(']');
  texLines.push('');
  texLines.push('pub let ktx1_error_cases : Array[Ktx1ErrorCase] = [');
  for (const e of g.ktxErrors) {
    texLines.push(`  { id: ${moonbitString(e.id)}, bytes: ${moonbitBytes(e.bytes)}, message_part: ${moonbitString(e.message_part)} },`);
  }
  texLines.push(']');
  texLines.push('');
  const bgWgslLines = [
    '// Generated by tools/gen_environment_goldens.mjs — DO NOT EDIT.',
    '// Verbatim shader module code emitted by pinned @babylonjs/lite@1.48.0 skybox builders.',
    '',
    `pub let bg_solid_vert_wgsl : String = ${moonbitString(g.bgWgsl.solid_vert)}`,
    '',
    `pub let bg_solid_frag_wgsl : String = ${moonbitString(g.bgWgsl.solid_frag)}`,
    '',
    `pub let bg_hdr_vert_wgsl : String = ${moonbitString(g.bgWgsl.hdr_vert)}`,
    '',
    `pub let bg_hdr_frag_wgsl : String = ${moonbitString(g.bgWgsl.hdr_frag)}`,
    '',
    `pub let bg_std_cube_vert_wgsl : String = ${moonbitString(g.bgWgsl.std_cube_vert)}`,
    '',
    `pub let bg_std_cube_frag_wgsl : String = ${moonbitString(g.bgWgsl.std_cube_frag)}`,
    '',
  ];
  const iblLines = [
    '// Generated by tools/gen_environment_goldens.mjs — DO NOT EDIT.',
    '// Verbatim upstream @babylonjs/lite@1.48.0 fragment strings (runtime WGSL).',
    '',
    `pub let ibl_helpers_wgsl : String = ${moonbitString(g.iblWgsl.helpers)}`,
    '',
    `pub let ibl_ai_no_normal_wgsl : String = ${moonbitString(g.iblWgsl.ai_no_normal)}`,
    '',
    `pub let ibl_ai_with_normal_wgsl : String = ${moonbitString(g.iblWgsl.ai_with_normal)}`,
    '',
    `pub let ibl_ba_wgsl : String = ${moonbitString(g.iblWgsl.ba)}`,
    '',
    `pub let std_cube_reflection_ad_wgsl : String = ${moonbitString(g.iblWgsl.std_cube_ad)}`,
    '',
    `pub let standard_tone_mapping_call_wgsl : String = ${moonbitString(g.iblWgsl.tonemap_call)}`,
    '',
  ];
  return {
    environmentGolden: formatMoonBitText(envLines.join('\n')),
    coreGolden: formatMoonBitText(coreLines.join('\n')),
    textureGolden: formatMoonBitText(texLines.join('\n')),
    backgroundWgsl: formatMoonBitText(bgWgslLines.join('\n')),
    iblWgsl: formatMoonBitText(iblLines.join('\n')),
  };
}

export function writeGoldens(g) {
  const r = renderGoldens(g);
  const envPath = path.join(root, 'moonbaby/environment/generated_environment_goldens.mbt');
  const corePath = path.join(root, 'moonbaby/core/generated_background_goldens.mbt');
  const texPath = path.join(root, 'moonbaby/texture/generated_ktx_goldens.mbt');
  const bgWgslPath = path.join(root, 'moonbaby/core/generated_background_wgsl.mbt');
  fs.writeFileSync(envPath, r.environmentGolden);
  fs.writeFileSync(corePath, r.coreGolden);
  fs.writeFileSync(texPath, r.textureGolden);
  fs.writeFileSync(bgWgslPath, r.backgroundWgsl);
  const iblWgslPath = path.join(root, 'moonbaby/material/generated_ibl_wgsl.mbt');
  fs.writeFileSync(iblWgslPath, r.iblWgsl);
  return { envPath, corePath, texPath, bgWgslPath, iblWgslPath };
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) {
  const g = await buildGoldens();
  writeGoldens(g);
  console.log(`gen_environment_goldens: ${g.hdrGoldens.length} hdr, ${g.hdrErrors.length} hdrErr, ${g.shGoldens.length} sh, ${g.skyGoldens.length} sky goldens -> OK`);
}

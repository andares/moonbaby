# Environment test & demo asset sources

## `studio_small_09_1k.hdr`
- Title: Studio Small 09 (1K HDR)
- Author: Sergej Majboroda
- Source page: https://polyhaven.com/a/studio_small_09
- License: CC0 1.0 Universal (https://polyhaven.com/license)
- Direct URL: https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/studio_small_09_1k.hdr
- Size: 1,615,248 bytes
- MD5: `d5d7eb9d26d341d6aa4d11c1a54fd97c`
- SHA-256: `e7cfda5f4e98e623db12b8bfd0184e048488e4855d9c83e2751fb44a32e80c45`

## Generated synthetic fixtures
`synthetic-rle.hdr`, `synthetic-flat.hdr`, `synthetic.env`, `cube/*.png`, `ktx1/*` and `ktx2/color-uastc.ktx2`
are generated deterministically offline by `tools/gen_environment_fixtures.mjs`.
The UASTC container layout and blocks are taken from upstream
`@babylonjs/lite@1.48.0` `tests/lite/integration/fixtures/spec-gloss-occlusion-ktx2.ts` (Apache-2.0).

## `brdf-lut.png`
Extracted verbatim from pinned `@babylonjs/lite@1.48.0` `assets/brdf-lut.png` (Apache-2.0).

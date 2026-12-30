#!/usr/bin/env bash
# One-time developer helper: downloads the pinned CC0 HDR and the pinned
# @babylonjs/ktx2decoder@9.32.1 assets, verifies their checksums, and writes
# them into demo/assets/. CI never runs this script — it runs
# tools/check_demo_assets.sh (offline, checksum-only) instead.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

hdr_url="https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/studio_small_09_1k.hdr"
hdr_sha="e7cfda5f4e98e623db12b8bfd0184e048488e4855d9c83e2751fb44a32e80c45"

decoder_tarball_url="https://registry.npmjs.org/@babylonjs/ktx2decoder/-/ktx2decoder-9.32.1.tgz"
decoder_tarball_integrity="IVcVx5wOX/eYNUi/r/D8kivw8mhTwQZOxpEt7mfAS1uBzntTUjJa1MQus2wA+/MjUZwjdtdzXqydvPouP9pQug=="
decoder_umd_url="https://cdn.babylonjs.com/v9.32.1/babylon.ktx2Decoder.js"
decoder_umd_sha="bcd33ad2570e025699910ae2b9d957d446075788c2fbfdc80f9b197a38348be1"

verify_sha() {
  local file="$1" expected="$2"
  echo "$expected  $file" | sha256sum -c - >/dev/null
}

mkdir -p "$root/demo/assets/environment" "$root/demo/assets/ktx2-decoder" "$root/demo/assets/gltf"

curl -fsSL -A "moonbaby-dev-setup/1.0 (https://github.com/andares/moonbaby)" "$hdr_url" -o "$tmp/studio_small_09_1k.hdr"
verify_sha "$tmp/studio_small_09_1k.hdr" "$hdr_sha"
cp "$tmp/studio_small_09_1k.hdr" "$root/demo/assets/environment/studio_small_09_1k.hdr"

boombox_commit="6927e3f720516e33929f0361d564a2c075f4b3d2"
boombox_url="https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/$boombox_commit/Models/BoomBox/glTF-Binary/BoomBox.glb"
boombox_sha="f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15"
curl -fsSL -A "moonbaby-dev-setup/1.0 (https://github.com/andares/moonbaby)" "$boombox_url" -o "$tmp/BoomBox.glb"
verify_sha "$tmp/BoomBox.glb" "$boombox_sha"
cp "$tmp/BoomBox.glb" "$root/demo/assets/gltf/boombox.glb"

curl -fsSL -A "moonbaby-dev-setup/1.0 (https://github.com/andares/moonbaby)" "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/$boombox_commit/Models/BoomBox/LICENSE.md" -o "$tmp/boombox-LICENSE.md"
cp "$tmp/boombox-LICENSE.md" "$root/demo/assets/gltf/LICENSE.boombox.md"

curl -fsSL "$decoder_tarball_url" -o "$tmp/ktx2decoder.tgz"
actual_integrity="$(node -e 'const fs=require("fs"),c=require("crypto");process.stdout.write(c.createHash("sha512").update(fs.readFileSync(process.argv[1])).digest("base64"))' "$tmp/ktx2decoder.tgz")"
if [ "$actual_integrity" != "$decoder_tarball_integrity" ]; then
  echo "fetch_demo_assets: ktx2decoder tarball integrity mismatch" >&2
  exit 1
fi
tar -xzf "$tmp/ktx2decoder.tgz" -C "$tmp"

curl -fsSL "$decoder_umd_url" -o "$tmp/babylon.ktx2Decoder.js"
verify_sha "$tmp/babylon.ktx2Decoder.js" "$decoder_umd_sha"

dest="$root/demo/assets/ktx2-decoder"
cp "$tmp/babylon.ktx2Decoder.js" "$dest/babylon.ktx2Decoder.js"
for f in msc_basis_transcoder.js msc_basis_transcoder.wasm uastc_astc.wasm uastc_bc7.wasm uastc_r8_unorm.wasm uastc_rg8_unorm.wasm uastc_rgba8_srgb_v2.wasm uastc_rgba8_unorm_v2.wasm zstddec.wasm license.md; do
  cp "$tmp/package/wasm/$f" "$dest/$f"
done
cp "$tmp/package/license.md" "$dest/LICENSE.ktx2decoder.md"
cp "$tmp/package/NOTICE.md" "$dest/NOTICE.ktx2decoder.md"

echo "fetch_demo_assets: OK"

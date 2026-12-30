#!/usr/bin/env bash
# Offline checksum + license verification of the S5 committed assets.
# Never performs network requests.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

cat <<'EOF' | sha256sum -c -
e7cfda5f4e98e623db12b8bfd0184e048488e4855d9c83e2751fb44a32e80c45  demo/assets/environment/studio_small_09_1k.hdr
f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15  demo/assets/gltf/boombox.glb
bcd33ad2570e025699910ae2b9d957d446075788c2fbfdc80f9b197a38348be1  demo/assets/ktx2-decoder/babylon.ktx2Decoder.js
b8906bae7e55606aba070642eb3bce790a2b5aea774874e120e9fd41f7c7d60b  demo/assets/ktx2-decoder/msc_basis_transcoder.js
29becbf0eef2ce9f6d72109ad217704ec3799c432da0c26e3893b793ecab6bdc  demo/assets/ktx2-decoder/msc_basis_transcoder.wasm
6846c972b4a52d938866f43896fd2b2450052da807cdd1285e898be80614d612  demo/assets/ktx2-decoder/uastc_astc.wasm
be442ab8c0cbf734ded98e6ad38112aaba23c83bfeecac4213ded54631fc4eef  demo/assets/ktx2-decoder/uastc_bc7.wasm
0467c98b150a630e5a51f7810843e8b7fd9aad22e3888baf70aad255c55d02bc  demo/assets/ktx2-decoder/uastc_r8_unorm.wasm
fb45a2c103c59cec21c3708a6534d43cd4381669f66d3292dd8a6e4e1956d773  demo/assets/ktx2-decoder/uastc_rg8_unorm.wasm
1f4d2e8bfef4e31679b23d473e1c410c29f7e485a739e76c5b357628f4190874  demo/assets/ktx2-decoder/uastc_rgba8_srgb_v2.wasm
b7470b26a847994cdeb9226eeba1e3711688e378ee438b7dd941e83cb598b694  demo/assets/ktx2-decoder/uastc_rgba8_unorm_v2.wasm
67d12d34f82ef700ec3a3795a77590252858c70330908a87ed1e73efc268cb4b  demo/assets/ktx2-decoder/zstddec.wasm
a5f49089897509e43a03cfb81e1fd689e3b9e00f3381c5ec74a12cb716c7df49  demo/assets/ktx2-decoder/license.md
9362ea9ea17cb221a20cbbd63f404710834cc273d2a9a7b60314fd68ab702cd6  demo/assets/ktx2-decoder/LICENSE.ktx2decoder.md
a08d8fde9948804d9c771da238d5b34e284caca5dc269dcf3c443fbd18fca7db  demo/assets/ktx2-decoder/NOTICE.ktx2decoder.md
EOF

echo "check_demo_assets: OK"

# 2026-12-30T08:47+08:00 — S5 环境/IBL、KTX/KTX2 加载与 demo/04-environment 实现（自动验证通过，待人工验收）

按 `specs/来吧-第5阶段-还是先调研做spec.md`（上游基线 `@babylonjs/lite@1.48.0`）完成 S5 M1–M6 实现与自动收口；当前状态为**待人工验收**，尚未写入 `FINISHED.md`、未在 PLAN.md 标记完成。

## 交付内容
- **纯层 `environment/` 包**：HDR Radiance 解码（RLE/flat/负偏移等上游边界）、`.env` 解析与校验、GPU 预滤波（mip0 精确 copyTextureToTexture + GGX compute 模糊）、默认 BRDF LUT、环境加载选项与错误码（260/324/1016 等上游原文）。
- **`material/` 与 `core/`**：PBR IBL（irradiance/specular/BRDF cube/SH 等 feature 位与 WGSL 组合）、Standard 立方体反射、天空盒材质与 `set_environment_rotation` / `set_environment_skybox_rotation` / `set_environment_lighting_rotation` / `set_environment_blur`、场景 `image_processing`（tone mapping 特性位触发 PBR variant 重建、exposure/contrast UBO）；368-byte env UBO 与绑定顺序经审计与上游 composer 一致。
- **`texture/`**：KTX1（BC 系列格式校验与 mip 上传，失败在 `create_texture` 前拒绝，避免 GPU 分配泄漏）与 KTX2 数据通路。
- **`web/`（DOM 边界，纯层规则合规）**：`fetch`/`Blob`/`createImageBitmap` 薄 FFI（双 handler），全部缓存、并发共享、失败驱逐、join-two-owned 释放状态机、KTX2 解码器懒加载与失败重置、MSC 标志与 3 次 WASM 加载重试、decoder `wasm_urls` 覆盖与 `load_ktx2_texture_2d_with_caps` caps 覆盖均在 MoonBit 实现；加载器全部走 `on_done~`/`on_error~` 回调。公开 API：`load_texture_2d`、`load_ktx_texture_2d`（后缀回退）、`load_ktx2_texture_2d`、`load_cube_texture`（六面缓存）、`load_skybox`、`load_hdr_environment`、`load_environment`。`groundTextureUrl` 与 `.dds` skybox 显式报 Unsupported。
- **`gpu/js`**：修复 `getMappedRange(offset, size)` 把 MoonBit `Int64` 以 BigInt 直接传给 WebGPU 的缺陷（包 `Number()`），补 `gpu_js_test.mbt` 回归测试。
- **黄金与资产**：黄金由锁定上游 1.48.0 运行时实际执行生成；资产固定（HDR 来自 Poly Haven CC0、BRDF PNG 与 KTX2 UASTC 布局取自上游 Apache-2.0、PNG 用 zlib level 0 stored block 保证跨环境字节稳定），KTX2 解码器自托管固定 9.32.1（不改字节，用 `.pi-lens.json` 豁免第三方 JS 检查）。生成器内置 `moon fmt` 收敛循环（解决单次格式化在 `//` 注释 + 新插入 `///|` 场景非不动点问题）与全新临时包目录格式化，CI `git diff --exit-code` 验证零漂移。
- **`demo/04-environment`**：五种模式（默认 `hdr`、`lighting`、`env`、`standard`、`ktx`）与 HUD 滑条/按钮/实时像素与截图序号（`demo04-seq` 作为同批 DOM 字段提交屏障）；自托管解码器与 wasm，0 外部请求。
- **差异与清单**：`docs/divergences.md` 更新 DIV-019/030/086/099、退役 DIV-064（`OPTIONAL_DEVICE_FEATURES` 与上游一致）、新增 DIV-100..124（内部转义 `\|` 保持 10 列，parity 门 fail-closed 校验通过）；`parity.md` 为 135 ported / 99 partial（S5 部分符号因受支持子集标 `partial`）；同步 `demos.md`、`toolkit.md`、README 中英文、`PORTING.md`、`SKILL.md`、`ARCHITECTURE.md`（D18 等）、`AGENTS.md`（<20000 字节）。

## 验证证据
- `tools/ci.sh` 全量通过（`== CI OK`）：`moon fmt --check`、`check --deny-warn`（js + wasm-gc 纯层）、js/wasm-gc 测试全绿、`check_pure_layers.sh`（含 environment）、12 个库包 **100% 分支覆盖**（core 1894/1894、environment 489/489、web 864/864、texture 609/609、material 475/475、gpu/js 1994/1994 等）、parity/divergences 门、全部生成器重跑零 diff、资产 sha256 门、WebGPU 签名级契约门。
- 无头 Chrome 冒烟与 demo 01/02/03 回归通过；`demo/04-environment` 五种模式全绿：
  - `hdr`：mip0 copy=1、computeDispatches=8，smooth/rough IBL 采样 diff=129，旋转滑块 `sky 775e36fc -> 71f7933a -> 775e36fc` 精确可逆，模糊滑块同样精确复原（验证脚本改为等待改后 ≥2 张新截图完成回读的确定性同步，消除「300ms 内哈希未变即稳定」在截图回读慢时的竞争）。
  - `env`：`.env` 副作用 `tm=1,exp=0.8,con=1.2,sky=solid`。
  - `standard`：六面缓存共享 `shared_cache=1`，反射采样 `182,68,64,255 -> 24,24,28,255 -> 182,68,64,255` 精确复原（调低灯光与高光避免中心点饱和纯白）。
  - `ktx`：真实解码器默认 caps 出 `astc-4x4-unorm`（`UniversalTranscoder_UASTC_ASTC`）、caps 覆盖出 `bc7-rgba-unorm`、`forceRGBA` 出 `rgba8unorm`、真实解码错误后重试成功，14 个网络请求全部同源、0 外部请求、0 HTTP 错误。
  - `lighting`：天空盒固定（`sky` 哈希不变），仅灯光旋转改变 IBL 反射采样。

## 后续（非本轮）
- 待崔总人工验收后再将 S5 标记完成并写入 `.agents/memory/FINISHED.md`。
- S6 及之后符号（如 KTX2 2D array、`.dds` cube、`groundTextureUrl`）保持 deferred/Unsupported。

# 2026-12-30T06:31+08:00 — S4: PBR core, WGSL composer, scene build closure and demo/03-pbr-sphere

实现 S4 spec（`specs/开始第4阶段的spec.md`）：纯 MoonBit WGSL 组合器 + PBR 直接光材质 + 上游 Standard 管线迁移 + 场景构建/异步注册收口 + `demo/03-pbr-sphere`。

**新增/变更**
- 新纯包 `moonbaby/shader`：`types.mbt`（fragment/template/UBO/BGL/错误/黄金类型）、`composer.mbt`（`compose_shader`：拓扑排序、slot 注入、段落替换、去重、binding/BGL/顶点布局输出、UTF-16 字典序排序）、`ubo_layout.mbt`（`compute_ubo_layout`）、`scene_uniforms.mbt`（476-char 上游 SceneUniforms WGSL + 368 bytes）、`limits.mbt`（`max_lights` / `set_max_lights_unchecked`）、`golden_helpers.mbt`、`shader_test.mbt` / `shader_wbtest.mbt`。仅依赖 `gpu`。
- `moonbaby/material`：`flags.mbt`、`standard.mbt`、`pbr.mbt`、`material.mbt`、`standard_shader.mbt`、`pbr_shader.mbt`、`ubo_writers.mbt`、`golden_material_test.mbt`、`s4_material_test.mbt`；Standard 改用上游 template/composer（删除 `moonbaby/core/standard_wgsl.mbt`），PBR 支持 baseColor/baseColorFactor/normal/cotangent/ORM/emissive color+texture/alpha test+blend/double-sided/UV transform、单灯四型与多灯直接光 GGX；feat cache、`mark_material_ubo_dirty`、`rebuild_material` 语义落地。
- `moonbaby/core`：`renderable.mbt`（renderable/material-group、opaque 100/transparent 150 稳定排序、`set_material` 替换失效）、`render_task.mbt` 重写为 variant/pipeline/bind-group/shader-module 缓存、368-byte SceneUniforms、`16+64*max_lights` lights UBO、mesh/material UBO 写入、纹理 acquire/release、透明/cull/double-sided pipeline、首帧预编译、API 回调；`frame_graph.mbt` Task::preload 默认同步；`frame_graph_context.mbt` 增加 `register_frame_graph_context_async`；`scene.mbt` `register_scene` 回调式 preload/build/注册 + `rebuild_material`/`RebuildMaterialOptions`（`Unit raise MoonbabyError` 签名保留未来失败路径）；`mesh.mbt` 零填充 UV 兜底；`uniforms.mbt` 全量 368-byte SceneUniforms；`light.mbt` max lights 委托 shader 包。测试新增 `s4_render_test.mbt`、`s4_async_test.mbt`、`test_register_helpers_test.mbt`。
- 黄金生成：`tools/gen_shader_goldens.mjs` 直接加载 pinned `.repos/@babylonjs/lite/lib/*` 生成 7 个通用 + 3 error + 10 Standard + 24 PBR shader 黄金与 3 UBO 布局黄金到 `moonbaby/shader/generated_shader_goldens.mbt` / `moonbaby/material/generated_material_shader_goldens.mbt`；`tools/shader_golden_generator_test.mjs` 6 个 node:test 用例（版本/重复 id/渲染/输出/漂移检查）；`tools/ci.sh` 加入生成器测试与再生 `git diff --exit-code` 门。
- `demo/03-pbr-sphere`：六球材质矩阵（smooth/rough dielectric + smooth/rough metal + intermediate + composite 纹理球）+ Standard 棋盘地面 + 四种灯光 + 固定采样点/整帧 FNV-1a hash DOM 契约；`tools/check_demo.sh` 默认加入 03，并断言 smooth vs rough 金属采样差（≥20）、composite 色彩/亮度（spread≥20、RGB sum≥90）；`docs/demos.md` 加行；README 英中、`PORTING.md`、`skills/moonbaby/SKILL.md`、`specs/PLAN.md`、`ARCHITECTURE.md`（D17 + 分层）、`FUTURE.md`、`AGENTS.md` 同步。
- 差异与 parity：`docs/divergences.md` 更新 DIV-010/018/019/030/034/045/052，退役 DIV-020/035，新增 DIV-086–DIV-099；`tools/parity-evidence.txt` 增加 17 条 evidence；`docs/parity.md` 再生为 130 ported + 82 partial。

**验证**
- `moon test --target js --deny-warn`：226/226（core 111、material 12、shader 3+flex tests、demo doctest 等）。
- `moon test --target wasm-gc --deny-warn` 纯层：189/189（math/gpu/gpu-mock/mesh/shader/material/texture/core）。
- `tools/check_coverage.sh`：所有库包 100% 分支覆盖（core 1423/1423、material 441/441、shader 455/455，其余不变）。
- `tools/check_pure_layers.sh` 通过（shader/material/texture/core 无 JS/DOM 泄漏）。
- `node --test tools/shader_golden_generator_test.mjs` 6/6；`node tools/gen_shader_goldens.mjs` 幂等校验 sha256 一致；`moon run --target native tools/parity.mbtx` 无错误。
- `tools/smoke_chrome.sh` OK（`MOONBABY_SMOKE_OK 51,102,153,255`）；`tools/check_demo.sh` 默认 01/02/03 全绿；`demo/03-pbr-sphere/screenshot.png` 为初始帧人工可读截图（smooth metal 黑色球上 3 个锐利高光、rough metal 金色宽高光、smooth/rough dielectric 蓝球高光对比、composite 球显示 wavy normal + 青/粉 emissive 条纹、Standard 棋盘地面可见）。
- 待人工验收项：按 spec 约定 S4 仅在人工确认 demo03 视觉（normal 起伏、emissive、金属高光）后写入 FINISHED/阶段完成。

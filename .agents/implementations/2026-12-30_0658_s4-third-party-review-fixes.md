# 2026-12-30T06:58+08:00 — S4 third-party review: Standard UV bindings, concurrent registration and golden-case coverage fixes

对 S4 提交 `208b2c0` 做第三方审查并直接修复确认问题，范围仅限本轮 S4 变更。

**确认并修复**
1. `moonbaby/core/render_task.mbt`：Standard 启用 `enable_material_uv_transform` 后，实际 bind group entries 与 composer BGL 顺序不一致，原顺序 `mesh → stdUvTx → mat → diffuse → up` 改为上游的 `mesh → mat → diffuse → up → stdUvTx`。修复前 `demo/02-lit-sphere` 启用该路径可稳定复现 Chrome `Binding entry textureView not set`，修复后同一页面通过像素与 CDP 拖拽检查。demo02 保留该 UV-transform 路径作为真实 WebGPU 回归。
2. `moonbaby/core/scene.mbt`、`frame_graph_context.mbt`：异步注册只用 `registered` 判重，preload 未完成时重复调用会启动第二次 preload 并重复 build/注册。新增内部 `RegistrationWaiter` 与 registering 状态（`registration.mbt`），并发调用共享一次 preload/build，成功或失败时向所有等待者扇出回调，disposed 守卫仍生效。新增 scene 与 standalone FGC 两个并发重复注册测试。
3. `moonbaby/material/ubo_writers.mbt`：Standard lightmap channel 的 legacy flip 被错误地应用到无纹理通道，且 `legacy_flip_v=true` 时仍使用纹理旋转，和上游 `legacyFlipV => angle 0 + flip` 不一致。无 lightmap 时改为 identity，legacy 分支先清零角度再做翻转；新增白盒测试覆盖无纹理与 `uAng == PI` 两种情况，并修正原测试中的错误预期。
4. 黄金 case 消费闭环：`golden_material_test.mbt` 现在逐一记录并断言 10 个 Standard + 24 个 PBR id 各消费一次；`shader_test.mbt` 检查 generic id 唯一且均有专用黄金测试；`tools/gen_shader_goldens.mjs` 在生成主路径执行 unique-id 校验，不再只让 node:test 间接调用校验函数。

**补充证据**
- 新增 opaque(100)/transparent(150) 稳定排序断言，验证实际 bind-group 创建顺序与插入顺序。
- 新增两个 renderable 共享纹理测试，验证移除一个 renderable 后另一份引用不会被提前销毁。
- `tools/ci.sh` demo 标题补上 03；`docs/demos.md` 标注 demo02 的 Standard UV-transform 回归覆盖。

**验证**
- `moon test --target js --deny-warn`：233/233。
- `moon test --target wasm-gc --deny-warn` 纯层：196/196。
- `tools/check_coverage.sh`：全部库包 100% 分支覆盖（core 1446/1446、material 443/443、shader 455/455）。
- `tools/ci.sh` 全绿：纯层、parity/黄金复现、错误表、WebGPU 生成与签名门、smoke、01/02/03 demo。
- 修复前已实际复现两个异步注册测试失败、两个 UV writer 测试失败，以及 demo02 的真实 Chrome bind group validation error；修复后全部通过。

未把 S4 范围外或上游明确限制的 `set_max_lights` 在已编译场景后动态修改、MaterialView/IBL/UV2/高级 PBR 等事项混入本轮修改。S4 的人工 demo 视觉验收仍按 spec 待办，不提前写 FINISHED。

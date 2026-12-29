# 2026-12-29T23:20+08:00 — S1 WebGPU 补全复审：修正 error scope、mock 状态与可选参数，标明生成式绑定未闭合

对 `03376d0..9bdf7e8` 的 S1 WebGPU 补全改动做第三方复审，并只修复本轮可确认的问题：

- **JS error scope**：原实现不看 `ErrorFilter`，任何同步错误都塞入栈顶 scope。现按 Validation / OutOfMemory / Internal 找到最内层匹配 scope，不匹配才进入 uncaptured handler；每个 scope 只保存首个捕获错误，避免长生命周期 scope 的数组无界增长。测试覆盖嵌套 filter、三种错误类型、首个错误与 uncaptured 路径。
- **uncaptured handler 生命周期**：重复 `on_uncaptured_error` 现在会移除旧 JS listener，device destroy 也会移除 listener 与 handler，避免旧回调继续触发和闭包滞留。
- **mock 状态**：buffer size/usage/mapState、texture 全部创建属性、query-set type/count 改为返回实际创建描述符与映射状态，不再固定返回 0；mappedAtCreation/mapAsync/unmap/destroy 状态有回归。surface 配置改为按 surface id 隔离，device destroy 只清理本 device 的配置和 uncaptured handler。
- **WebGPU 重载与可选参数**：`set_bind_group` 增加 `dynamic_offsets_data_start` / `dynamic_offsets_data_length`，JS 侧五参数重载使用真正的 `Uint32Array`；`set_immediates` 增加 `data_offset` / `data_size`。render pass、compute pass、render bundle encoder 三条路径都有精确 fake 调用与 mock 日志断言，旧调用保持可选参数兼容。
- **文档**：修正 `Surface::release` 实际 unconfigure 行为说明；S1 状态从“已完成”纠正为“实现与复审修复已落盘、验收未闭合”，并从未完成事项不再计入 FINISHED。

验证：`tools/ci.sh` 全绿；js 48/48、纯包 wasm-gc 32/32；分支覆盖 gpu 1164/1164、gpu/js 1624/1624、gpu/mock 689/689、math 345/345、moonkit/js 2/2；WebGPU surface 门、生成物复现、parity、纯层门与 Chrome 冒烟全部通过。

** verdict: needs changes **：spec 要求从固定 WebGPU IDL 生成实际类型/描述符/调用壳，但 `tools/gen_gpu_binding.mjs` 仍只产出枚举与 schema 元数据，实际调用壳为手写；`tools/check_webgpu_surface.mjs` 只检查成员存在，不校验参数类型和全部重载签名。另有本轮前已存在的可选签名差异（CommandEncoder.copyBufferToBuffer 的 optional size、finish 的 descriptor、ProgrammableStage.entryPoint 的 optional）记录为范围外备注，未直接修改。

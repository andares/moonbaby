# 2026-12-30T16:05+08:00 — 修复旧版 Chrome 因 requiredLimits 含 maxImmediateSize 导致 requestDevice 失败黑屏

用户 Windows Chrome 打开 demo 显示 `MOONBABY_DEMO03_FAIL unknown: requestDevice: Limit 'maxImmediateSize' not recognized.`，画面全空。根因不在本轮 demo 采样改动：S5 提交 c2f5d27 在 `moonbaby/core/engine.mbt` 的 `optional_device_descriptor` 里传了 `required_limits: adapter.limits()`，生成器把 `GpuLimits` 所有字段（含新版 @webgpu/types 的 `maxImmediateSize`）无条件写进 `requiredLimits`。WSL headless Chrome 155 认识该 limit，所以 CI/check_demo 全绿；旧版 Chrome 的 `requiredLimits` 校验拒绝未识别键，`requestDevice` reject，整个 demo 无法启动。上游 Babylon Lite 的默认 `createDevice` 不传 `requiredLimits`（只有显式 DeviceOptions.requiredLimits 才传）。

## 修复

- `moonbaby/gpu/descriptors.mbt`：`RequestDeviceDescriptor.required_limits` 改为 `GpuLimits?`，默认 `None`（注释说明 None 省略 requiredLimits、Some 才请求结构化 limits）。
- `moonbaby/core/engine.mbt`：`optional_device_descriptor` 改为 `required_limits: None`，保留 OPTIONAL_DEVICE_FEATURES 的按 adapter 支持过滤逻辑；注释记录原因。
- 生成链路：`tools/webgpu_contract_map.mjs` 将 `GPUDeviceDescriptor.requiredLimits` 映射改为 `GpuLimits?`（mbDefault None），`tools/webgpu_codegen.mjs` 删除旧的必选特判；重跑 `node tools/gen_gpu_binding.mjs`，`moonbaby/gpu/js/generated_webgpu_descriptors.mbt` 生成 `set_if_some(o, "requiredLimits", map_opt(...))`；`moonbaby/gpu/pkg.generated.mbti` 同步为可选字段。
- 测试：`moonbaby/gpu/js/gpu_js_test.mbt` 既有 descriptor 用例改为 `Some(...)`，并新增默认 descriptor 断言 `requiredLimits` 完全省略；`moonbaby/gpu/mock/mock.mbt` 日志新增 `limits=default|set`，`mock_test`/`s5_environment_test` 更新断言（engine 请求必须是 `limits=default`）；`gpu_test` 断言默认 descriptor `required_limits is None`。

## 验证

- `moon fmt --check`、`moon check --deny-warn --target js` 通过。
- `moon test --target js --deny-warn` 285/285；wasm-gc（gpu/gpu/mock/core）145/145。
- `tools/check_coverage.sh`：全库包 100% 分支覆盖；`tools/check_pure_layers.sh` OK；`node --test tools/webgpu_generator_test.mjs` 9/9；`node tools/check_webgpu_surface.mjs` OK。
- 重新 `tools/build_demo_site.sh` 后 `SKIP_BUILD=1 tools/check_demo.sh` 全部模式 OK。
- 模拟旧版 Chrome（注入 `requiredLimits.maxImmediateSize` 时 reject 的 `requestDevice` 包装）：`/01-clear/?probe=1` 仍到 `MOONBABY_DEMO01_OK`，记录到的请求 descriptor 为 `limits:"omitted"`（feature 仍按 adapter 支持过滤）。
- 另外清理了此前临时验证脚本异常退出遗留的 headless Chrome（用户观察到的高 CPU 占用，与本轮 build/check 脚本无关）和 /tmp 旧 profile 目录；`todo` 任务已清空。

# Finished work

> Closed work only: a summary, the evidence pointer, and the historical appendix.
> Never restate a spec here; link to it. Never keep an open item here.

## Summary

### 2026-12-29 — S1 math 库、gpu 契约与可替换后端

- spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）；证据：`.agents/implementations/` 的 S1 change record。
- 布局：新增 `moonbaby/math`（纯 MoonBit，js+wasm-gc）、`moonbaby/gpu`（纯契约）、`moonbaby/gpu/js`（js-only 浏览器后端）、`moonbaby/gpu/mock`（纯录制 mock）；`moonbaby/moon.mod` 放开 `+js+wasm-gc`。
- 交付：math 全覆盖上游纯数学符号（parity 91 ported）；gpu 契约（WebGPU 全量公开方法/描述符/枚举+flags/error scope/device lost/limits+features/`GpuBackend`/`Surface`/render bundle/external texture/async pipeline）；gpu/js（生成的 WebGPU 枚举+schema、owner 清理资源表、描述符转换、Promise 与同步异常→`GpuError` 桥、error scope/lost/uncaptured、`navigator_gpu`/`canvas_context`/`external_image`）；gpu/mock（调用日志 + 扩展注入 + 释放追踪）；`demo/00-smoke` 迁到契约 + gpu/js；`tools/check_pure_layers.sh`、`tools/fetch_webgpu_types.sh`、`tools/gen_gpu_binding.mjs`、`tools/check_webgpu_surface.mjs`、`tools/parity-evidence.txt`、ci/coverage 门更新。
- 验证：`tools/ci.sh` 全绿（2026-12-29 复审后：js test 48、纯包 wasm-gc 32、覆盖率 gpu 1164/1164·gpu/js 1585/1585·gpu/mock 632/632·math 345/345·moonkit/js 2/2、parity 无 diff、生成物无 diff、WebGPU surface gate OK、无头 Chrome 冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`）。

### 2026-12-29 — S0 仓库骨架、治理文件与 WebGPU 冒烟

- spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`（v1 批准）；证据：`.agents/implementations/2026-12-29_2018_s0-skeleton-webgpu-smoke.md`、`.agents/implementations/2026-12-29_2024_s0-flat-module-layout-packaging-fix.md`。
- 布局：模块目录平级 —— `moonbaby/`（andares/moonbaby）、`moonkit/`（andares/moonkit）、`demo/00-smoke/`；仓库根不是模块（否则 `.moonignore` 继承会让 moonkit 空归档，实测见架构归档）。
- 交付：`moon.work` 工作区（`andares/moonbaby` + `andares/moonkit` + `demo/00-smoke`）；`moonkit/js`（JsValue/JsPromise 桥）、`gpu`（清屏 + 像素回读最小 WebGPU 绑定，Node mock 测试 100% 分支覆盖）；`demo/00-smoke`（纯 MoonBit ESM 页）；`tools/{ci,check_coverage,smoke_chrome,build_demo_site,fetch_upstream,parity.mbtx}`；`docs/parity.md`（2262 个上游符号，0 ported）、`docs/toolkit.md`、`docs/demos.md`；`README.mbt.md`/`README.zh-CN.md`；`LICENSE`/`NOTICE`/`PORTING.md`；`skills/moonbaby/SKILL.md`；`.github/workflows/ci.yml`；`AGENTS.md` 硬规则（阶段纪律、API 严格跟随上游、三张清单、工具库规则、命名）。
- 验证：`tools/ci.sh` 全绿（fmt/check/test 12、coverage 54/54 + 2/2、parity 无 diff、无头 Chrome 冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`）。首次本地 commit 见 git log。

## Historical appendix

_None yet._

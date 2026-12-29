# Finished work

> Closed work only: a summary, the evidence pointer, and the historical appendix.
> Never restate a spec here; link to it. Never keep an open item here.

## Summary

### 2026-12-29 — S0 仓库骨架、治理文件与 WebGPU 冒烟

- spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`（v1 批准）；证据：`.agents/implementations/2026-12-29_2018_s0-skeleton-webgpu-smoke.md`、`.agents/implementations/2026-12-29_2024_s0-flat-module-layout-packaging-fix.md`。
- 布局：模块目录平级 —— `moonbaby/`（andares/moonbaby）、`moonkit/`（andares/moonkit）、`demo/00-smoke/`；仓库根不是模块（否则 `.moonignore` 继承会让 moonkit 空归档，实测见架构归档）。
- 交付：`moon.work` 工作区（`andares/moonbaby` + `andares/moonkit` + `demo/00-smoke`）；`moonkit/js`（JsValue/JsPromise 桥）、`gpu`（清屏 + 像素回读最小 WebGPU 绑定，Node mock 测试 100% 分支覆盖）；`demo/00-smoke`（纯 MoonBit ESM 页）；`tools/{ci,check_coverage,smoke_chrome,build_demo_site,fetch_upstream,parity.mbtx}`；`docs/parity.md`（2262 个上游符号，0 ported）、`docs/toolkit.md`、`docs/demos.md`；`README.mbt.md`/`README.zh-CN.md`；`LICENSE`/`NOTICE`/`PORTING.md`；`skills/moonbaby/SKILL.md`；`.github/workflows/ci.yml`；`AGENTS.md` 硬规则（阶段纪律、API 严格跟随上游、三张清单、工具库规则、命名）。
- 验证：`tools/ci.sh` 全绿（fmt/check/test 12、coverage 54/54 + 2/2、parity 无 diff、无头 Chrome 冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`）。首次本地 commit 见 git log。

## Historical appendix

_None yet._

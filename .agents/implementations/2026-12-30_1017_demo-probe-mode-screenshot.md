# 2026-12-30T10:17+08:00 — Demo 停止常驻每帧整帧回读：探针改由 ?probe=1 测试态开启，并优化截图解包循环

`demo/01-clear`、`02-lit-sphere`、`03-pbr-sphere`、`04-environment` 都在 `on_before_render` 里当上一帧回读完成就立刻再排一次 `capture_screenshot`，导致每帧做整帧 GPU 回读（`copyTextureToBuffer` + `mapAsync`）、全帧逐字节解包、全帧 FNV-1a 与多项 DOM 写入。1080p 实测微基准（按 debug 编译产物同形状 JS）：解包 56ms + hash 11ms ≈ 66ms/帧，2560×1440 约 117ms/帧，真实浏览器必然卡顿。这是把 CI 验收采点当成了 demo 的常驻行为。

## 改动

- **Demo 采样改为「首帧 + 交互落定后一次」**（4 个 demo 的 `main.mbt`）：
  - `?probe=1` 走测试探针模式，保持原有连续每帧抓取，`tools/check_demo.sh` 注入该参数（01/02/03 及 04 五个模式 URL 全部带上），原有 DOM 契约（status/pixel/hash/seq、`waitFreshCaptures(2)`）完全不变。
  - 普通访问不挂钩探针：首帧抓一次填 status/pixel，之后仅在真实输入（pointer 拖拽/滚轮触控、wheel、input/change/click/keydown、resize）后静置 10 帧再抓一次，空闲时 0 次回读。
  - `demo/04-environment` 复用现有 `query_param("probe")`；`attach_screenshot_loop` 统一承载两种模式。
  - 四个 demo 的 `create_engine` 传 `SurfaceOptions::new(max_device_pixel_ratio=2.0)`，避免 Retina 3x 下 4x MSAA 目标像素量过大。
- **库内截图解包优化**（`moonbaby/core/screenshot.mbt` `finish_capture`）：把逐字节 `Bytes::makei` 闭包（每字节两次除/模）改为按行/按像素用 `@buffer.Buffer` 写字节；保留 BGRA→RGBA、强制 alpha=255 语义，不涉及 API/DIV。微基准同形状：1080p 解包 56ms → 16ms。
- **文档与规则**：
  - `AGENTS.md` 新增硬规则 13（崔总 2026-12-30）：`demo/*` 是代码用法与渲染效果展示，正常访问不做常驻整帧回读/HUD 采样；CI 探针（每帧 `capture_screenshot` + DOM 采样）只通过 `?probe=1` 开（`tools/check_demo.sh` 注入），或测完即关，禁止作为常驻运行时行为。
  - `docs/demos.md` 顶部补充 demo 展示定位与 probe 说明；`demo/01-clear/README.md`、`03-pbr-sphere/README.md`、`04-environment/README.md` 更新 HUD/探针说明。
  - `tools/check_demo.sh` 更新 URL 并在 DEMO04_CASES 上方加注释说明 `?probe=1` 只用于测试态。
- 构建方式保持 debug（MBTDEV §11 记录过 release JS 常量提升 bug 先例，不做 release 切换）。

## 验证

- `moon fmt --check`、`moon check --deny-warn --target js`：通过。
- `moon test --target js --deny-warn`：285/285；`moon test --target wasm-gc`（纯层）：235/235。
- `tools/check_pure_layers.sh`：OK；`tools/check_coverage.sh`：全库包 100% 分支覆盖。
- `SKIP_BUILD=1 tools/check_demo.sh`：01/02/03 + 04 五个模式全部 OK（probe 模式契约未变）。
- 正常模式实测（headless CDP 脚本，临时文件在 /tmp，未入库）：
  - `/01-clear/`：空闲 1.5s 内 `copyTextureToBuffer` 增量 0；拖拽后 hash 变化且只产生 1 次回读、落定后 0 次；DPR=3 时 canvas 宽/clientWidth = 2.00（上限生效）。
  - `/02-lit-sphere/`、`/03-pbr-sphere/`：空闲 0 次；拖拽后 hash 变化，copiesDelta=1、settleDelta=0。
  - `/04-environment/`（hdr）：空闲 0 次；派发 `demo04-rotation` input 事件后 copiesDelta=1、settleDelta=0，`#demo04-seq` 1→2。
  - `/01-clear/?probe=1`：空闲 1.5s 内仍连续回读（探针模式按预期工作）。

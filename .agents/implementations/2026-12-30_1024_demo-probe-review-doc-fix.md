# 2026-12-30T10:24+08:00 — 第三方复审：修正 demo03 普通采样与 CI 探针文档描述

第三方复审本轮 demo 性能改动时，发现 `demo/03-pbr-sphere/README.md` 开头仍写“per-frame screenshot readback”，与本轮普通模式只首帧及交互落定后采样的实现矛盾。已改为明确说明普通采样时机，并注明 `?probe=1` 才启用每帧 CI 探针。未改动运行时代码。复核证据：`moon check --deny-warn --target js` 通过；`moon test --target js --deny-warn moonbaby/core` 129/129；`SKIP_BUILD=1 tools/check_demo.sh 01-clear` OK；`git diff --check` 通过。

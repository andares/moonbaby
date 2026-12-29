# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件（LICENSE/NOTICE/PORTING/README 英中/AGENTS 硬约束）、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、`docs/parity.md`（生成）+ `toolkit.md` + `demos.md`、`skills/moonbaby/SKILL.md`、`tools/ci.sh`、`.github/workflows/ci.yml`。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`。
- **下一步 S1**：`math`（Vec3/Mat4/Quat/Color/AABB/Ray）+ `gpu` 全量 WebGPU 绑定（spec 生成）+ 录制型 mock；先写 `specs/S1-*.md`。
- **S1 增补 spec**（崔总 2026-12-29 确认）：`specs/S1-gpu-contract.md` —— 在 S1 增加 `gpu` 契约（纯 MoonBit WebGPU 形状）+ `gpu/js` 后端 + `gpu/mock` 录制后端的薄抽象与目标隔离；native 后端不在 S1。

## Open questions

_None._

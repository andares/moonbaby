# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、三张清单、skill、CI 门。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`。
- **S1 已完成**（2026-12-29）：`moonbaby/math`（上游全部纯数学符号，91 个 parity 符号 `ported`）、`moonbaby/gpu` 纯 MoonBit WebGPU 形状契约（全量公开方法/描述符/枚举/limits：render bundle、external texture、error scope、device lost/uncaptured error、async pipeline、surface getConfiguration 等）、`moonbaby/gpu/js` 浏览器后端（生成的 WebGPU 枚举/schema + 资源表/owner 清理/同步异常与 Promise 桥）、`moonbaby/gpu/mock` 录制型 mock（生命周期追踪与扩展注入）、`demo/00-smoke` 迁移；目标隔离（模块 `+js+wasm-gc`，纯包 wasm-gc 可测）、`tools/check_pure_layers.sh`、生成物/parity 可复现门、`tools/check_webgpu_surface.mjs` schema→契约完整性门接入 `tools/ci.sh`；parity 扫描只覆盖上游 API 包（`gpu/` 不进 parity）。spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）；第一个真实渲染 demo（`demo/01-clear`）在 S2。
- **下一步 S2**：`core`（engine/scene/camera/light/transform）+ `mesh` 工厂最小 + `material/standard` 最小 + `frame_graph` 最小 + `demo/01-clear`（纯色 mesh + 轨道相机）；先写 `specs/S2-*.md`。

## Open questions

_None._

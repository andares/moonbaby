# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、三张清单、skill、CI 门。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`。
- **S1 实现与复审修复已落盘、验收未闭合**（2026-12-29）：math、gpu 契约/JS/mock、demo 迁移、纯层/覆盖率/生成物与 WebGPU surface 门均已实现，CI 全绿；但 `tools/gen_gpu_binding.mjs` 仍只生成枚举与 schema 元数据，未按 spec 生成实际类型/描述符/调用壳。当前以手写适配 + `tools/check_webgpu_surface.mjs` 校验成员存在，不能替代生成式绑定；先闭合该项再进入 S2。spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）。
- **S1 闭合后下一步 S2**：`core`（engine/scene/camera/light/transform）+ `mesh` 工厂最小 + `material/standard` 最小 + `frame_graph` 最小 + `demo/01-clear`（纯色 mesh + 轨道相机）；先写 `specs/S2-*.md`。

## Open questions

_None._

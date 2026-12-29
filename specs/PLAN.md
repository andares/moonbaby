# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、三张清单、skill、CI 门。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`。
- **S1 已完成**（2026-12-30 收口验收）：`moonbaby/math`、`moonbaby/gpu` 纯契约、`moonbaby/gpu/js`（TypeScript AST 生成签名 schema/描述符/逐 overload 调用壳 + 手写桥，`.mbti` 签名级门）、`moonbaby/gpu/mock`、`demo/00-smoke` 迁移。spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）与 `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md`。
- **S2 已完成**（2026-12-30 收口验收）：核心渲染闭环与第一个真实渲染 demo。spec：`specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md`；证据见 `.agents/memory/FINISHED.md` 与对应 change record。
  - 包：`moonbaby/mesh`（`create_box_data` / `create_sphere_data`）、`moonbaby/material`（`Material` / `StandardMaterialProps`）、`moonbaby/core`（纯层 engine/surface/scene/camera/light/transform/mesh + 最小 frame graph / `RenderTask` / `RenderTarget` / `FrameGraphContext` + 半球/方向漫反射 standard WGSL + 4x MSAA/reverse-Z + 截图回读 + 1532 条全量错误文案表）、`moonbaby/web`（js-only DOM 边界 + rAF + `attach_control`）。
  - 治理：`docs/divergences.md` 成为上游差异唯一登记处（AGENTS 硬规则 11），`tools/parity.mbtx` 校验并产出 `partial` 状态（110 `ported` + 58 `partial`）。
  - demo：`demo/01-clear` 通过 `tools/check_demo.sh`（DOM `MOONBABY_DEMO01_OK`、中心像素 ≠ 角像素、CDP 拖拽后帧 hash 变化）与 `tools/ci.sh` 全部门。
  - 补漏收口：完整 `IWorldMatrixProvider` / `IParentable` 父级体系、相机层级与审查残留修复（spec：`specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md`；证据见 `.agents/memory/FINISHED.md` 对应补漏记录与 change record）。
- **下一步 S3**：按 `docs/plan-v2.md` §3 主题为「几何工厂 + Standard 材质 + 纹理基础」→ `demo/02-lit-sphere`；先写 `specs/S3-*.md`。S2 已提前完成 S3 的部分内容（`create_box` / `create_sphere` 工厂、Standard 材质的半球/方向漫反射光照、`create_default_camera`、全量 `decode_error` 文案表），写 S3 spec 前查 `docs/parity.md`（`ported` / `partial`）与 `docs/divergences.md`，避免重复实现或覆盖已登记的差异。S3 剩余重点：ground / plane / torus 工厂（`plan-v2` 原定 sphere/box/ground/torus/plane 中的其余三个 + 工厂其余部分）、Standard 材质纹理（`Texture2D` 基础、diffuse texture、sampler、specular 与剩余属性、纹理 dirty 机制）与 `Texture` 基础。

## Open questions

_None._

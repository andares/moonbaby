# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、三张清单、skill、CI 门。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`。
- **S1 已完成**（2026-12-30 收口验收）：`moonbaby/math`（上游全部纯数学符号，91 个 parity 符号 `ported`）、`moonbaby/gpu` 纯 MoonBit WebGPU 形状契约、`moonbaby/gpu/js` 浏览器后端、`moonbaby/gpu/mock` 录制型 mock、`demo/00-smoke` 迁移。生成式绑定经收口 spec 落地：固定 TypeScript `5.9.3` compiler API 解析 pinned `@webgpu/types@0.1.74`（`.repos/` 缓存 + sha256，零 npm 运行时/包管理依赖），生成 33 个封闭枚举、25 个 feature 常量、106 个接口完整签名 schema、53 个真实描述符转换器与 111 个逐 overload 方法/属性调用壳；公开纯契约保留手写语义层（闭合一-of 资源枚举、optional `entryPoint`、optional copy size、可空集合槽位等），`GpuBackend` 后端 trait 同步实现。CI 含纯层无 JS 泄漏、纯包 wasm-gc check/test、100% 分支覆盖、生成器测试、4 个生成物 `git diff` 复现与读取 `.mbti` 的签名级完整性门 `tools/check_webgpu_surface.mjs`。spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）与收口 spec `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md`。
- **下一步 S2**：`core`（engine/scene/camera/light/transform）+ `mesh` 工厂最小 + `material/standard` 最小 + `frame_graph` 最小 + `demo/01-clear`（纯色 mesh + 轨道相机）；先写 `specs/S2-*.md`。

## Open questions

_None._

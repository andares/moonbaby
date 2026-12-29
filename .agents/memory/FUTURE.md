# Future and deferred

> Every entry needs: what, why it waits, and the trigger that would bring it back.
> Adopted entries move to `specs/PLAN.md` and leave a one-line pointer behind.

- **npm 自动发版（CI/CD）** — 等库成型后再配（`andares/moonbaby` → npm `moonbaby`；`andares/moonkit` → `@andares/moonkit`；unscoped `moonkit` 已被占）。崔总已有 GitHub CI/CD 发布经验。触发：S9 发布阶段。
- **skill 发布到 mooncakes.io + `scripts/install-skills.sh`** — mooncakes skills 无依赖机制，需两条 download 组合（moonbaby skill + babylite skill）。触发：S9。
- **babylite skill 独立发布（`andares/babylite`）** — 仅在外部使用者需要一键装配套 skill 时做；本机已有本地安装。触发：有外部用户 / S9。
- **S3–S9 阶段** — 每阶段先写 `specs/S3..S9-*.md` 再开工；S1（math + gpu 契约/js/mock）已完成（2026-12-30），S2（核心渲染闭环 + `demo/01-clear` + 差异登记机制）已完成（2026-12-30）。触发：上一阶段验收通过后。S2 已提前做掉部分 S3 计划项（box/sphere 工厂、standard 半球/方向漫反射、`create_default_camera`、全量 `decode_error` 文案表），S3 spec 先查 `docs/parity.md` 与 `docs/divergences.md` 剩余项。
- **相机作为子节点的 world-matrix parent（DIV-073）** — S2 `SceneNode.parent` 只能是 `&SceneNode`，而 `Camera` 是 `ArcRotateCamera` 别名、未实现该 trait；因此 `add_to_scene` 的 Camera 分支目前只递归加入子节点，未设置父级，相机子网格不会继承相机变换。为什么等：需要能同时容纳 SceneNode 与 Camera 的 world-matrix parent 抽象，属于公开类型设计，不能在第三方审查中悄悄破坏 API。触发：S3+ 处理相机/场景层级或 `DIV-073` 追平时；先确定抽象与迁移兼容方案，再修改 `add_to_scene` 和矩阵传播测试。
- **S0 未做但计划内的验证：`moon package --list`** — S0 不发布模块，留到 S9 发布前检查归档内容。触发：S9。
- **提高各渲染后端的一致性能力（WebGPU / Vulkan / Metal / D3D12）** — 当前跨后端策略是「只保证核心子集可用、接受非像素级一致」，先保留后端点与能力矩阵；后续若要提高一致性，需要逐后端补齐 shader/管线特性、统一能力降级、建立像素与行为差分测试（并跟踪 moonnaga 对导数/纹理存储/原子等缺口的补齐）。详见 `docs/research-render-backends.md` §4.3、§5。触发：native 后端落地并有跨后端交付需求，或出现多后端一致性相关的使用问题。
- **全部阶段完成后：升级本地 Babylon Lite 上游源码到最新版本并比较变更** — 崔总 2026-12-30 指示：S0–S9 全部完成后，随时可将本地源码副本 `../Babylon-Lite`（路径见 `AGENTS.md` Upstream source）更新到最新 `npm-lite-vX.Y.Z` tag，比较新旧版本提交/源码差异，并据此更新版本基线与 parity/divergences；升级命令见 `.agents/memory/ARCHITECTURE.md` Upstream source 节。为什么等：S0–S9 期间 API 严格按 1.48.0 机械映射，换基线会让 parity 漂移。触发：S9 阶段验收通过、10 个阶段全部完成。
- **全阶段完成后：召唤高阶 AI 复审单元测试覆盖率并修 bug** — 崔总 2026-12-29 指示：10 个阶段（S0–S9）全部完成后，做一轮「召唤高阶 AI 检查单元测试覆盖率 + bug 修补」的专项。为什么等：阶段内已有 100% 分支覆盖门（`tools/check_coverage.sh`）与逐阶段验收，高阶复审放在全部 API/后端落地后才有全局视角（跨阶段漏测、投机测试、覆盖率造假、边界 bug 才能被横向比对）。触发：S9 阶段验收通过、10 个阶段全部完成。
- **接入 native 后端（wgpu-native；Vulkan 为其后端之一）+ 添加 Vulkan 可运行的 demo** — 现阶段 S1 只做抽象层（`gpu` 契约 + `gpu/js` + `gpu/mock`），**不马上接 Vulkan**（见 `specs/S1-gpu-contract.md` 的 Out）；未来别忘记接上 native 后端并补一个在 Vulkan 上跑通的 demo。**不直绑 Vulkan**（不自己写 instance/device/swapchain 生命周期、memory allocator/barrier/layout transition、WGSL→SPIR-V 编译、多平台窗口 surface）；接入走 WebGPU 模型，优先评估 `wgpu-native`（`wgpu_mbt`，含完整 WGSL/Naga），备选 Dawn（Tint 编译 WGSL；目前无现成 MoonBit 绑定，需自写 C FFI / `extern "C"` native-stub，成本高于 `wgpu_mbt`），或等 `moonwgpu`+`moonnaga` 补齐 shader 特性；native 首期先做 offscreen/readback，再考虑窗口 surface；demo 应能在 Vulkan 上跑通并记录后端/运行命令/能力表（及与浏览器后端的差异）。触发：S1 契约与 JS/mock 后端验收通过、开始考虑 native 渲染时。

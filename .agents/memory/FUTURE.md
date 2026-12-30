# Future and deferred

> Every entry needs: what, why it waits, and the trigger that would bring it back.
> Adopted entries move to `specs/PLAN.md` and leave a one-line pointer behind.

- **npm 自动发版（CI/CD）** — 等库成型后再配（`andares/moonbaby` → npm `moonbaby`；`andares/moonkit` → `@andares/moonkit`；unscoped `moonkit` 已被占）。崔总已有 GitHub CI/CD 发布经验。触发：S9 发布阶段。
- **skill 发布到 mooncakes.io + `scripts/install-skills.sh`** — mooncakes skills 无依赖机制，需两条 download 组合（moonbaby skill + babylite skill）。触发：S9。
- **babylite skill 独立发布（`andares/babylite`）** — 仅在外部使用者需要一键装配套 skill 时做；本机已有本地安装。触发：有外部用户 / S9。
- **S5–S9 阶段** — 每阶段先写 `specs/S5..S9-*.md` 再开工；S0–S4 已实现（S4：PBR 直接光 + WGSL 组合器 + 场景构建收口，`demo/03-pbr-sphere`，2026-12-30，待人工验收）。触发：S4 人工验收通过后进入 S5（IBL / 环境光照）。
- **S0 未做但计划内的验证：`moon package --list`** — S0 不发布模块，留到 S9 发布前检查归档内容。触发：S9。
- **提高各渲染后端的一致性能力（WebGPU / Vulkan / Metal / D3D12）** — 当前跨后端策略是「只保证核心子集可用、接受非像素级一致」，先保留后端点与能力矩阵；后续若要提高一致性，需要逐后端补齐 shader/管线特性、统一能力降级、建立像素与行为差分测试（并跟踪 moonnaga 对导数/纹理存储/原子等缺口的补齐）。详见 `docs/research-render-backends.md` §4.3、§5。触发：native 后端落地并有跨后端交付需求，或出现多后端一致性相关的使用问题。
- **全部阶段完成后：升级本地 Babylon Lite 上游源码到最新版本并比较变更** — 崔总 2026-12-30 指示：S0–S9 全部完成后，随时可将本地源码副本 `../Babylon-Lite`（路径见 `AGENTS.md` Upstream source）更新到最新 `npm-lite-vX.Y.Z` tag，比较新旧版本提交/源码差异，并据此更新版本基线与 parity/divergences；升级命令见 `.agents/memory/ARCHITECTURE.md` Upstream source 节。为什么等：S0–S9 期间 API 严格按 1.48.0 机械映射，换基线会让 parity 漂移。触发：S9 阶段验收通过、10 个阶段全部完成。
- **全阶段完成后：召唤高阶 AI 复审单元测试覆盖率并修 bug** — 崔总 2026-12-29 指示：10 个阶段（S0–S9）全部完成后，做一轮「召唤高阶 AI 检查单元测试覆盖率 + bug 修补」的专项。为什么等：阶段内已有 100% 分支覆盖门（`tools/check_coverage.sh`）与逐阶段验收，高阶复审放在全部 API/后端落地后才有全局视角（跨阶段漏测、投机测试、覆盖率造假、边界 bug 才能被横向比对）。触发：S9 阶段验收通过、10 个阶段全部完成。
- **全阶段完成后：建设文档站并发布到 moonbaby.cthun.com（GitHub Pages）** — 崔总 2026-12-30 指示：「在全阶段完成后，还是要做一个文档站，还是发在 moonbaby.cthun.com 域名上（利用 github 提供的页面服务）」。为什么等：S0–S9 期间公开 API 与文档注释仍在演进，文档站放到全部阶段完成后统一做；域名与托管方式已定（GitHub Pages 自定义域名 `moonbaby.cthun.com`）。触发：S9 阶段验收通过、10 个阶段全部完成。
- **项目长期方向：紧跟上游 Babylon Lite + MoonBit 下多后端支持（后端支持为 API 能力阶段完成后的主攻方向）** — 崔总 2026-12-30 指示：「这个项目的发展方向就是紧跟上游 babylon lite，同时在 moonbit 下提供多后端支持，之后端支持将是在 api 能力阶段完善后的后续主攻方向」。为什么等：当前 S0–S9 主线仍是严格机械映射上游 API（硬规则 5）；多后端的具体落地（native 后端选型、Vulkan demo、跨后端一致性）见本文件「提高各渲染后端的一致性能力」「接入 native 后端」条目。触发：API 能力阶段（S0–S9）完善并验收通过后，把多后端支持作为下一阶段主攻方向正式立项（写 spec）。
- **接入 native 后端（wgpu-native；Vulkan 为其后端之一）+ 添加 Vulkan 可运行的 demo** — 现阶段 S1 只做抽象层（`gpu` 契约 + `gpu/js` + `gpu/mock`），**不马上接 Vulkan**（见 `specs/S1-gpu-contract.md` 的 Out）；未来别忘记接上 native 后端并补一个在 Vulkan 上跑通的 demo。**不直绑 Vulkan**（不自己写 instance/device/swapchain 生命周期、memory allocator/barrier/layout transition、WGSL→SPIR-V 编译、多平台窗口 surface）；接入走 WebGPU 模型，优先评估 `wgpu-native`（`wgpu_mbt`，含完整 WGSL/Naga），备选 Dawn（Tint 编译 WGSL；目前无现成 MoonBit 绑定，需自写 C FFI / `extern "C"` native-stub，成本高于 `wgpu_mbt`），或等 `moonwgpu`+`moonnaga` 补齐 shader 特性；native 首期先做 offscreen/readback，再考虑窗口 surface；demo 应能在 Vulkan 上跑通并记录后端/运行命令/能力表（及与浏览器后端的差异）。触发：S1 契约与 JS/mock 后端验收通过、开始考虑 native 渲染时。

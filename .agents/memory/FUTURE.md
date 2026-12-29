# Future and deferred

> Every entry needs: what, why it waits, and the trigger that would bring it back.
> Adopted entries move to `specs/PLAN.md` and leave a one-line pointer behind.

- **npm 自动发版（CI/CD）** — 等库成型后再配（`andares/moonbaby` → npm `moonbaby`；`andares/moonkit` → `@andares/moonkit`；unscoped `moonkit` 已被占）。崔总已有 GitHub CI/CD 发布经验。触发：S9 发布阶段。
- **skill 发布到 mooncakes.io + `scripts/install-skills.sh`** — mooncakes skills 无依赖机制，需两条 download 组合（moonbaby skill + babylite skill）。触发：S9。
- **babylite skill 独立发布（`andares/babylite`）** — 仅在外部使用者需要一键装配套 skill 时做；本机已有本地安装。触发：有外部用户 / S9。
- **S1–S9 阶段** — S1（math + gpu 全量绑定）先写 `specs/S1-*.md` 再开工。触发：S0 验收通过后。
- **S0 未做但计划内的验证：`moon package --list`** — S0 不发布模块，留到 S9 发布前检查归档内容。触发：S9。
- **提高各渲染后端的一致性能力（WebGPU / Vulkan / Metal / D3D12）** — 当前跨后端策略是「只保证核心子集可用、接受非像素级一致」，先保留后端点与能力矩阵；后续若要提高一致性，需要逐后端补齐 shader/管线特性、统一能力降级、建立像素与行为差分测试（并跟踪 moonnaga 对导数/纹理存储/原子等缺口的补齐）。详见 `docs/research-render-backends.md` §4.3、§5。触发：native 后端落地并有跨后端交付需求，或出现多后端一致性相关的使用问题。

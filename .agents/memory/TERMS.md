# Terms

只收易混的术语。来源：`docs/plan.md`、`docs/plan-v2.md`（2026-12-29）。

| 术语 | 含义 | 易混对象 |
| --- | --- | --- |
| 上游 | Babylon Lite：npm 包 `@babylonjs/lite`（1.48.0，2026-12-17，Apache-2.0），被移植的对象 | 本项目 `moonbaby` |
| moonbaby | 本仓库的库项目名；mooncakes 模块 `andares/moonbaby`（主库） | 上游 Babylon Lite |
| moonkit | 工具库模块 `andares/moonkit`（目录 `moonkit/`），moonbaby 的基础工具库集群；不依赖 moonbaby | 主库 moonbaby、npm 上的 `@andares/moonkit` |
| mooncakes | MoonBit 的包注册表，模块名形如 `user/mod`；命名空间锁死账号用户名 | 泛称的「mooncake」 |
| JS 后端 / wasm-gc | MoonBit 的两个编译目标；`extern "js"` 只在 JS 后端可用，wasm-gc 报 E4156 | native / wasm 后端 |
| 阶段 S0–S9 | 十个会话边界阶段（`docs/plan-v2.md` §3）；每阶段必须完整完成（`AGENTS.md` 硬规则 4） | 「里程碑 M0–M3」（第一轮报告的粗略分期，已被 S0–S9 取代） |
| 三张清单 | `docs/parity.md`（上游接口覆盖，生成）、`docs/toolkit.md`（moonkit 包与引入评估）、`docs/demos.md`（demo 清单） | — |

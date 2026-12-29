# 2026-12-29T18:03+08:00 — 补充 mooncakes 命名空间查证到方案报告 §13

在 `docs/plan.md` §13 第 4 项（命名）下补入 2026-12-29 查证结论：

- mooncakes 命名空间 = 账号用户名，一账号一个命名空间，无多命名空间/子命名空间机制。
  - 官方 Module Configuration 文档：For modules published to mooncakes.io, the module name must begin with the username.
  - 已发布模块 PUBLISHING.md 记录注册表 403：User mismatch: The username in the module config file (…) does not match the authenticated user's username (…).
  - mooncakes.io/register 页面：Continue with GitHub 或邮箱注册（可自选 Username）。
  - API 查询：`GET https://mooncakes.io/api/v0/user/andares` 返回 username=andares、avatar 为 GitHub、modules 为空 → 账号已存在，可直接发布 `andares/moonbaby`；`moonbitlang`、`moonbit-community` 头像为空，是独立账号命名空间。
- 相关发布规范要点（SemVer 2.0.0、1.0 前不可发 >=1.0.0、`.moonignore`/`.gitignore`、`moon package --list`、`moon publish --dry-run`）已在答复中给出，未写入仓库。

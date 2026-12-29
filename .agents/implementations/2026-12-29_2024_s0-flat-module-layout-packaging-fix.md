# 2026-12-29T20:24+08:00 — S0 修正：模块目录平级化（moonbaby/ + moonkit/），修复 moonkit 空归档

S0 收尾时发现并修复一个打包布局问题：`moonkit` 作为嵌套模块嵌在根目录主模块内时，根 `.moonignore` 的 `moonkit/` 排除规则按目录树继承、也对 `moonkit` 自己的 `moon package` 生效 → `andares-moonkit-0.1.0.zip` 为空归档；去掉该规则则主库归档混入 `moonkit/*`。`/moonkit/` 锚定与嵌套 `.moonignore` 的 `!` 反包含实测均无法区分两种打包上下文（所有变体在 2026-12-29 本机验证）。

修复：模块目录平级化 —— 仓库根不再是模块，`moon.work` members = `["moonbaby", "moonkit", "demo/00-smoke"]`；主库文件移入 `moonbaby/`（moon.mod、moon.pkg、pkg.generated.mbti、gpu/、README.mbt.md、README.zh-CN.md、LICENSE、NOTICE、PORTING.md），`moonkit/` 与 `moonbaby/` 平级并补 `moonkit/LICENSE`；删根 `.moonignore`；根 `README.md` 改为指向 `moonbaby/README.mbt.md` 的软链；README 里 docs 链接改为 `../docs/...`；`tools/check_coverage.sh`、`tools/parity.mbtx` 扫描根改为 `moonbaby moonkit` 且跳过无 `.mbt` 源的空载体包（根包 `moon.pkg` 仅承载 README doc test）；AGENTS.md Layout、ARCHITECTURE.md Layering 同步。内部布局调整属 D2 允许范围。

证据（2026-12-29）：`moon package --list`（moonbaby）→ LICENSE/NOTICE/PORTING/README*/gpu/*/moon.mod/moon.pkg/pkg.generated.mbti；`moon package --list`（moonkit）→ LICENSE/README.md/js/*/moon.mod；`tools/ci.sh` 全绿（fmt、check、test 12/12、coverage 54/54 + 2/2、lists、parity 无 diff、smoke OK）；提交 625699c（amend 进 S0 首提交，未 push）。

# MBTDEV — MoonBit 库项目开发规范（可搬运）

> 本文件是 moonbaby 沉淀的 **MoonBit 项目开发规范**，目的是整文件复制到下一个 MoonBit 项目即可沿用。
> 事实基线：**2026-12-29**，`moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`（本机实测）；
> 标 `[项目]` 的段落是 moonbaby 专属，搬运时可删。通用语言/工具链知识以本机 `moon ide doc` 与
> 已安装的 `moonbit` skill 为权威，本文件只记录「怎么做」的约定与实测过的坑。

## 0. 搬运清单 [项目]

- 整文件复制 `.agents/memory/MBTDEV.md` 到新仓库同名路径；新仓库 `AGENTS.md` 的 Memory 索引里登记并标「写 MoonBit 代码前必读」。
- 删掉本文件中标 `[项目]` 的段落（只有 §9 的 `util/` 集群约定与少量示例）。

---

## 1. 项目布局

| 层 | 文件 | 规则 |
| --- | --- | --- |
| module | 根目录 `moon.mod`（新 DSL，非 JSON） | 发布与依赖单位；名字形如 `user/name` |
| package | 每个目录一个 `moon.pkg` | 编译/命名空间单位；**同包所有 `.mbt` 共享作用域**，文件名不是路径 |
| file | `*.mbt` | 只是组织单位；顶层项用 `///|` 分块 |
| workspace | 根 `moon.work`（`members = [".", "util", …]`） | 多模块同仓（主库 + 工具库 + demo）；成员间依赖写 `"user/mod@0.1.0"`，版本号被忽略、本地解析（实测嵌套模块可行） |

- 跨包调用：`moon.pkg` 里 `import { "pkg/path" }`，源码写 `@别名.fn`；**源码没有 `import` 语句**。
- core 包（除 prelude）都要显式 import：`"moonbitlang/core/json"`、`"moonbitlang/core/test"` … 漏了报 E4037。
- 测试专用依赖写 `import { … } for "test"` / `for "wbtest"`。
- 黑盒/白盒测试见 §3。

## 2. 清单（moon.mod / moon.pkg）

```moonbit
// moon.mod
name = "user/module"
version = "0.1.0"            // SemVer；MoonBit 1.0 前不能发 >= 1.0.0 的版本
readme = "README.mbt.md"
repository = "https://github.com/user/repo"
license = "Apache-2.0"       // SPDX
keywords = [ ]
description = "..."
preferred_target = "js"      // 默认后端；含 extern "js" 的模块必须声明，否则 moon package 内置 check 走 wasm 失败
supported_targets = "js"     // 或 "+js+wasm-gc" / "+all-js"
source = "src"               // 可选；默认 "."
import { "moonbitlang/x@0.5.10" }
```

```moonbit
// moon.pkg
import {
  "user/module/pkg",
  "moonbitlang/core/json",
  "moonbitlang/x/encoding" @enc,
}
import { "moonbitlang/core/test" } for "test"
pkgtype(kind: "library")        // library(默认) / executable / foreign_library
supported_targets = "js"        // 包级；与模块级取交集
options(link: { "js": { "format": "esm" } })   // foreign_library 产出 ESM
options("allow-experimental-packages": true)
options("max-concurrent-tests": 2)
```

实测坑：
- `options(...)` 一个 `moon.pkg` **只能写一次**（重复报 E4192）；键值里的 `format` 要加引号（`{ "format": "esm" }`）。
- `extern "js"` **不支持 wasm-gc**（E4156）→ 含 `extern "js"` 的包写 `supported_targets = "js"`；`moon package` 的 check 才会按 js 走。
- `#export_name("name")`：只用于 `foreign_library` 里的 public 非泛型、非可选参数函数；JS 产物里只有从 `#export_name`/`main` 可达的代码会被保留（DCE 实测）。

## 3. 测试规范

### 3.1 三类文件

| 文件 | 访问范围 | 写法要求 |
| --- | --- | --- |
| `<pkg>_test.mbt`（黑盒，**默认**） | 只有 public API | 必须 `@pkg.fn(...)`（否则 warning 25） |
| `<pkg>_wbtest.mbt`（白盒） | 同包私有 | 直接调用；只在私有实现需要直接验证时写 |
| 内联 `test "name" { … }` | 同文件所在包 | 可直接调用；也用于 `async test` |
| `///` 文档测试 / `.mbt.md` | 黑盒 | 见 §4 |

### 3.2 断言与快照

- 简单值：`assert_eq` / `assert_true` / `assert_false`；**不要**用 `inspect` 打结构体/数组（Show 弃用警告）。
- 结构化值：`debug_inspect(v, content=…)`（`#derive(Debug)`）——默认选择；深层嵌套用 `json_inspect`（`#derive(ToJson)`）。
- 更新快照：`moon test <path> --update`，然后**必须 `git diff` review**，再跑一遍 `moon test`。
- 测试工作目录 = **模块根**（不是包目录）；相对路径按模块根解析。
- 测试并行执行；共享全局状态/端口的测试用 `options("max-concurrent-tests": 2)` 或 `--no-parallelize`。
- 属性测试用 `quickcheck`（`#derive(Arbitrary, Shrink, Debug)` + `@quickcheck.check(..., seed=…)`）；发现反例固化成普通测试。

### 3.3 覆盖率：库项目按 100% 分支覆盖做

```bash
moon test --enable-coverage            # 插桩跑
moon coverage report -f summary        # 如 lib.mbt: 3/4  → Total: 3/4（分支覆盖）
moon coverage report -f html           # _coverage/index.html
moon coverage report -f full_summary   # 更细
moon coverage report -f cobertura -o cov.xml
moon coverage clean                    # 清掉插桩数据
```

实测约定：
- 覆盖率是**分支**覆盖；`#coverage.skip` 可跳过整个函数的插桩（只用于确不可达的防御分支，**必须写注释理由**）。
- **切换后端前先 `moon coverage clean`**：同一包 wasm 与 js 的 trace 混在一起时 `coverage report` 报
  `error: conflicting trace metadata for file id '<pkg>$lib'`（实测）。
- `moon coverage report` **没有阈值参数**（实测 help）→ CI 门用脚本解析 `summary`/`cobertura` 输出判 100%。
- 100% 的做法：每个 `pub fn` 至少一个黑盒测试；每个 `if`/`match` 的两条边都构造输入；`extern "js"` 薄壳用录制型 mock 测调用参数与顺序，不直接测真实 GPU；私有辅助函数通过 public 行为间接覆盖。
- CI 可跑单一后端（JS）覆盖；纯逻辑包也可以单独在 wasm-gc 跑测。

### 3.4 测试命令

```bash
moon test                                  # 全模块（包内 .mbt.md 的 mbt check 块也会被跑）
moon test <pkg 目录或文件>                  # 最窄范围
moon test --outline                        # 列出将跑哪些测试（含 doc test 条目）
moon test --filter 'fn::*'                 # 按测试名 glob
moon test -i 0 / --doc-index 0             # 单文件第 n 个 test / 第 n 个 doc test
moon test --no-parallelize
moon test --deny-warn                      # CI
moon test --target js                      # 需要浏览器 API/JS 互操作时
```

## 4. 文档规范与 `mbt check` 实践

### 4.1 文档来源即真相

- 公共 API 必须有 `///` 文档注释：第一行一句话说清「做什么 / 什么时候用」；`///|` 分块。
- `moon doc --serve` 起本地文档站；`moon ide doc '@pkg.*'` 查签名（AI/工具都以此为准）。
- `pkg.generated.mbti` 是公共 API 契约：**不要手改**；`moon check` / `moon info` 会刷新；CI 可用 `moon info && git diff --exit-code` 检查契约变更有没有显式提交（可选门）。
- 项目 README 用 `README.mbt.md`（可执行 markdown），`README.md` 软链到它；`moon.mod` 的 `readme` 指向它。
- 发布忽略规则：有 `.moonignore` 时**替换** `.gitignore`（不合并）；点开头路径默认排除（要保留写 `!/.x`）；包根 `_build/` 永不打包。

### 4.2 `mbt check`（文档里的可执行代码块）加在哪

- `///` 文档注释里写 ```` ```mbt check ```` 块：块内是普通 MoonBit 代码，`moon check` 类型检查、`moon test` **默认执行**（实测 `moon test --outline` 能看到 doc test 条目）。
- **加在**：对外入口 / 用法不直观 / 有前置条件有坑的 API（如 `create_engine`、`load_gltf`、带关键 option 的工厂、必须按顺序调用的流程）——每个入口一个最小可运行示例，顺手就是活文档。
- **不加在**：getter、一行转发、纯算术小工具——放 `_test.mbt` 里测（doc test 维护成本 > 收益）。
- **流程/教程**：`README.mbt.md` 或 `docs/*.mbt.md` 的 `mbt check` 围栏；独立 `.mbt.md` 可用 frontmatter 声明 import/backend。
- 围栏语义：`moonbit` 不编译；`mbt` 只编译不运行；`mbt check` 编译并跑；`mbt nocheck` 不检查。
- 约束：文档测试是**黑盒**（必须写 `@pkg.fn`）；**不继承**被文档函数的 `#cfg`（要限制后端把 `#cfg` 写在测试块上）；doc test 里不要用未限定同包名（warning 25）。

## 5. 错误处理与常见警告

- 可抛错函数签名写 `raise` / `raise SomeError`；调用者传播**直接调用**（没有 `!`/`?` 运算符；`try!` 是遇到错误就 panic）。
- 处理：`try expr catch { e => … }`；`noraise { … }` 承诺不抛。
- 可失败 API 优先 `T raise E`，别把 `Result[T, E]`（E 是 error 类型）当返回值（警告 78）。
- 高频错误/警告：E4037 未 import core 包；E4015 方法未 `extend T with Trait::{m}`；E4192 清单语法；warning 25 测试里未写 `@pkg.`；warning 20/27 Show 弃用；`guard` 不穷尽 → 警告 87。
- 结构体可变字段：`pub(all) struct S { mut x : Int }`（`pub mut` 字段不可用）；外部要能构造/改才用 `pub(all)`，否则 `pub struct` + setter。

## 6. FFI（`extern "js"`）规则（本项目最常用）

```moonbit
#external
pub type Canvas                 // JS 后端 = any

extern "js" fn js_width(c : Canvas) -> Int = "(c) => c.width"

extern "js" fn js_multi(...) -> Unit =
  #|(a, b) => { ... }
```

- 模块名绑定 `fn f = "lodash" "identity"` 生成的是**全局** `lodash.identity(...)`，不是 `import` → MoonBit 不能直接 import npm ESM；需要 npm 包要 JS 入口挂全局。
- `#export_name("name")` + `pkgtype(kind: "foreign_library")` + `options(link: { "js": { "format": "esm" } })` → 产出 ESM，并生成 `.d.ts` + `moonbit.d.ts`（`#external type` 在 d.ts 里是 `any`）。
- **async 导出是 CPS**：直接给 `#export_name` 标 `async fn` → JS 侧签名 `(args, _cont, _err_cont)`，不是 Promise。要 JS Promise：在同步导出函数里 `@js_async.Promise::from_async(() => { … })`（返回 `@js_async.Promise[T]`，d.ts 为 `any`）；或在 MoonBit `async fn` 里 `@js_async.Promise::wait(p)` 等 JS Promise。引入 `core/async` 会让最小 bundle 从 ~1KB 变 ~57KB（debug/未压缩，实测）。
- 类型映射：`Bool`→boolean、整数→number、`Bytes`→`Uint8Array`、`FixedArray[T]`→`T[]`（**`FixedArray[Float]` 不是 `Float32Array`**，生成普通数组 + `Math.fround`）、`#external type`→`any`、带载荷 struct/enum 布局不稳定不要跨 FFI 当内存读。
- `extern "js"` 内联 lambda 里可以写任意 JS 表达式（含 `class extends HTMLElement {…}`，实测可编译）；`customElements.define` 可以写在 MoonBit 包里。
- DCE 以 `#export_name`/`main` 为根；给 JS 的导出面要小。

## 7. CI 门（建议）

```bash
moon fmt --check                                 # 格式（实测 --check 存在）
moon check --deny-warn --target js               # 类型 + 警告
moon test --target js --deny-warn                # 测试（含 doc test）
moon test --enable-coverage --target js          # 覆盖率插桩
moon coverage report -f summary                 # + 阈值脚本判 100%
moon info && git diff --exit-code                # .mbti 契约一致性（可选）
moon package --list                              # 发布前看归档
```

（`moon fmt` / `moon check` / `moon test` / `moon coverage` / `moon info` / `moon package` 均为本机实测命令。）

## 8. 发布到 mooncakes.io

- **命名空间 = 账号用户名**（官方文档：module name must begin with the username；注册表 403 `User mismatch …`）→ 一个账号一个命名空间；要新命名空间需另注册账号（邮箱注册可自选用户名；GitHub 登录 = GitHub 用户名）。
- `moon login`（需要真终端，写 `~/.moon/credentials.json`，单文件单 token）；CI 把该文件内容写进 `$HOME/.moon/credentials.json` 再 `moon publish`。
- 版本 SemVer 2.0.0；MoonBit 1.0 前不能发 `>= 1.0.0`（用 0.x）；`private = true` 可限权。
- 流程：`moon package --list` → `moon publish --dry-run`（只校验）→ `moon publish`；`moon deprecate <mod> --reason …` 弃用。
- 归档尊重 `.gitignore`，有 `.moonignore` 时替换它。

## 9. 工具库集群 `util/`（[项目]）

- `util/` 是**嵌套模块**（独立 `moon.mod`，如 `andares/moonkit`）+ 根 `moon.work` 成员；主库依赖它，它**不依赖主库** → 将来整目录摘出去即可单独发布。
- 先搜索再自建：`moonbitlang/core`（76 包）、`moonbitlang/x`、`moonbitstack/*`、`Milky2018/toolkit` 有就依赖；没有再进 `util/`。
- 禁止重复实现；新工具必须进 `util/`；每个 util 包 100% 覆盖 + doc test + 登记在 `docs/toolkit.md`。
- 不引入 JS 库（如 es-toolkit / lodash）：MoonBit 不能 import npm ESM，且破坏纯 MoonBit 与跨后端目标。

## 10. Skill 发布（`mooncakes.io/skills`）

- `moonx moonbit-community/skills publish ./skills/<name> --version <ver>`；`download OWNER/NAME@VER --extract <dir>`；`list`。
- 要求：根 `SKILL.md`，YAML frontmatter 单 mapping；`name` 1–64 个小写字母/数字/单连字符（首尾非连字符）；`description` 非空 ≤1024 字符；`SKILL.md` ≤256 KiB；无依赖机制（要组合就写安装步骤/脚本）。
- 精简原则：skill 只写「本库特有」的事实（映射、坑、模板、命令）；上游语义交给配套 skill；`one fact, one home`。

## 11. 高频踩坑速查

| 症状 | 原因 / 解法 |
| --- | --- |
| `extern "js" is unsupported in wasm-gc backend`（E4156） | 包加 `supported_targets = "js"`，模块 `preferred_target = "js"` |
| `moon package` 报 wasm 不支持 | 同上；内置 check 不看 `--target` |
| `moon.pkg` 报 `unexpected token format` | `options` 的 link 键要带引号：`{ "format": "esm" }` |
| `moon.pkg` 报 `Duplicate key 'options'` | 一个包里 `options(...)` 只能有一处，把键合并进去 |
| `#export_name` 导出的 `async fn` 在 JS 侧没有 Promise | 用 `@js_async.Promise::from_async` 包一层（§6） |
| 覆盖率 report 报 conflicting trace metadata | 切后端前 `moon coverage clean` |
| `FixedArray[Float]` 传进 JS 不是 Float32Array | 生成的是普通数组；用 `Bytes`（Uint8Array）或 JS helper 转 |
| `moon check` 默认后端不是 js | 模块写 `preferred_target = "js"`；命令可显式 `--target js` |
| `inspect` 打结构体触发 Show 弃用 | 用 `debug_inspect` + `#derive(Debug)` |
| `moon test` 找不到测试入口 | 检查 `_test.mbt` 是否 `@pkg.fn` 或函数是否 `pub` |
| `--release` JS 构建常量提升 bug（先例：three.mbt `repro/release_hoist_cycle`） | 保留 debug 构建做 demo；release 加回归冒烟 |

# moonbaby 方案报告 · 第二轮（2026-12-29）

> 承接第一轮 [`docs/plan.md`](./plan.md)（调研稿）。本轮按崔总的 8 个问题/补充做修订：
> ① 原生重写 vs 绑定 ② 许可证与伦理 ③ 工作量与 5–10 阶段划分 ④ MoonBit 开发规范（`MBTDEV.md`）
> ⑤ skill 设计（与 babylite skill 组合）⑥ demo 目录 ⑦ 基础工具库集群（含 es-toolkit 评估）⑧ 三张清单；另附 npm 包名计划。
> 状态：**第二轮修订稿**，仍为待拍板。第一轮事实（上游画像、MoonBit 实测、规模数据）继续有效，引用方式：`plan.md §N`。

---

## 0. 本轮结论摘要

1. **确认原生重写**。绑定路线不是「不想做」，是三条实测硬障碍（§1）：MoonBit 不能 `import` npm ESM；`extern "js"` 只能内联 lambda 或绑全局；绑定必然强制 npm + bundler 且类型安全落空。上游「纯数据 + 工厂函数」的心智模型正是 MoonBit 好写的那种，原生重写是干净解。
2. **许可证合规且无伦理问题**（§2）：上游 Apache-2.0；履行 §4 义务（保留 LICENSE、写 NOTICE、标注修改）+ 不碰商标 + 明示"非官方衍生"即可。"放弃版权"要说精确：**上游版权不能放弃（不是你的），你能做的是整体以 Apache-2.0 跟随上游发布**；你自己的新增部分用同一许可即可，不要写 public domain。
3. **10 个阶段（S0–S9）**（§3），每阶段一个会话边界：出口 = 可运行 demo + 测试 + 覆盖率 + 清单更新；预计 12–16 个会话，核心代码 6–9 万行 MoonBit + 工具库 1–2 万行。
4. **`MBTDEV.md` 已落地**到 `.agents/memory/MBTDEV.md`（§4 摘要）：测试三类文件、覆盖率 100% 的实操、`mbt check` 文档测试的判据（**关键入口/易错 API 加 doc test；getter/一行工具不加，放 `_test.mbt`**）、CI 门、FFI 坑、发布。
5. **skill**（§5）：mooncakes skills 机制没有依赖字段（实测源码）→ moonbaby skill 做成**精简补充**，babylite skill 原样单独发布（2.3MB/78 文件不进 moonbaby）；用「SKILL.md 声明前置 + `scripts/install-skills.sh` 两条 download」组合。
6. **demo**（§6）：`demo/NN-name/`，每阶段对齐一个可跑的纯 MoonBit demo，`tools/build_demo_site.sh` → `_site/` 静态服。
7. **工具库集群**（§7）：`util/` 嵌套模块（独立 `moon.mod`，如 `andares/moonkit`，名待定），主线只依赖它、它不反向依赖；先查 `core`/`x`/`async`/`moonbitstack`，没有再自建。**es-toolkit 是 TS 库，MoonBit 不能引入**，只借鉴 API 设计。
8. **三张清单**（§8）：`docs/parity.md`（上游接口）、`docs/toolkit.md`（工具库）、`docs/demos.md`（demo），自动生成 + CI 检查 drift。
9. **npm 名**（§9）：`@andares/moonbaby` 已在您手里，先不占别处；S9 前决定推 scoped 还是 `moonbaby`（`package.json` 的 name 由 CI 生成、留成变量）。

---

## 1. 原生重写：确认与理由

崔总问："我还以为就写下绑定呢。确定要做出来爽的东西要原生写吗？"——是的，确认原生重写。**绑定绑不了**是实测结论，不是托词：

| 障碍 | 实测证据（`plan.md` 附录 A） |
| --- | --- |
| MoonBit 不能 `import` npm ESM | `fn f = "lodash" "identity"` 生成的是**全局** `lodash.identity(...)`，不是 `import`（附录 A #10）→ 要绑 `@babylonjs/lite`，必须写一个 JS 入口先把 npm 包挂到 `globalThis`，或者让用户用打包器改写 |
| `extern "js"` 只能内联 lambda 或绑全局 | 同上；没有「模块导入」语法 |
| 用户必然被拖进 npm + bundler | 绑定 = 用户必须 `npm i @babylonjs/lite` + 打包器（或 importmap 手写）→ 与"纯 MoonBit 项目"目标冲突 |
| 类型安全落空 | `#external type` → `any`（附录 A #3）；绑定层只是没有类型检查的 `any` 壳 |
| 跨后端能力归零 | `extern "js"` 不支持 wasm-gc（E4156，附录 A #2）→ 绑定版永久锁死 JS 后端 + 浏览器 |
| 增量价值薄 | 上游自带完整 `index.d.ts`；MoonBit 绑定壳只是一层声明，不值得维护 |

反过来，原生重写有三个「爽」点，且都有证据：

1. **上游心智模型天然适合 MoonBit**：纯数据对象 + 工厂函数（无类继承、无 `scene.render()`）；three.mbt 做 three.js 的类层次翻译那样的大结构体就不需要。
2. **规格书现成**：上游 61 页 Architecture Specification（babylite skill 里的离线快照）+ `index.d.ts` 1,310 个函数 —— 移植时不需要读全部 JS 源码也能动手。
3. **先例可复制**：`moonbit-community/three`（1,201 个 `.mbt` / 341,140 行）证明了这套工程范式（spec 驱动的 gpu 绑定、录制 mock 差分、浏览器像素对照、skill、PORTING 约定）在 MoonBit JS 后端可行。

代价见 §3 分期与 `plan.md` §5、§12：全量 14.4 万行 JS（核心 4 万 / 核心子集 9.2 万）→ 分期，不追全量。

---

## 2. 许可证与伦理：把「搬过来转译」这件事说清楚

### 2.1 硬事实（本轮核查）

| 事实 | 证据 |
| --- | --- |
| 上游 `@babylonjs/lite@1.48.0` 采用 **Apache-2.0** | 上游包 `LICENSE` 为 Apache-2.0 全文（含 §4 Redistribution / §6 Trademarks 等条文） |
| 上游没有逐文件版权头 | `lib/` 下 1,521 个 `.js` 中只有 1 个含 "Copyright"（本地 grep 实测） |
| 上游 `NOTICE.txt` 列的是**第三方** lib | manifold-3d、@recast-navigation/*、text-shaper、navcat、mathcat —— 这些是打包进 npm 包的 vendor（`lib/_chunks/vendor/*`），**不在移植范围** |
| 上游 README 自己写明是 Babylon.js 的衍生物 | "`@babylonjs/lite` is a derivative of Babylon.js (Apache-2.0)" |
| 先例：three.mbt 是 three.js（MIT）的完整重写 | three.mbt 的 `LICENSE` 保留 "Copyright © 2010-2026 three.js authors" 的 MIT 原文；README 明写 "A faithful port of three.js (r187) … It is a rewrite, not bindings"；`PORTING.md` 记录移植约定 |
| Apache-2.0 §4 义务 | ① 给接收者许可副本 ② 改动过的文件带显著声明 ③ 保留版权/专利/商标/归属声明 ④ 若源有 NOTICE，衍生作品须含其归属声明；§6：不授予商标权 |

### 2.2 对应到 moonbaby 的做法（落进 `NOTICE` / `README` / `PORTING.md`）

1. **LICENSE = Apache-2.0 原文**（跟随上游）；在我们自己的代码里不额外加限制。
2. **仓库根 `NOTICE`**：写清 "moonbaby is a MoonBit port derived from @babylonjs/lite v1.48.0 (https://github.com/BabylonJS/Babylon-Lite), Apache-2.0. Modifications: rewritten in MoonBit …"；**不搬运** vendor 第三方（故不需要带上它们的 license 文本）。
3. **每个移植源文件顶部一行**：`// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): <上游路径>` —— 用日志/工具生成，不手抄（对应 §4(b) 的"显著声明修改"）。
4. **README 顶部**：明示 "moonbaby 是第三方非官方 MoonBit 移植；Babylon.js / Babylon Lite 商标归其所有者；本项目与其无隶属关系"。名字 `moonbaby` 不碰 "Babylon" 字样（避免商标混淆，§6）。
5. **"放弃版权"的精确说法**：
   - 上游的版权**不能**放弃——它不属于你，且 Apache-2.0 不允许把衍生作品改成别的许可；
   - 你能做的是：**衍生作品整体继续 Apache-2.0**（"license 跟随上游"），你新增的 MoonBit 代码也以 Apache-2.0 发布（不主张额外权利、不加限制）；
   - 不要写 "public domain / CC0"（Apache 作品的衍生不能由你单方这样做）。
6. **伦理争议的真实位置**（做什么会招批评、做什么不会）：
   - 会招批评的是：不标来源 / 改名装原创 / 搬运上游 README 与 logo / 声称官方 / 用上游商标做项目名。
   - 不构成争议的是：合法合规的移植（开源生态里同类案例普遍——各语言的 port/rewrite 比比皆是；three.mbt 就是先例）。
   - **AI 机械转译的观感**：只要署名、许可、来源、行为对齐证据都摆出来，公开说明是移植/重写即可；再用差分测试证明行为等同上游（不是"看着像"），这是最有说服力的姿态。
7. **API 完全跟随上游**：没有额外的版权障碍（公开 API 参考本就有公开文档；上游自己也有 Porting Guide 供迁移），而且这正是产品价值（能直接迁移 Babylon Lite 知识）。

**结论**：按上面 1–6 做，许可证与伦理层面无争议；真正要盯的是合规细节（NOTICE/声明/不碰商标）。

---

## 3. 阶段划分：S0–S9 十个会话边界

原则：每阶段**出口可运行**（demo + 测试 + 覆盖率 + 清单更新）；**上下文靠文件传递**（`specs/S<k>-*.md` + `docs/parity.md`），不靠聊天；新会话只读 `AGENTS.md`（含必读 `MBTDEV.md`）+ 本阶段 spec + 涉及的包。

| 阶段 | 主题 | 主要交付 | 出口判据（验收） | 量级（MoonBit 行） |
| --- | --- | --- | --- | ---: |
| **S0** | 骨架 + 工具链验证 | 仓库骨架（`moon.work`、`util/`、`demo/`、`docs/`、`skills/`、CI）；`gpu` 最小绑定（`navigator.gpu` 清屏）；无头 Chrome 测试管线；`MBTDEV.md`；三张清单骨架；skill 骨架 | 无头 Chrome 跑出清屏帧；`moon fmt --check` / `check` / `test` / coverage 门全绿 | 3–5k |
| **S1** | math + gpu 全量绑定 | `math`（Vec3/Mat4/Quat/Color/AABB/Ray）；`gpu` 全量 WebGPU 绑定（spec 生成）+ 录制型 mock | math 分支覆盖 100%（wasm-gc 可测）；mock 调用序列差分通过 | 10–15k |
| **S2** | 核心渲染闭环 | `core`（engine/scene/camera/light/transform 层级）+ `frame_graph` 最小 + 管线缓存 | demo 01：纯色 mesh + 轨道相机 | 8–12k |
| **S3** | 几何工厂 + Standard 材质 + 纹理基础 | `mesh` 工厂（sphere/box/ground/torus/plane）；`material/standard`；`texture` 基础 | demo 02：带光照的球 + 地面 | 10–14k |
| **S4** | PBR 核心 + WGSL 组合器 | PBR 最小（baseColor/metallic-roughness/normal/emissive）；多灯 UBO；`shader` 片段组合 | demo 03：PBR 球（多灯，GGX/IBL 简化）；shader 输出与上游逐字节对比 | 12–18k |
| **S5** | 环境 / IBL / 纹理变体 | env/HDR loader、BRDF LUT、天空盒、KTX2/mipmap/sampler | demo 04：环境光 + 天空盒 + 金属球 | 8–12k |
| **S6** | glTF / GLB + thin instances | `loaders`（glTF 2.0 + GLB + 材质转换）、层级、thin instances | demo 05：BoomBox 级 glTF viewer | 10–15k |
| **S7** | 阴影 + picking + 生命周期 | ESM/PCF 阴影、GPU picking、`removeFromScene`/`dispose_*` 全套 | demo 06：带阴影的 glTF；无资源泄漏 | 8–12k |
| **S8** | 动画 | AnimationGroup、skeleton、morph targets | demo 07：带动画的 glTF | 8–12k |
| **S9** | 发布形态 | `facade`（ESM + `.d.ts`）、npm 包、Web Component、skill 发布、`parity.md` 全量、0.1.0 发布 | 外部 MoonBit 项目 `moon add` 可用；Vite 项目 `npm i` 可用；skill 装好可用 | 4–6k |

合计约 **8.5–13 万行 MoonBit**（工具库另计 1–2 万行），**12–16 个会话**；每阶段一个 `specs/S<k>-<slug>.md`，结束时 `record_change` + 更新三张清单。

> 分期对上下文的意义：新会话不需要读上一阶段的聊天记录——读 `AGENTS.md` + `MBTDEV.md` + 本阶段 spec（含"要移植哪些上游文件/哪些接口"）+ `docs/parity.md` 的未完成项即可开工。这也正是崔总"避免单会话爆上下文"的做法。

---

## 4. `MBTDEV.md`：MoonBit 开发规范（已落地）

已写入 `.agents/memory/MBTDEV.md`，并在 `AGENTS.md` 顶部标为**必读**（Memory 索引也登记）。文件刻意做成**可搬运**：整文件复制到下一个 MoonBit 项目即用（项目专属部分单独标注）。要点：

### 4.1 测试（覆盖率往 100% 做）

- **三类测试文件**：`_test.mbt` 黑盒（默认；只测 public，必须 `@pkg.fn`）、`_wbtest.mbt` 白盒（仅私有逻辑）、doc test（`///` 里的 `mbt check` 块，见 §4.2）。
- **快照是默认断言方式**：`debug_inspect`（需 `#derive(Debug)`）/ `json_inspect` + `moon test --update`；更新后必须 `git diff` review。
- **覆盖率 100% 的实操（实测 2026-12-29）**：
  - `moon test --enable-coverage` → `moon coverage report -f summary`（行如 `lib.mbt: 3/4`，**分支覆盖**）；`-f html` 出 `_coverage/index.html`；`-f full_summary`/`cobertura` 可进 CI。
  - 工具**没有** `--fail-under` 阈值参数（实测 help）→ CI 门用一个脚本解析 `summary`/`cobertura` 输出判定 100%。
  - **切后端前先 `moon coverage clean`**（实测：wasm 与 js 的 trace 混在一起时 `coverage report` 报 `error: conflicting trace metadata`）。
  - `#coverage.skip` 只用于确不可达的防御分支，且必须写注释理由。
  - 建议覆盖率只跑一个后端（js：GPU 相关 + 纯逻辑都覆盖）或分开跑分开 clean。
- **覆盖率 100% 的写法**：每个 `pub fn` 至少一个黑盒测试；每个 `if`/`match` 两条边都构造输入；不测 `extern "js"` 薄壳本身（用录制 mock 断言调用参数与顺序）；私有函数通过调用它的 public 行为测。

### 4.2 文档与 `mbt check` 的实践（回答"加在哪"）

- **判据**：
  - `///` 里的 ```` ```mbt check ```` 块：加在**对外入口 / 用法不直观 / 有坑的 API**上（如 `create_engine`、`load_gltf`、`create_pbr_material` + 关键 option、`register_scene` 的前置条件）——每个入口一个最小可运行示例，`moon test` 会跑。
  - **不加**在 getter、一行转发、纯算术小工具上（信息量低、维护成本高）——这些放 `_test.mbt`。
  - 跨步骤的教程/流程图/README → `README.mbt.md` 或 `docs/*.mbt.md` 的 `mbt check` 围栏（可执行 Markdown）。
  - 文档测试是**黑盒**（要写 `@pkg.fn`）、**不继承 `#cfg`**；`moonbit` 围栏不编译、`mbt` 只编译、`mbt nocheck` 不检查。
  - 实测：doc test 会被 `moon test` 默认执行（`moon test --outline` 能看到 doc test 条目）。
- **文档来源即真相**：`///` 注释是 API 文档的唯一来源；`moon doc --serve` 起本地文档站；`pkg.generated.mbti` 是公共 API 契约（不手改，`moon check` 刷新）；文档注释一行说清楚"做什么/什么时候用"，细节放 `docs/`。
- `README.mbt.md` 是真 README（`README.md` 软链到它）；发布用 `moon.mod` 的 `readme` 字段指定。

### 4.3 CI 门（建议清单）

```bash
moon fmt --check
moon check --deny-warn --target js
moon test --target js --deny-warn
moon test --enable-coverage --target js && moon coverage report -f summary   # + 阈值脚本
moon info && git diff --exit-code     # .mbti 契约变更需显式提交（若采用）
moon package --list                    # 发布前看归档内容
```

（`moon fmt --check`、`moon coverage report -f ...`、`--deny-warn`、`moon package --list` 均已实测可用。）

### 4.4 其它已写进 MBTDEV 的条目

- 项目布局（module/package/file 三层；同包共享作用域；`///|` 分块）。
- 清单（`moon.mod` / `moon.pkg` 新 DSL；`extern "js"` 的包要 `supported_targets = "js"`；模块要 `preferred_target = "js"` 才能 `moon package`；`moon.work` 嵌套模块实测可行）。
- 命名与风格（snake_case、`pub(all) struct`、关键字加 `_` 后缀、`moon fmt`、`.mbti` 不手改）。
- 错误处理（`raise` 效果、`suberror`、`try..catch`/`try!`，少用 `Result[T,E]`）。
- FFI 坑（§4 第一轮实测的全部 + `Bytes` vs `FixedArray[Float]` + async 导出是 CPS）。
- 发布到 mooncakes（命名空间锁死账号名、SemVer 2.0.0、0.x、`.moonignore`、`moon login`、`publish --dry-run`）。
- skill 发布（`moonx moonbit-community/skills publish ./dir --version x`；SKILL.md 约束）。

---

## 5. Skill：moonbaby skill 与 babylite skill 的组合

### 5.1 mooncakes skills 机制（本轮查证，2026-12-29）

- 注册表：`https://mooncakes.io/skills`（页面显示 **204 skills**）。
- CLI：`moonx moonbit-community/skills`（模块 `moonbit-community/skills@0.2.0`）；只有 `list` / `download` / `publish` 三个子命令。
  - 发布：`moonx moonbit-community/skills publish ./my-skill --version 1.0.0`（读 `MOON_HOME` 的 `credentials.json`，与 `moon publish` 同一套）；
  - 下载：`moonx moonbit-community/skills download OWNER/NAME@VERSION --extract ./dir`（下载完整目录）；
  - 约束（读 `skills/archive.mbt` 源码）：根必须有 `SKILL.md`；frontmatter 是单个 YAML mapping，`name` 满足 1–64 个 **小写字母/数字/单个连字符** 且首尾不能是连字符，`description` 非空且 ≤1024 字符；`SKILL.md` ≤256 KiB；归档拒符号链接/设备文件。
  - **没有任何依赖/requires 机制**（models 只有 skill 字段，CLI 无依赖子命令）→ "把 babylite 一起装进来"要靠文档 + 脚本，不能靠注册表依赖。

### 5.2 方案

| 物 | 内容 | 发布 |
| --- | --- | --- |
| `skills/moonbaby/` | **精简补充版**：moonbaby 与 babylite 的分工、包导入清单、构建/测试/调试命令、Lite→moonbaby 映射规则、坑清单、三个最小模板（纯 MoonBit app / ESM / Web Component）、指向 `docs/parity.md` 与 `docs/demos.md` | 随 moonbaby 版本发布：`moonx moonbit-community/skills publish ./skills/moonbaby --version <module version>`（name=`moonbaby`） |
| babylite skill | 原样作为**独立 skill** 发布（2.3MB / 78 文件，2026-12-29 统计；不进 moonbaby skill，避免第二份拷贝和 2.3MB 包体） | 从 `andares/babylite` 仓库只读发布：`publish ./skills/babylite --version …`（如需；本机已装可不用发） |
| 组合安装 | `moonbaby` SKILL.md 开头声明「配套 skill：babylite（语义/官方文档快照）；装它」+ 仓库提供 `scripts/install-skills.sh`：两次 `download --extract` 到用户指定目录 | 一行脚本 |

- **为什么不合并**：`one fact, one home` —— babylite skill 的事实属于 babylite 仓库；moonbaby skill 只写 moonbaby 自己的事实（映射与坑）。
- 分工写进 moonbaby SKILL.md：**语义/设计/上游 API 行为查 babylite skill；moonbaby 的签名查 `moon ide doc` / `.mbti`；实现覆盖查 `docs/parity.md`**。

---

## 6. demo 目录

- 放在仓库根 `demo/`（嵌套模块，`moon.work` 成员），每个 demo 一个目录：`demo/NN-name/`。
- 每个 demo 含：`moon.mod`、`moon.pkg`（`foreign_library` + `link: {"js": {"format": "esm"}}` 或 `executable`）、`main.mbt`、`index.html`、`README.md`（截图 + 怎么跑 + 用到哪些 moonbaby 能力）。
- 全部**纯 MoonBit**：页面里没有 npm 依赖；构建产物 `main.js` 直接 `<script type="module">` 引。
- 构建脚本 `tools/build_demo_site.sh`（照 three.mbt 的 `tools/build_site.sh`）：把所有 demo 产物 + `demo/assets/` 拷进 `_site/`；预览 `python3 -m http.server -d _site 8080`（**实测**本机 Chrome/WebGPU 可跑：`--enable-unsafe-webgpu --enable-unsafe-swiftshader`）。
- 资产 `demo/assets/`（模型/环境贴图）：记录来源与许可；优先自制/CC0/小体积 glTF（如 BoomBox、飞行头盔、DamagedHelmet 等 CC-BY 资产需带署名）。
- 与阶段对齐：

| 阶段 | demo | 效果 |
| --- | --- | --- |
| S2 | `demo/01-clear` | 清屏 + 一个纯色 mesh + 轨道相机 |
| S3 | `demo/02-lit-sphere` | Standard 材质球 + 地面 + 半球光/方向光 |
| S4 | `demo/03-pbr-sphere` | PBR 球（多灯 + 渐变/金属度） |
| S5 | `demo/04-environment` | HDR 环境光 + 天空盒 + 反射球 |
| S6 | `demo/05-gltf-viewer` | BoomBox 级 glTF 场景 |
| S7 | `demo/06-shadows` | 带 ESM/PCF 阴影的 glTF |
| S8 | `demo/07-animated-gltf` | 带动画的 glTF（骨架/morph） |
| S9 | `demo/08-embed` | Web Component `<moonbaby-scene>` + npm ESM 嵌入示例 |

`docs/demos.md` 维护清单（§8）。

---

## 7. 基础工具库集群

### 7.1 先查生态：已经有什么（实测 2026-12-29）

| 来源 | 内容 | 可用性 |
| --- | --- | --- |
| `moonbitlang/core`（随工具链，76 包） | `json`、`encoding/*`（ascii/base32/base64/csv/hex/html/pem/percent/utf16/utf8）、`bytes`、`buffer`、`strconv`、`string`、`deque`、`priority_queue`、`hashmap`/`sorted_map`/`set`/`sorted_set`、`bigint`、`math`、`random`、`quickcheck`、`bench`、`test`、`immut` … | 直接依赖（无需 `moon add`，在 `moon.pkg` 显式 import） |
| `moonbitlang/x` 0.5.10 | `codec`、`crypto`、`decimal`、`encoding`、`fs`、`json5`、`jwt`、`num`、`path`、`rational`、`stack`、`sys`、`time`、`unicode`、`uuid`、`bcrypt` | 直接 `moon add moonbitlang/x` |
| `moonbitlang/async` | `io`/`fs`/`http`/`process`/`socket`/`websocket`/`tls` | 需要 IO 时（渲染库核心不必依赖） |
| `moonbitstack/*` | `moonbase`（base 编码 18 包）、`moondate`、`mooncrypt`、`moonnet`、`moonmedia`、`moonmail`、`moonp2p`、`moonrtc`、`moonjrpc`、`moonseal`、`moonconf`、`moonorm`、`mooncred` … | 按需评估（多为协议/编码/安全，和渲染工具重合少） |
| 其它 | `Milky2018/toolkit`、`TheWaWaR/clap`、`Yoorkin/ArgParser`、`mizchi/semver`、`moonbit-community/yaml`、`hustcer/fzip`、`tonyfettes/url` | 按需 |

**es-toolkit 评估**：它是 TypeScript/JS 库 → MoonBit 既不能 `import` npm ESM（实测 `plan.md` 附录 A #10），也不该为了它把库绑回 JS 工具链；且它破坏"纯 MoonBit / 可 wasm-gc 测 / 100% 覆盖"目标。**结论：不引入本体**；可借鉴它的 API 设计（throttle/debounce/cloneDeep/groupBy 等）与边界用例清单。同理 lodash 类（MoonBit 只有 `chensuiyi/fndash` 这种个人小库，不作为高质量依赖）。

### 7.2 自建集群：`util/` 嵌套模块

```text
moonbaby/
├── moon.work              members = [".", "util", "demo/..."]（实测嵌套模块 + 工作区可用）
├── moon.mod               andares/moonbaby（主库）
├── util/                  嵌套模块，独立 moon.mod（工作名 andares/moonkit，名待定）
│   ├── moon.mod
│   ├── bytes/             binary reader/writer（LE/BE）、bitreader、varint/leb128、zigzag
│   ├── half/              f16 ↔ f32 位转换
│   ├── bitset/            位集
│   ├── arenas/            scratch/arena 缓冲、帧内复用
│   ├── small_vec/         小容量内联向量（可选，按需）
│   ├── assert/            浮点近似断言（测试用）
│   ├── testkit/           录制型 mock WebGPU、golden 比对、fixture 读取
│   ├── js/                TypedArray 桥、Promise 桥（extern "js" 薄壳）
│   └── bench/             基准辅助
├── demo/                  各 demo 嵌套模块
├── tools/                 生成与构建脚本（.mbtx / shell）
├── skills/moonbaby/       skill 源
├── docs/                  plan.md / plan-v2.md / parity.md / toolkit.md / demos.md
└── .agents/               框架 memory（含 MBTDEV.md）
```

**规则**（写进 MBTDEV/AGENTS 的变更影响索引）：

1. **先搜索再实现**：先看 `core` / `moonbitlang/x` / `moonbitstack` / `Milky2018/toolkit` 有没有；有就用依赖，没有才在 `util/` 做。
2. **单向依赖**：主库依赖 `util`；`util` **绝不**依赖主库 → 将来"摘出去"只需把 `util/` 目录搬到新仓库、改 `moon.mod` 的 repository/版本即可发布（模块名一开始就独立，免改名）。
3. **高复用**：禁止在多个包内重复实现同一工具函数；新工具必须先进 `util/`。
4. **质量门槛**：`util` 每个包 100% 分支覆盖 + 公共 API doc test + `docs/toolkit.md` 登记。
5. **重构自由**：`util` 内部 API 可随用随改（0.x 阶段），但每次破坏性重命名要同步所有调用处并跑全量测试。

---

## 8. 三张清单（可维护、可自动核对）

| 清单 | 路径 | 要回答的问题 | 生成方式 |
| --- | --- | --- | --- |
| 接口覆盖清单 | `docs/parity.md` | 上游 1,310 个导出函数/类型里，哪些已实现（ported/partial/skipped/deferred）、对应哪个 moonbaby 模块与函数、测试在哪 | `tools/parity.mbtx`：读上游 `index.d.ts` 的 export 清单 × moonbaby 的 `pkg.generated.mbti` → 表格；CI 检查 `git diff --exit-code` |
| 基础工具库清单 | `docs/toolkit.md` | `util/` 每个包有什么；哪些是自建、哪些依赖了 core/x/moonbitstack；被谁用；评估过但不引入的（es-toolkit 等） | 手工维护 + 覆盖率链接；CI 检查 `util/` 的包是否都在表里 |
| demo 清单 | `docs/demos.md` | 每个 demo：名字、阶段、用到的 moonbaby 能力、截图、运行命令 | 手工维护 + CI 检查 `demo/*` 是否都登记 |

三张表都从 `README.mbt.md` 与 `AGENTS.md` 的索引可达到；`docs/parity.md` 的每行带状态枚举（`ported` / `partial` / `skipped` / `deferred:S<N>`），S 阶段结束时必须把对应条目状态推进。

---

## 9. npm 包名计划

- `@andares/moonbaby` 已由崔总持有 → 不需要占位；
- `moonbaby`（unscoped）：本机 `npm view` 在当前 npm 配置下返回 404（连已知存在的 `@andares/moonbaby` 也 404）→ **不能据此判断**，到 S9 前人工查一下再定；
- 计划：S9 的 `facade` 打包脚本把 `name` 抽成变量；建议先发 `@andares/moonbaby`（可预发布、避免抢注），API 稳定后再决定是否改发 unscoped `moonbaby`（npm 上重命名需要新包名 + 旧包 deprecate，不是技术问题）。

---

## 10. 仍待拍板（本轮新增）

1. 确认 **10 阶段 S0–S9** 与其顺序（§3）。
2. `util/` 模块命名：`andares/moonkit`？别的？（§7.2）
3. S0 是否立即开工。
4. （第一轮 §13 的 5 项里，本轮已默认采纳：路线 B 已确认；API 镜像+snake_case；npm/Web Component 进 S9。）

---

## 附录 · 本轮实测记录（2026-12-29）

| # | 命令/检查 | 结果 |
| --- | --- | --- |
| 1 | `moon test --enable-coverage` + `moon coverage report -f summary` | `lib.mbt: 3/4` → `Total: 3/4`（分支覆盖） |
| 2 | 同一模块先 wasm 后 js 跑覆盖率再 report | `error: conflicting trace metadata for file id '<pkg>$lib'`；`moon coverage clean` 后单独 js 跑正常（`Total: 1/1`） |
| 3 | `moon coverage report --help` | 无 `--fail-under`/阈值选项；格式含 summary/full_summary/html/cobertura/coveralls |
| 4 | `///` 里的 ```` ```mbt check ```` 块 + `moon test --outline` | `lib.mbt:6 index=0` 作为 doc test 被列出并被 `moon test` 执行 |
| 5 | `moon fmt --check` / `--help` | 存在 `--check` |
| 6 | `moon.work` members=[".","util"] + 嵌套 `util/moon.mod` 依赖根模块 | `moon check` / `moon test` 通过（`moon tree` 显示 workspace member） |
| 7 | mooncakes.io/skills 页面 | 204 skills；每个标 `from "<owner>/<name>"` |
| 8 | `moonbit-community/skills` 0.2.0 源码 `skills/models.mbt`、`archive.mbt`、docs/SKILL.md | 子命令 list/download/publish；无依赖字段；SKILL.md 根必须有 name/description；name 1–64 小写字母数字单连字符；description ≤1024；SKILL.md ≤256KiB |
| 9 | babylite skill 大小 | `skills/babylite` 2.3 MB / 78 文件；`skills/moonbit` 232 KB |
| 10 | 上游 `LICENSE` / `NOTICE.txt` / `README.md` | Apache-2.0；NOTICE 列 5 个第三方 vendor；README 写明 derivative of Babylon.js；`lib/` 1521 个 JS 中 1 个含 "Copyright" |
| 11 | three.mbt `LICENSE`/`README.md`/`PORTING.md` | LICENSE = MIT（保留 "Copyright © 2010-2026 three.js authors"）；README 写明 "faithful port … rewrite, not bindings" |
| 12 | `moon search` 基础库 | core 76 包；moonbitlang/x 0.5.10（16 包）；moonbitstack/* 多库；es-toolkit 无 MoonBit 版本；lodash 类仅 `chensuiyi/fndash`（个人小库） |
| 13 | `npm view moonbaby` / `@andares/moonbaby` | 均 404（本机 npm 配置下已知存在的包也 404 → 不作为可得性证据） |

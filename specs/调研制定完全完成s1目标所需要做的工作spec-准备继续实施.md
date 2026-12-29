# SPEC: 完全完成 S1 — 生成式 WebGPU 绑定与签名级验收

> 状态：已实现并通过验收（2026-12-30；证据见 `.agents/implementations/` 收口 change record 与本文件 Verification 实跑）。本 spec 是 `specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（下称“S1 主 spec”）的收口执行单元；不替代 S1 主 spec，只有全部验收完成后才把 S1 标为完成。

## Context

S1 的 math、纯 `gpu` 契约、`gpu/js`、`gpu/mock`、`demo/00-smoke` 与 CI 已落地。当前基线提交 `9b95480` 上，`tools/ci.sh` 全绿：js 48/48、纯包 wasm-gc 32/32、所有库包 100% 分支覆盖、Chrome 冒烟输出 `MOONBABY_SMOKE_OK 51,102,153,255`。

绿色 CI 尚不能证明 S1 完整。S1 主 spec 要求从固定 WebGPU 类型来源生成实际类型、描述符与调用壳，但当前 `tools/gen_gpu_binding.mjs` 只产出 33 个枚举、25 个 feature 和 105 个接口的名称级 schema；`moonbaby/gpu/js/backend.mbt` 与 `convert.mbt` 仍是手写调用和描述符转换。

当前 `tools/check_webgpu_surface.mjs` 也只比较接口、方法、字段是否存在，不比较参数类型、可选性、重载、可空集合元素与返回语义。复审已确认它漏过 `setBindGroup` 和 `setImmediates` 的签名缺口；继续在手写绑定旁边增加名称检查不能闭合 S1。

上一轮范围外备注也必须在本单元处理：`copyBufferToBuffer.size` 的 optional、`CommandEncoder.finish` 的可选描述符、`GPUProgrammableStage.entryPoint` 的 optional，以及可空 color attachments / color formats / vertex buffer layouts。它们是完整 WebGPU 语义的一部分，不再留到后续阶段。

## Goal

S1 最终验收时，固定版本 `@webgpu/types@0.1.74` 的公开 GPU 方法、重载、描述符和对象属性都有真实生成的 JS 描述符转换器或调用壳，或有明确登记的 Promise / 设备事件 / 浏览器入口语义适配；手写纯 MoonBit 契约与生成绑定之间有签名级、可失败、可复现的自动校验。所有已知 optional / nullable / 重载语义可表达，JS 与 mock 行为一致，原有浏览器冒烟和全部 CI 门保持绿色，不再存在“只生成元数据却宣称全量绑定”的偏差。

## Scope

### In

- 用固定来源的 TypeScript compiler API 解析 pinned `@webgpu/types@0.1.74`，建立包含继承、参数、返回类型、重载、optional、nullable、Iterable、Record、Promise 和 union 的规范化模型。
- 在 `moonbaby/gpu/js` 生成真实描述符转换器、逐重载 JS 调用壳和完整签名 schema；保留现有枚举/feature 生成，所有生成物带完整 provenance 且不得手改。
- 把现有 JS 后端切到生成调用壳与生成描述符转换器；资源表、owner 清理、error scope、Promise/同步异常桥、设备生命周期、事件监听和 navigator/canvas 入口继续手写。
- 保留公开 `moonbaby/gpu` 纯契约为手写语义层，但补齐签名审计发现的全部语义缺口；同步修改 `GpuBackend`、JS 后端、mock、demo 与测试。
- 把 `tools/check_webgpu_surface.mjs` 升级为签名级门，读取公开 `.mbti` 与规范化模型，显式处理等价规范化、默认值展开和语义适配，未登记差异一律失败。
- 为解析器、生成器、映射规则、生成调用与描述符形状增加负向和正向测试；保持所有库包 100% 分支覆盖。
- 将 TypeScript 解析器获取、生成器测试、全量生成物复现和签名门接入 `tools/ci.sh`。
- 收口 `specs/PLAN.md`、S1 主 spec 状态、AGENTS、README 英中、skill、`ARCHITECTURE.md`、`FINISHED.md` 与 change record；只有验收完成后才将 S1 移回已完成工作。

### Out

- 不生成公开 `moonbaby/gpu` 描述符；公开契约的封闭资源枚举、扁平化、默认值、生命周期和错误约定仍是手写语义层。
- 不升级 `@webgpu/types`，不追踪浮动 WebGPU 草案，不引入新的 WebGPU feature 目标。
- 不新增 npm 运行时依赖，不新增 `package.json`、`node_modules` 或 pnpm 安装步骤；TypeScript 仅作为固定 tarball 的开发期解析器。
- 不新增真实渲染 demo，不改变 `demo/00-smoke` 的页面与 DOM 契约，不提前实现 S2 的 core/scene/camera/mesh/material。
- 不实现 native 后端，不引入 wgpu-native/Dawn/C stub，不做 shader 转译或跨后端像素差分。
- 不重写已完成的 math，不因 GPU 改动放宽 math 测试、parity 或覆盖率门。

## Decisions

- **D1（崔总，本 spec 问答）**：采用“JS 绑定全生成”。生成完整签名 schema、JS 描述符转换器和带真实参数/重载的 JS 调用壳；公开纯 MoonBit 契约保持手写语义层。
- **D2（崔总，本 spec 问答）**：解析器使用 TypeScript compiler API，不继续扩展正则声明解析器。
- **D3**：TypeScript 固定为 `5.9.3`，tarball 为 `https://registry.npmjs.org/typescript/-/typescript-5.9.3.tgz`，sha256 为 `10e108c9cf7d5f2879053dff18515fb405abf2ccef63eaaf017d9c571687a1d3`。沿用 `.repos/` 缓存与 hash 校验，不增加包管理器步骤。
- **D4**：WebGPU 来源继续固定为 `@webgpu/types@0.1.74` 和现有 sha256；解析器版本与 WebGPU 来源版本都写入生成物 provenance。
- **D5**：每个 WebGPU overload 生成独立 raw 调用壳，不以“同名方法存在”代替重载覆盖。同步调用统一经过现有异常捕获桥，Promise 仍由手写适配层转成契约回调。
- **D6**：公开契约允许语义等价规范化，但必须在共享映射表中登记。未登记的 union、optional、nullable、返回类型或集合差异都是生成/检查错误。
- **D7**：本单元修正所有已知契约签名差异，包括上一轮因范围限制未修改的既有差异；`gpu` 是内部契约，可以做必要签名迁移，但必须同步所有调用方与测试。
- **D8**：S1 的运行时验证仍是现有 `demo/00-smoke`、JS fake WebGPU 集成测试和纯 mock 测试；不借生成器工作扩张到 S2 demo。

## Approach

### 1. 建立可信的签名模型

新增共享解析模块，用 TypeScript `createSourceFile` 读取声明 AST。解析所有 GPU interface 的声明合并与 heritage，保留每个方法 overload 的参数顺序、参数名、optional、类型节点和返回类型；字段保留 readonly、optional 与完整 union。

解析类型别名时保留原始形状并解析引用：字符串字面量 union 用于枚举，`Iterable` / `ReadonlyArray` / `Array` 归一为集合模型，`Record` 保留键值类型，`Promise` 保留内部返回类型，`null` 与 `undefined` 分开记录后再按契约规则归一。

解析器采用 fail-closed：遇到未支持的声明节点、类型运算符、未映射别名或 heritage，直接报错并给出 GPU 符号位置。不得用 `any`、空字符串或跳过成员让生成继续。

### 2. 用一份映射表约束生成器与检查器

抽取共享映射模块，承载现有 handle / descriptor 对应关系，并补充标量宽度、数组、句柄、枚举、flags、nullable 元素、异步返回、字段别名与自定义转换入口。生成器和 `check_webgpu_surface` 必须 import 同一份映射，禁止两份规则各自漂移。

每个 schema 成员必须被分类为 `generate`、`custom-adapter`、`canonicalize` 或 `exclude`。`custom-adapter` 只用于资源表、Promise、设备事件等真正语义适配；`canonicalize` 记录等价关系；`exclude` 必须给出具体理由，不能再出现无解释的整批忽略。

允许的规范化包括：字典/iterable 的颜色、尺寸、原点统一为现有结构；直接 `GPUBuffer` / `GPUTexture` 简写统一为显式 `BufferBinding` / `TextureView`；`Iterable<T>` 统一为 `Array[T]`；`null` 与 `undefined` 集合元素统一为 `None`；省略与 `"auto"` pipeline layout 在语义等价时统一为 `None`。

非可选的 MoonBit 默认字段必须能证明与 WebGPU 默认值一致，例如 sampler filter、texture view aspect、multisample、step mode。映射表记录默认值和测试证据；没有通用默认值的 optional（如 `entryPoint`）不得用空字符串代替。

### 3. 生成真实 JS 绑定

`generated_webgpu_schema.mbt` 从名称列表升级为完整签名模型，至少能读出 interface、heritage、方法、overload 序号、参数、optional、返回类型、字段类型与 nullable 信息。它既用于人工审计，也用于生成器测试。

`generated_webgpu_descriptors.mbt` 为映射表标记 `generate` 的描述符生成实际 MoonBit → JS 转换函数。普通标量、enum、handle、数组和 optional 字段由生成器直接输出；封闭资源枚举、扁平 programmable stage 等只把自定义字段委托给明确命名的手写 helper，不允许整个描述符仍以手写函数替代生成物。

`generated_webgpu_calls.mbt` 为每个方法和 overload 生成实际 raw 函数，接收明确数量的参数并调用对应 WebGPU 方法；对象属性生成 property raw shell。可选参数保留正确 arity 和 undefined 传递，五参数 `setBindGroup` 等 overload 不与三参数形式混为一个未区分 shell。

生成函数保持薄且尽量无分支，共用现有 object/setter/invoker helper。所有生成文件由 `moon fmt` 规范化，生成器重跑必须字节稳定。

### 4. 将手写后端切到生成物

JS 后端新增统一的 raw-result 接收点，在生成调用返回后读取 pending synchronous error，再走现有 error scope / uncaptured / `on_error` 路由。生成 raw shell 不自行实现第二套错误语义。

所有映射为普通 WebGPU 方法的 backend 路径改用生成调用壳，普通描述符改用生成转换器。手写代码只保留 lookup/register/owner、错误与生命周期、事件、入口及映射表明确允许的 custom helper，不保留平行的手写方法分发表。

设备 owner 清理、surface 当前纹理、error scope filter 和 uncaptured listener 的现有回归测试必须继续通过；本次重构不得以“生成”之名弱化这些语义。

### 5. 补齐契约的真实语义缺口

`CommandEncoder.copy_buffer_to_buffer` 的 region 形式把 `size` 改为可选，省略时传递 undefined；三参数 shorthand 通过 source/destination offset 均为 0 的 region 形式规范化，不再要求额外公开重复函数。

新增纯 `CommandBufferDescriptor`，`CommandEncoder.finish` 与 backend trait 接受可选描述符，JS 转换 label，mock 记录 default / explicit 两种形式。

`VertexState`、`FragmentState`、`ComputePipelineDescriptor` 的 `entry_point` 改为 `String?`，省略时不输出 `entryPoint`；`ShaderModuleCompilationHint.entry_point` 按上游继续保持必填。

`RenderPassDescriptor.color_attachments` 改为 `Array[RenderPassColorAttachment?]`，`RenderBundleEncoderDescriptor.color_formats` 改为 `Array[TextureFormat?]`，`VertexState.buffers` 改为 `Array[VertexBufferLayout?]`；空数组表示省略集合，元素 `None` 必须输出 JS `null`，不得过滤后改变槽位。

depth/stencil attachment 的 clear value 与 load/store op 按 WebGPU optional 表达，read-only depth/stencil 可以省略相应操作，不再被迫输出无意义操作。已有显式操作调用迁移为 `Some`，并增加 read-only 省略测试。

上述清单是最低要求，不是签名审计的上限。M1 模型或 M3 新门发现的其它差异必须在同一单元内修复或加入有证据的规范化规则，不得另留 deferred 清单。

### 6. 让测试验证形状，而不是只让覆盖率变绿

生成器使用 Node 内置 `node:test` 和小型声明 fixture，覆盖多行 union、声明合并、heritage、两个 `copyBufferToBuffer` overload、optional 参数、Promise、Record、Iterable、nullable 集合元素和未知节点失败。

签名门直接读取 `pkg.generated.mbti` 的公开函数类型和 struct 字段类型；检查参数数量、顺序对应的类型、optional、集合元素和返回类别。自定义 callback / Promise 形状由映射规则描述，不能靠方法名后缀模糊匹配。

JS fake 继续断言实际 descriptor 与调用参数：区分 omitted / undefined / null / 0 / 空字符串，验证 overload 的参数个数、nullable 槽位、五参数 `setBindGroup` 的 `Uint32Array`，以及 optional entry point / copy size / finish descriptor。

mock 同步新 trait 与描述符，日志记录 optional 和 nullable 参数。黑盒契约测试、JS 集成测试与 wasm-gc mock 测试都要覆盖省略和显式值；新增分支保持 100%，不以批量 `#coverage.skip` 规避生成代码测试。

## Data & contracts

规范化模型至少包含以下数据；具体 MoonBit 字段命名可调整，但信息不得丢失：

```text
WebgpuModel {
  source_version, parser_version,
  aliases: Alias { name, kind, type_expr },
  interfaces: Interface {
    name, heritage[],
    methods: Method {
      name, overloads: Overload {
        ordinal, params: Param { name, type_expr, optional },
        return_type
      }
    },
    fields: Field { name, type_expr, optional, readonly }
  }
}
```

映射规则至少包含以下信息：

```text
ContractRule {
  webgpu_symbol, classification,
  moonbaby_symbol?, type_mapping?, default_expansion?,
  canonicalization?, custom_helper?, test_evidence?, reason
}
```

生成器对未映射模型节点失败；检查器对“生成器认识但公开契约没有对应规则”的节点也失败。规则表不能只记录名字，必须能决定参数与字段如何映射。

生成物与手写边界固定如下：

| 生成物 | 内容 | 不允许的内容 |
| --- | --- | --- |
| `moonbaby/gpu/generated_webgpu_enums.mbt` | 封闭 enum、字符串往返、feature bits | 手写追加枚举 |
| `moonbaby/gpu/js/generated_webgpu_schema.mbt` | 完整签名模型与 provenance | 只有名称列表的伪完整 schema |
| `moonbaby/gpu/js/generated_webgpu_descriptors.mbt` | 实际 descriptor → JS 转换函数 | 资源表、设备生命周期、第二套错误桥 |
| `moonbaby/gpu/js/generated_webgpu_calls.mbt` | 实际逐 overload 方法与 property raw shell | error scope 栈、Promise 业务语义、owner 清理 |

公开 `gpu` 契约继续只含纯 MoonBit 类型；生成描述符/调用壳只允许存在于 js-only 的 `gpu/js`，`tools/check_pure_layers.sh` 的约束不变。

## Files

| 文件 | 职责 |
| --- | --- |
| `tools/fetch_typescript.sh` | 固定 TypeScript 5.9.3 tarball 下载、sha256 校验与 `.repos/` 缓存 |
| `tools/fetch_webgpu_types.sh` | 保持 pinned WebGPU 来源获取；注释改为完整绑定来源 |
| `tools/webgpu_schema.mjs` | TypeScript AST 解析、规范化模型、fail-closed 类型解析 |
| `tools/webgpu_contract_map.mjs` | 生成器与检查器共享的契约映射、默认值、规范化与 custom 规则 |
| `tools/gen_gpu_binding.mjs` | 生成 enum、完整 schema、真实 descriptors 与逐 overload calls |
| `tools/webgpu_codegen.mjs` | 完整 schema / 描述符转换器 / 逐 overload 调用壳的代码生成模块 |
| `tools/mbti.mjs` | `pkg.generated.mbti` 公开签名解析器（供签名级完整性门使用） |
| `tools/webgpu_generator_test.mjs` | AST、映射、生成快照/片段和负向 fixture 测试 |
| `tools/check_webgpu_surface.mjs` | 基于模型与 `.mbti` 的公开契约签名级门 |
| `tools/ci.sh` | 串入解析器获取、生成器测试、全生成物复现和签名门 |
| `moonbaby/gpu/descriptors.mbt` | 手写公开语义描述符；补 optional、nullable 与 CommandBufferDescriptor |
| `moonbaby/gpu/handles.mbt`、`handles_extra.mbt` | 手写公开句柄语义与迁移后的可选参数 |
| `moonbaby/gpu/backend.mbt` | 后端 trait 签名同步；仍不引用 JS 类型 |
| `moonbaby/gpu/js/generated_webgpu_*.mbt` | 提交的真实生成绑定，带双来源 provenance，禁止手改 |
| `moonbaby/gpu/js/backend.mbt` | 调用生成 raw shell，保留 owner/error/lifetime/event/entry 适配 |
| `moonbaby/gpu/js/convert.mbt`、`state.mbt`、`js_ffi.mbt` | 只保留生成物需要的共享 helper 与 custom 转换，不保留平行全量表 |
| `moonbaby/gpu/mock/mock.mbt` | 新 trait、optional/nullable 日志与状态语义 |
| `moonbaby/gpu/*_test.mbt`、`gpu/js/*_test.mbt`、`gpu/mock/*_test.mbt` | 公开签名、精确 JS 形状、mock/wasm-gc 与 100% 覆盖回归 |
| `demo/00-smoke/main/main.mbt` | 仅在描述符签名变化时迁移，保持 DOM 契约不变 |
| `specs/PLAN.md`、S1 主 spec、`AGENTS.md` | 记录本单元指针；最终验收后才标 S1 完成 |
| `moonbaby/README.mbt.md`、`README.zh-CN.md`、`skills/moonbaby/SKILL.md` | 同步真实生成边界、开发命令与当前状态 |
| `.agents/memory/ARCHITECTURE.md`、`FINISHED.md`、`.agents/implementations/` | 决策、完成状态与验证证据；change record 首行带分钟级时间 |

## Milestones

### M1 签名模型与共享映射

实现 TypeScript 获取、AST 解析、规范化模型、共享映射模块与 Node fixture 测试；现有 enum/schema 生成可暂时保留，旧后端行为不变。

验收：解析 pinned 105 个 interface，完整识别 `copyBufferToBuffer` 两个 overload、`setBindGroup` 两个 overload、optional / nullable / Promise / Record / Iterable；未知节点有失败测试；现有 CI 不回归。

### M2 公开契约语义补齐

修正已知 optional / nullable / descriptor 差异及 M1 发现的所有其它非等价差异，同步 trait、现有手写 JS 转换、mock、demo 和测试。此里程碑允许公开内部 GPU API 改动，但不改变运行时架构。

验收：省略 copy size、finish label、entry point、read-only depth/stencil、nullable 槽位均有精确测试；js、wasm-gc、覆盖率和 smoke 全绿；不存在写死的“已知差异但不处理”列表。

### M3 真实生成绑定接入

生成完整 schema、descriptors 和逐 overload calls，把现有后端普通路径切到生成物；启用 `.mbti` 签名级检查，删除被生成物替代的手写重复表。

验收：生成物包含可编译且被后端调用的真实函数；重跑生成无 diff；名称/参数/字段/返回签名门通过；M2 的全部运行时回归与 100% 覆盖保持。

### M4 S1 最终验收与文档收口

将新获取、测试和门完整接入 CI，核对生成/手写边界与 allowlist，更新文档、记忆和 change record，做本地提交。

验收：干净检出运行 `tools/ci.sh` 全绿；人工检查确认不是元数据伪生成、没有未解释排除、没有 S2/native 混入；只有此时把 S1 标为完成并写入 FINISHED。

## Verification

```bash
# 生成器与解析器自身
node --test tools/webgpu_generator_test.mjs
tools/fetch_webgpu_types.sh
tools/fetch_typescript.sh
node tools/gen_gpu_binding.mjs
git diff --exit-code -- \
  moonbaby/gpu/generated_webgpu_enums.mbt \
  moonbaby/gpu/js/generated_webgpu_schema.mbt \
  moonbaby/gpu/js/generated_webgpu_descriptors.mbt \
  moonbaby/gpu/js/generated_webgpu_calls.mbt

# 公开契约与完整签名门（CI 中先运行 moon check 刷新 mbti）
moon check --deny-warn --target js
node tools/check_webgpu_surface.mjs

# 既有全部验收
tools/ci.sh
tools/smoke_chrome.sh
```

人工验收必须逐项确认：

- 生成 descriptors/calls 是真实函数且 backend 有调用点，不是只增加 schema 信息或生成未被使用的代码。
- 每个 overload 的 arity、optional 和集合 nullable 槽位正确；copy shorthand 的规范化有测试。
- 所有 custom / canonicalize / exclude 规则都有理由；没有未知类型、静默 `any` 或无解释的整批忽略。
- `moonbaby/gpu/pkg.generated.mbti` 无 JS/DOM 类型，纯层 wasm-gc 可测，`gpu/js` 仍是唯一 GPU JS 边界包。
- 现有 error scope filter、uncaptured listener、device owner、surface 当前纹理回归全部保留。
- 所有库包 100% 分支覆盖，无新增批量 coverage skip；冒烟输出仍为 `MOONBABY_SMOKE_OK 51,102,153,255`。
- 文档不再把“名称级 surface 门”描述成完整签名证明，S1 完成状态与证据一致。

## Risks

- **声明类型到 MoonBit 的映射复杂，容易生成“看起来完整”的错误签名。** 缓解：TypeScript AST + fail-closed 模型；共享规则表；对 overload、optional、nullable、Promise 和 Record 做正负 fixture；未映射节点阻止生成与 CI。
- **切换生成物会同时触碰约两千行 JS backend 与大量描述符测试，容易产生行为回归。** 缓解：M2 先完成公开语义并固定精确测试，M3 只做生成接入；保留现有错误/生命周期回归，每个里程碑跑完整 CI 与 smoke。
- **生成 optional 转换可能扩大分支面，诱发用 skip 降低 100% 覆盖要求。** 缓解：生成薄函数并复用 helper，测试成对覆盖 None/Some 与 nullable 槽位；覆盖率门不降低，只有逐条有理由且确实不可达的既有规则才允许保留。

## Open questions

无。崔总已确认 JS 绑定全生成、公开纯契约保留手写，以及固定 TypeScript compiler API 解析方案。

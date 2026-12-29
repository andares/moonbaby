# 2026-12-30T00:18+08:00 — S1 收口：TypeScript AST 生成式 WebGPU 绑定与 .mbti 签名级验收

按批准 spec `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md` 完整实施 S1 收口：

- **TypeScript AST 解析与模型（M1）**：新增 `tools/fetch_typescript.sh`（固定 TypeScript `5.9.3` tarball，sha256 `10e108c9…81d3` 校验，缓存 `.repos/typescript`，无 `package.json`/`node_modules`/`npm install`）与 `tools/webgpu_schema.mjs`（`createSourceFile` AST 解析，fail-closed 带行列号报错）。模型覆盖声明合并（`GPUDevice` 两段声明合并）、heritage 展平（含 `Required<Omit<…>>`、mixin 继承与外部 DOM 基类显式记录）、每个方法 overload 的参数顺序/optional/返回类型、字段 optional/nullable/readonly、字符串字面量 union、`Iterable`/`ReadonlyArray`/`Array` 集合归一、`Record`/`Promise`/`ReadonlySet`/回调类型。修正旧正则 `GPU\\w+` 漏掉根接口 `GPU` 的缺陷（旧为 105 个，新为 106 个唯一接口）。保留字符串 union 源码顺序，feature 位常量与 33 个枚举输出与原版字节一致。
- **共享映射（M1）**：新增 `tools/webgpu_contract_map.mjs`，生成器与签名门共用：33 个枚举映射、5 组 flags、23 个 handle 接口、54 个描述符/数据 struct、标量 typedef/引用别名、optional 字段的 WebGPU 默认值规则（含默认值与测试证据）、字段扁平化/别名/类型规范化、callback/Promise `custom-adapter` 参数与返回签名、重载折叠规则。所有 106 个接口必须显式分类，未分类接口直接失败。
- **契约语义补齐（M2）**：
  - `CommandEncoder.copy_buffer_to_buffer` 的 `size` 改为可选（None 传 undefined）；offset 均为 0 时后端调用 3 参数 shorthand overload，非零 offset 调 5 参数 region overload。
  - 新增纯 `CommandBufferDescriptor`（label），`CommandEncoder.finish(descriptor?)` 与 trait 同步支持 label。
  - `VertexState`/`FragmentState`/`ComputePipelineDescriptor` 的 `entry_point` 改为 `String?`（None 时省略 `entryPoint` key，绝不写空字符串）。
  - nullable 集合槽位：`color_attachments : Array[RenderPassColorAttachment?]`、`color_formats : Array[TextureFormat?]`、`VertexState.buffers : Array[VertexBufferLayout?]`、`PipelineLayoutDescriptor.bind_group_layouts : Array[BindGroupLayout?]`（映射审计新发现的空 bind group 槽位），`None` 元素输出 JS `null` 且不改变槽位。
  - `RenderPassDepthStencilAttachment` 的 depth/stencil clear value 与 load/store op 改为 Option，read-only 时可省略；`set_vertex_buffer` 的 `buffer` 改为 `Buffer?`（映射审计发现 `GPUBuffer | null` 可解绑槽位），None 传 JS `null`。同步更新 trait、JS 转换、mock 日志、demo 和测试。
- **真实生成绑定接入（M3）**：
  - 新增 `tools/webgpu_codegen.mjs`；`tools/gen_gpu_binding.mjs` 产出 4 个带双来源 provenance 的生成文件：`generated_webgpu_enums.mbt`、`generated_webgpu_schema.mbt`（完整签名模型：`heritage`/`overloads`/`params`/`optional`/`nullable`/`return_type`/`fields`/`is_readonly` 及 source/parser 版本）、`generated_webgpu_descriptors.mbt`（53 个真实描述符转换函数）、`generated_webgpu_calls.mbt`（111 个逐 overload 方法调用壳与属性 getter 壳，五参数 `setBindGroup` 用真正 `Uint32Array`）。
  - `gpu/js` 后端全部普通同步方法/属性切到生成调用壳与生成描述符；手写代码只保留资源表与 owner 清理、error scope/lost/uncaptured、Promise 桥（`requestAdapter`/`requestDevice`/`mapAsync`/async pipeline/`onSubmittedWorkDone`/`getCompilationInfo`/`popErrorScope`）、事件监听生命周期、`getMappedRange` Bytes 拷贝、`Surface::get_configuration` DTO 转换与 navigator/canvas 入口。`convert.mbt` 收敛为 5 个字段级小 helper（enum 资源 match、constants、queue/toneMapping 小包装）。删除全部被生成物替代的手写描述符与调用参数表。
- **签名级完整性门**：新增 `tools/mbti.mjs` 解析 `pkg.generated.mbti`；重写 `tools/check_webgpu_surface.mjs`，基于 AST 模型与共享映射逐项核对公开 handle 方法（参数个数/顺序/optional/命名标签/返回类型）、属性访问器、描述符 struct 字段类型、闭合枚举变体与 payload、flag 常量类型与正值、106 接口无遗漏分类；同时验证所有生成 descriptors/calls 均可从手写 `backend.mbt`/`convert.mbt` 可达（非死代码）、手写文件无同名平行转换函数、后端无绕过生成壳的直接方法调用。
- **测试与 CI**：新增 `tools/webgpu_generator_test.mjs`（Node `node:test` 8 个测试：AST 多行 union/合并/Omit/重载、fail-closed 负向语法、 pinned 模型不变量、共享映射全量推导、未分类接口失败、`.mbti` 解析、生成器确定性与重载切片、签名门 8 类篡改负向用例）。`tools/ci.sh` 接入 `fetch_typescript.sh`、生成器测试、4 个生成文件 `git diff --exit-code` 和签名级门。

验证证据：两次连续生成 SHA 完全一致；`node --test tools/webgpu_generator_test.mjs` 8/8；`node tools/check_webgpu_surface.mjs` OK；`tools/smoke_chrome.sh` 输出 `MOONBABY_SMOKE_OK 51,102,153,255`。提交后干净工作树完整 `tools/ci.sh` 实跑结果记录于 git 提交后验证。文档 `specs/PLAN.md`、S1 主 spec、AGENTS、README 英中、skill、`ARCHITECTURE.md`、`FINISHED.md` 均已同步 S1 完成状态。

# 上游差异登记（唯一登记处）

> 任何与上游 `@babylonjs/lite@1.48.0` 在**公开 API 形状**或**调用逻辑**（调用顺序、前置条件、副作用、资源生命周期、错误行为）上明显不一致的地方，实现前必须先在这里登记一行。
> 本文件是唯一登记处（`AGENTS.md` 硬规则 11）。`docs/parity.md` 的 `partial` 状态与 DIV 编号由本表驱动：`tools/parity.mbtx` 解析下表并做 fail-closed 校验（ID 重复或格式错、必填列空、上游符号不存在或种类不符、moonbaby 符号不存在、差异类型不在枚举内 → 生成失败、CI 红）。
> 只登记**有意识的差异或取舍**；「尚未实现」由 `docs/parity.md` 的 `deferred` 覆盖，不必逐个登记。内部文件与包组织、内部实现细节不登记（`PORTING.md`）。

## 规则

- 列固定、顺序固定，一行一条；`ID` 形如 `DIV-\d{3}`，唯一、稳定、不复用。
- 一行只写一个上游符号与一个 moonbaby 符号；同一上游符号可以有多行（不同差异）。
- `上游符号` 必须是 pinned `index.d.ts` 里的导出符号，`种类` 必须与上游声明一致（function / interface / type / const / enum / class / let）；不绑定具体符号的全局约定写 `*`（此时 `种类` / 包 / 符号列写 `—`）。
- `moonbaby 符号` 必须能在被扫描包的 `pkg.generated.mbti` 里找到；延后实现写 `—`。
- `差异类型` ∈ `签名` / `返回语义` / `字段子集` / `类型映射` / `新增入口` / `调用逻辑` / `生命周期` / `错误行为` / `延后实现`。
- `计划追平` 写阶段号，或「不追平」加理由；`证据` 写测试文件、`PORTING.md` 或 change record。

## 表

| ID | 上游符号 | 种类 | moonbaby 包 | moonbaby 符号 | 差异类型 | 差异内容 | 原因 | 计划追平 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DIV-001 | Mat4 | interface | andares/moonbaby/math | Mat4 | 类型映射 | 上游是只读 array-like interface（`length: 16` + 数字索引，调用方传 `Float32Array` / `Float64Array`）；moonbaby 是 `FixedArray[Double]`（可写、元素为 Double） | MoonBit 纯层值类型；f32 精度在 GPU 上传时处理 | 不追平（长期映射） | moonbaby/math/math_test.mbt |
| DIV-002 | ObservableVec3 | class | andares/moonbaby/math | ObservableVec3 | 类型映射 | 上游 class 的 `x` / `y` / `z` 是可读写属性，`toArray(out: Float32Array, offset?)`；moonbaby 是 struct，`x()` 读 + `set_x()` 写，`to_array(out: FixedArray[Double], offset?)` | MoonBit 无属性访问器；纯层不用 TypedArray | 不追平（长期映射） | moonbaby/math/math_test.mbt |
| DIV-003 | ObservableQuat | class | andares/moonbaby/math | ObservableQuat | 类型映射 | 同 DIV-002：`x` / `y` / `z` / `w` 属性 → `x()` / `set_x()` 等方法；`toArray(Float32Array)` → `to_array(FixedArray[Double])` | 同 DIV-002 | 不追平（长期映射） | moonbaby/math/math_test.mbt |
| DIV-004 | Ray | interface | andares/moonbaby/math | Ray | 类型映射 | 上游 `origin` / `direction` 是可写的 `[number, number, number]` 数组；moonbaby 是不可变三元组 | MoonBit 纯层值类型 | 不追平（长期映射） | moonbaby/math/math_test.mbt |
| DIV-005 | * | — | — | — | 类型映射 | 上游 `Float32Array` / `Uint32Array` → moonbaby `FixedArray[Double]` / `FixedArray[Int]`，GPU 上传时打包成 `Bytes`；颜色三元组 → `Color3`，方向 / 位置三元组 → `Vec3` | MoonBit 纯层值类型 | 不追平（长期映射） | moonbaby/PORTING.md |
| DIV-006 | * | — | — | — | 类型映射 | 上游 interface（字段 + 方法）→ moonbaby trait（只有方法）+ struct（持有字段）；上游联合类型 → 封闭 enum | MoonBit 无接口继承与联合类型 | 不追平（长期映射） | moonbaby/PORTING.md |
| DIV-007 | createDevice | function | — | — | 延后实现 | S2 不做 `create_device` 与 `EngineDeviceOptions` 重载；设备由 `create_engine_with` 内部获取 | S2 只需要单引擎单设备 | S3+ | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-008 | createSurface | function | — | — | 延后实现 | S2 只支持 engine 的 primary surface，不做多画布 | S2 demo 单画布 | S3+ | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-009 | enableErrorDecoding | function | — | — | 延后实现 | 不做全局解码开关；`decode_error` 按需解码 | 避免引入全局可变状态 | S9 | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-010 | registerFrameGraphContextAsync | function | — | — | 延后实现 | S2 只做同步 `register_frame_graph_context` | S2 无异步构建 | S4 | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-011 | addRenderPass | function | — | — | 延后实现 | 不做低层 pass API（`Pass` / `RenderPass`），S2 只暴露 Task 级 API | S2 渲染路径固定 | S3+ | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-012 | setCameraLimits | function | — | — | 延后实现 | 相机 limit 字段与 clamp 延后 | S2 无 limit 需求 | S3 | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-013 | AttachControlOptions | interface | — | — | 延后实现 | `attach_control` 不接受 options（无 pointerMappings / keyboard / shouldHandlePointerDown / isExternalDragActive） | S2 只有左键拖拽旋转 + 滚轮缩放 | S3 | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |
| DIV-014 | enableArcRotateKeyboardControls | function | — | — | 延后实现 | 不做键盘方向键控制 | 同 DIV-013 | S3 | specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md |

## 非表格说明（不参与校验）

- `set_mesh_visible` 对应上游 `export { setSubtreeVisible as setMeshVisible }`：别名导出不在 `index.d.ts` 的 `export declare` 清单里，所以不能进表。
- `TaskTarget`（trait）是 moonbaby 为了让 `add_task*` 保持上游「一个函数、两种目标参数」形状而引入的抽象，见 S2 实施时登记的 `addTask` 行。
- S1 的 math 符号已在本轮核对形状差异（`Mat4` / `ObservableVec3` / `ObservableQuat` / `Ray` 四条）；其余 math 符号的字段与上游一致。

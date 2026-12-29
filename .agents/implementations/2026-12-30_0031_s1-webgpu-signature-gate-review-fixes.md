# 2026-12-30T00:31+08:00 — S1 生成式绑定复审：补齐枚举、flags、默认值证据与绕过检测

第三方复审提交 11ef097 后，实际读取收口 spec、固定 @webgpu/types AST、共享映射、生成器、生成描述符/调用壳、后端与 fake/mock 测试，并只修复本轮范围内的确认问题：

1. **签名门未检查 WebGPU 字符串枚举**：原实现只检查 BindGroupLayoutEntryResource 和 BindingResource，删除 `TextureFormat.Rgba8Unorm` 的变异测试仍返回 0 error。现将 enum variant 命名规则移入 `webgpu_contract_map.mjs` 供生成器和门共用，逐项检查全部 33 个 ENUM_SPECS 的精确变体集合并拒绝额外/缺失变体；新增删除 Rgba8Unorm 的负向测试。
2. **flags 只检查正数、不检查值**：将 BUFFER_USAGE_COPY_DST 从 0x0008 改为 0x0004 原先仍通过。由于 pinned @webgpu/types 将这些字段声明为 GPUFlagsConstant、AST 不含数值，在共享映射中显式登记 WebGPU 的 26 个 flag 数值，门现在逐字段核对 `.mbti` 值并拒绝未登记字段；新增错误值负向测试。
3. **optional 默认展开缺少证据**：GPUDeviceDescriptor.requiredFeatures / requiredLimits 是上游 optional，却映射为非 Option，原共享规则没有 mbDefault/webgpuDefault/test evidence。补齐 `GpuFeatures::empty()` / `GpuLimits::default()` 及对应 WebGPU 默认值和测试证据；补 GPUVertexState.constants 的测试证据。expectedFieldSpec 现在对任何 optional→非 Option 且缺 MoonBit 默认、WebGPU 默认或测试证据的映射 fail-closed，并带恢复现场的负向测试。
4. **直接调用绕过检测可漏报**：原 `[^)]*` 正则无法识别 `self.invoke(device, self.lookup(device), "draw", [])`，实测变异后 0 error；且没有检查属性 getter 绕过。将检查提取为 checkHandwrittenBypasses，支持嵌套参数，拒绝普通 self.get_prop 绕过及未登记的 literal js_prop 属性读取，同时保留 Promise/custom adapter 和 GPUCompilationInfo DTO 的明确例外；负向测试改为真实嵌套形状并增加 features 属性绕过。
5. **分类统计笔误**：data-struct 分支误写为 counts.dataStruct++，修正为 counts['data-struct']++ 并在基线测试断言数量。

未发现生成的 53 个描述符转换器或 111 个调用/属性壳存在实际参数顺序、optional/nullable 或 overload 运行时错误；旧转换器与新生成代码的关键字段形状一致。生成器重跑无生成文件 diff。

验证：`tools/ci.sh` 全绿；Node 8/8（含新增负向用例）；js 51/51；纯包 wasm-gc 33/33；100% 分支覆盖 gpu 1171/1171、gpu/js 1990/1990、gpu/mock 700/700、math 345/345、moonkit/js 2/2；签名门 OK（106 interfaces / 23 handles / 54 structs / 53 descriptors / 111 shells）；Chrome 冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`。

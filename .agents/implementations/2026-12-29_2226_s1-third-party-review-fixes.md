# 2026-12-29T22:26+08:00 — S1 第三方复审：修复 math 极端值、WebGPU 描述符与资源清理

对 S1 commit `3d7a335` 做第三方复审后，修复了本轮确认且可局部闭合的问题：

- math：`create_quat_from_look_direction_rh`、`decompose_mat4`、`spherical_from_vec3_to_ref` 改用稳定 `hypot`，避免有限大/小 Double 因平方溢出/下溢而偏离上游；`srgb_byte_to_linear` 参数恢复上游 `number` 对应的 `Double`；补自定义 epsilon 和 1e200/1e-200 上游对照回归。
- parity：补齐 Vec2/Vec3/Vec4/Quat/Color3/Color4/Ray/SphericalCoordinates/PolarCoordinates/DecomposedTransform 十个已实现类型的证据，`docs/parity.md` 从 81 更正为 91 个 `ported`。
- WebGPU 描述符：compute pipeline 改为必需的嵌套 `compute: { module, entryPoint }`；bind-group layout 的 buffer 布局改为可选，sampler/texture/storage 条目不再同时携带 buffer；默认 BufferBinding 省略 `size` 以表达 offset 到 buffer 末尾，显式 size 仍保留；补 `TEXTURE_USAGE_TRANSIENT_ATTACHMENT`。
- 生命周期：JS 资源表 release 改为真正删除键值；device/buffer/texture/query-set destroy、command encoder finish、render/compute pass end 后清理句柄；device queue 句柄按 device 缓存并在 device destroy 时清理。
- mock/测试：depth-only render pass 不再索引空 color attachment 数组；JS fake 改为断言 compute 嵌套结构、bind-group 每种布局恰好一种资源、默认/显式 buffer size，以及 finish/destroy 后不再调用底层 JS 对象。

证据：`tools/ci.sh` 全绿（js 41/41、纯包 wasm-gc 27/27；分支覆盖 math 345/345、gpu 919/919、gpu/js 911/911、gpu/mock 377/377；parity 91 ported 且生成物可复现；无头 Chrome 冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`）。

复审结论仍为 **needs changes**：approved spec 的“全量 WebGPU 绑定”尚未实现（生成器主要产出元数据，多个公开方法/描述符/枚举/limits 缺失）；同步 JS 异常、device lost/uncaptured error/error scopes 尚未统一进 GpuError；surface/current-texture/dependent-resource 所有权和 mock 生命周期仍未完整建模。这些不是本次局部修复能够诚实标记完成的部分。

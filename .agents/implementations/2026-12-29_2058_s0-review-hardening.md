# 2026-12-29T20:58+08:00 — S0 第三方评审修复：Promise 错误链、parity 防误报与 CI 门禁加固

第三方 S0 评审后修复了本轮确认的问题（提交 3955045）：

- Promise 错误链：moonkit/js 的 JsPromise::then 增加可选 on_error，并在同一次 JS then(on_ok,on_error) 注册；gpu 的 request_adapter/request_device 改为转发该回调，避免分离 then+catch 产生未处理的派生 Promise。
- GpuBuffer::map_async_read 增加 on_error；demo/00-smoke 将 mapAsync rejection 写成 MOONBABY_SMOKE_FAIL；gpu_test 增加 map rejection 分支，moonkit/js 测试 then 的拒绝回调。
- parity：修正 acronym/数字的 snake_case（RGBA8、Texture2D、Matrix4fv 等），同名匹配不再自动标 ported（只作 unverified name match，仍 deferred），新增 2 个 .mbtx 测试并纳入 CI。
- 上游输入：fetch_upstream.sh 固定 1.48.0，验证缓存 package version/index.d.ts，新下载校验 tarball SHA-256 并原子解压；实测 fresh/cache/mismatch 三条路径。
- CI：固定 ubuntu-24.04 与 MoonBit 0.1.20261218，checkout/setup-node 使用 commit SHA，显式 Node 22，最小 contents:read 权限；README 同步 Node 22+ 要求。
- 门禁可靠性：smoke 状态先判 FAIL、成功改为精确匹配；静态服务器修正路径逃逸检查并处理坏 URL 编码；demo 输出目录拒绝 /、仓库根和 HOME；toolkit/demos 清单检查要求真实表格行；移除 PARITY_NO_DIFF 绕过。
- 文档：修正中文 README 的 GitHub badge URL 和 AGENTS 内移动后的 README 路径。

验证：tools/ci.sh 全绿（MoonBit JS 13/13、parity 2/2、gpu 52/52 与 moonkit/js 2/2 分支覆盖、parity diff clean、真实 headless Chrome 像素回读 OK）；额外故障注入强制浏览器 mapAsync reject，确认输出 MOONBABY_SMOKE_FAIL mapAsync rejected: Error: forced map failure 且脚本非零退出。ShellCheck 全通过。

剩余风险：CI 尚未实际 push 到 GitHub runner；Chrome/SwiftShader 仍依赖 runner 环境；parity 的正式 ported 状态需要 S1+ 增加签名与测试证据登记，目前 S0 全部 deferred，无虚假 ported 条目。

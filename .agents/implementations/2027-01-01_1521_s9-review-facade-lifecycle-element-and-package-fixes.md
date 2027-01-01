# 2027-01-01T15:21+08:00 — S9 review: facade playback/capture/rollback fixes, element retry and npm sideEffects

S9 第三方代码复审的本地修复（无任何 push / publish；`tools/check_npm_package.sh` 与 Vite 验证按边界未运行）。确认并修复 6 个本轮引入问题：

1. `moonbaby/facade/mount.mbt`：glTF loader 默认播放首个 clip，原 facade 在 `autoplay=false` 时没有停掉它，指定其它 clip 时也会让它与目标 clip 同时播放。`setup_animation` 现在先 stop 所有 group，再按选项播放命中的 clip；白盒测试覆盖指定非默认 clip、未知 clip 和 autoplay=false。
2. `moonbaby/facade/app.mbt`：core dispose 会清空截图队列，导致 dispose 前已排队的 `app.capture()` Promise 永久 pending。FacadeApp 新增 `pending_captures`，完成/失败时移除，dispose 时统一 reject `{ code: -1, message: "moonbaby: app is disposed" }`；测试覆盖成功、读回错误、未服务队列 dispose 与晚到完成，保持 facade 100% 覆盖。
3. `moonbaby/facade/mount.mbt`：`add_to_scene(Container)` 部分失败时，此前只 dispose scene，add 尚未到达的 container mesh 不会释放 GPU 资源。attach 失败路径现在先对 container 的全部 entities 调 `remove_from_scene`（包括未加入 scene 的 mesh，core 对 old_len=0 会 release），再执行统一 fail/reject；新增“首个已销毁 mesh + 后续 fresh mesh”的回归，验证 fresh mesh 被退役。
4. `moonbaby/facade/options.mbt`：整型选项此前只检查 Number.isInteger，`JsValue::as_int` 的 `| 0` 会把超出 Int32 的整数环绕。现在额外拒绝 `< -2147483648` / `> 2147483647`，黑盒测试覆盖上下越界。
5. `moonbaby/facade/npm/element.js`：原来仅在 `_app` 已存在时响应属性变化，导致 mount 失败后修正属性不能恢复、mount 进行中修改属性会被旧请求覆盖。改为 generation + mounting + needsMount 状态：已挂载时 dispose+重挂载，失败后可重试，进行中修改会作废旧结果并在 settle 后只挂载最新配置，disconnect 不错误重启。`tools/check_demo.sh` 的 08-embed 用例新增“无效 camera JSON → error → 修正 → ready → remove”的真实 Chrome 回归。
6. `tools/build_npm_package.sh`：生成 package.json 的 `sideEffects` 从 false 改为 `["./dist/element.js"]`。element.js 顶层 `defineMoonbabyScene()` 是有意副作用，原设置会让 bundler 合法删除文档推荐的 `import "moonbaby/element"`；主 facade 仍可 tree-shake。

验证：`moon check --deny-warn --target js`；facade 21/21 测试；facade 100% 点覆盖 749/749；`tools/check_npm_types.sh`；`tools/build_npm_package.sh` + package.json sideEffects 断言；`tools/check_demo.sh 08-embed`；最终 `tools/ci.sh` exit 0（全部门与 demo 01–08 全模式）；changed-path LSP diagnostics 0；`git diff --check` clean。未提交、未推送、未发布。

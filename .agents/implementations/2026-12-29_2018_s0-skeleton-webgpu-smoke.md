# 2026-12-29T20:18+08:00 — S0：仓库骨架、治理文件、moonkit/js、gpu 最小绑定与无头 Chrome WebGPU 冒烟

实现 S0 spec（`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`，v1 已批准）的全部交付：

- 工作区骨架：`moon.work`（members = `.`、`moonkit`、`demo/00-smoke`）；主库 `andares/moonbaby`（`moon.mod`，preferred/supported js）含根包 `moon.pkg`（仅承载 README.mbt.md 的可执行文档检查）；工具库模块 `andares/moonkit`（`moonkit/moon.mod`，preferred_target=js 以生成 mbti）。
- 治理文件：`LICENSE`（上游 Apache-2.0 原文）、`NOTICE`（derived from @babylonjs/lite 1.48.0 + Modifications + vendor 不包含 + 非官方声明）、`PORTING.md`（API 机械映射、文件/头注释规则、工作规则）、`.gitignore`、`.moonignore`。
- README：`README.mbt.md`（英文主 + 可执行 `mbt check` 块，目的句 + 状态 + 命令 + 许可 + 底部两行徽章式 pi/pi-toolkits 广告）、`README.zh-CN.md`（中文副）、`README.md` 软链。
- AGENTS.md：写入 D4 阶段完整完成硬约束原文、D2/D2b API 严格跟随上游（追上后视情况再定）、三张清单维护义务、工具库集群规则、命名 D3、实测约束，并同步 What this is / Commands / Layout / Change impact index / Plan 索引。
- 记忆：`ARCHITECTURE.md`（现状 Layering、D1–D9 决策、S0 调查记录）、`TERMS.md`（moonkit/阶段/三张清单等）、`specs/PLAN.md`（S0 完成，下一步 S1）、`FUTURE.md` 登记延后项（npm 自动发版、skill 发布/install 脚本、S1+）。
- `moonkit/js`：JsValue（object/array/null/undefined/is_null*/get/set/from_*/as_*/from_bytes/from_fixed_array/bytes_of_array_buffer）、JsPromise（then/on_error）；js_test.mbt 5 个测试 + 1 个 doc test；分支覆盖 2/2。
- `gpu`：清屏 + 回读最小绑定（navigator_gpu、request_adapter、request_device、preferred_canvas_format、canvas_context/configure/current_texture_view、queue/submit、create_command_encoder/begin_clear_pass/finish、create_texture/create_view/create_buffer/copy_texture_to_buffer/map_async_read/mapped_bytes/unmap、usage 常量）；含 Node fake navigator.gpu 测试 4 个 + doc test；分支覆盖 54/54。
- `demo/00-smoke`：纯 MoonBit ESM 页，清屏 + 1x1 rgba8unorm 离屏纹理回读，DOM 契约 `MOONBABY_SMOKE_OK 51,102,153,255`；实测：headless Chrome 需要 `--enable-features=Vulkan --use-angle=swiftshader` 才能保住 WebGPU canvas swap chain（否则 configure 后 device destroyed、mapAsync 报外部 Instance 失效），且 `--virtual-time-budget` 下 mapAsync 不 resolve → `tools/smoke_chrome.sh` 改用 CDP（node 内置 WebSocket）实时轮询。
- `tools/`：build_demo_site.sh、smoke_chrome.sh（CDP、临时 http 服务、随机调试端口、临时 profile）、fetch_upstream.sh（curl npm tarball 到 .repos/）、parity.mbtx（.mbtx 解析 index.d.ts 2262 个导出行 × mbti 公开符号，生成 docs/parity.md，0 ported / 2262 deferred:S1）、check_coverage.sh（逐库包 `-p` summary 判 100%）、ci.sh（fmt/check/test/coverage/lists/parity diff/smoke）。
- 清单：`docs/parity.md`（生成，2262 行上游符号）、`docs/toolkit.md`（moonkit/js + 引入评估表、es-toolkit 结论）、`docs/demos.md`（00-smoke）。
- `skills/moonbaby/SKILL.md` 骨架（合法 frontmatter name=moonbaby、description；配套 babylite skill 说明 + S0 现状 + 命令 + 坑）。
- `.github/workflows/ci.yml`：装 MoonBit 后跑 tools/ci.sh。

验证（2026-12-29 本机实测，全绿）：
- `tools/ci.sh`：moon fmt --check 通过；`moon check --deny-warn --target js` 通过；`moon test --target js --deny-warn` 12/12；coverage gpu 54/54、moonkit/js 2/2；lists 同步；parity 生成后 docs/parity.md 无 diff；`tools/smoke_chrome.sh` → `smoke_chrome: OK (MOONBABY_SMOKE_OK 51,102,153,255)`。
- `moon test README.mbt.md` 通过（README doc test）。
- `moon package --list` 未在本轮验证（S0 不发布）；首次本地 git commit 在 M4 收尾时做。

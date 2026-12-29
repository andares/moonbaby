<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**把 Babylon Lite 优雅的 WebGPU 使用体验带到 MoonBit。**

moonbaby 是 [Babylon Lite](https://doc.babylonjs.com/lite/) 的 MoonBit 移植版——Babylon Lite 是 Babylon.js 衍生的 WebGPU-first、可 tree-shake 的渲染库。它用 MoonBit 重写了 Lite 的「纯数据 + 工厂函数」API，目标后端为 MoonBit 的 JavaScript 后端与浏览器原生 WebGPU：零 npm 运行时依赖，无 WebGL fallback，没有类实例。

> **非官方社区移植。** 与 Babylon.js 项目无隶属或背书关系。Babylon.js 与 Babylon Lite 的商标归其各自所有者。见 [NOTICE](./NOTICE) 与 [LICENSE](./LICENSE)。
>
> [English README](./README.mbt.md)

## 当前状态

**阶段 S0——仓库骨架与 WebGPU 冒烟。** 还没有可用的 3D 公共 API；目前只有两个端到端打通工具链的包：

- `andares/moonbaby/gpu` —— 冒烟页使用的最小 WebGPU 绑定（adapter、device、clear pass、像素回读）。
- `andares/moonkit/js` —— 第一个 MoonBit 工具包（JS 值与 Promise 桥）。

移植按十阶段计划推进，见 [docs/plan-v2.md](../docs/plan-v2.md)（S0–S9）。清单：接口覆盖 [docs/parity.md](../docs/parity.md)、工具库 [docs/toolkit.md](../docs/toolkit.md)、demo [docs/demos.md](../docs/demos.md)。

## 开发

依赖：MoonBit 工具链（`moon`）、Node.js 22+（无头冒烟驱动使用内置 WebSocket 客户端）、Chrome/Chromium。Python 3 仅用于下面可选的 `python3 -m http.server` demo 预览。

```bash
moon check --target js
moon test --target js
tools/check_coverage.sh        # 100% 分支覆盖门
tools/smoke_chrome.sh          # 无头 Chrome + WebGPU 清屏 + 像素回读
tools/ci.sh                    # 全部门：fmt、check、test、coverage、parity、smoke
```

构建并预览 demo 站点：

```bash
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
```

发布说明（暂未发布）：

- mooncakes：主库 `andares/moonbaby`，工具库 `andares/moonkit`。
- npm（规划中）：主库 `moonbaby`，工具包 `@andares/moonkit`。

## 许可

[Apache-2.0](./LICENSE)，跟随上游。归属与修改声明见 [NOTICE](./NOTICE)。

---

<p align="center">
  <sub>Built with <a href="https://github.com/earendil-works/pi-coding-agent"><b>pi</b></a> + <a href="https://github.com/andares/pi-toolkits"><b>@andares/pi-toolkits</b></a> — an agent-driven toolkit for pi.</sub><br/>
  <a href="https://www.npmjs.com/package/@andares/pi-toolkits"><img alt="npm" src="https://img.shields.io/npm/v/@andares/pi-toolkits?label=pi-toolkits&logo=npm"></a>
  <a href="https://github.com/andares/pi-toolkits"><img alt="GitHub" src="https://img.shields.io/badge/github-andares%2Fpi--toolkits-181717?logo=github"></a>
</p>

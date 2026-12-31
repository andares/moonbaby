# 2026-12-31T17:25+08:00 — moonbaby VI 探索稿：积木 × 月亮 9 版 + 3 套配色（paintress）

按崔总要求先出效果图（不最终定稿）：用 paintress 在新建的 `design/` 目录里画了三块画板。

- ① 积木 × 月亮 组合探索（C1 配色）：A 阶梯塔+月牙、B 形状盒（圆孔里坐月亮球）、C 积木拼月牙（平面方块沿弧线）、D 月牙坐在两块积木上、E 月亮字母积木（正面镂空月牙）、F 两块积木托月亮球、G 月相积木条（五块积木镂空月相，可做 S0–S9 进度条）、K 月牙摇篮里放积木、L 月亮球托积木塔；底部附 48px / 24px 小尺寸检查。
- ② 配色 C1 夜空·月乳·婴儿粉 / C2 月壤暖灰·月光金 / C3 伊什塔尔蓝金：每套 14 个角色色卡（含 hex）、同一图形三套色、字标、浅色主题条、parity 语义色。
- ③ 其他方向 P1 咬月（负形奶嘴）/ P2 奶嘴环 / P3 盒中月（一点透视婴儿床）+ 文档站首页示意 + 浅色底与单色锁定。

实现要点：全部图形是 `path` 节点（SVG path + viewBox，镂空用 evenodd），积木用斜投影三面（顶面叠白 38%、侧面叠黑 30%），月亮球用月牙形阴影做明暗交界；颜色一律引用 `__preset.ptr` 的 token（`$color-c1-*` 等，3 套配色 × 14 角色 + 语义色 + 浅色主题月亮色），字体注册了 Inter 与 Noto Sans SC。

验证：`paintress validate` errors=0 / warnings=0；`paintress audit` literal=0、orphan-token=0、font-missing=0；三块画板各截图自查过（/tmp/vi/5ZQNm.png、board-palettes.png、board-refs.png），修过两处问题（cell 内 logo 用了绝对坐标、浅色底月亮对比不足→新增 moon-paper token）。高亮已 `paintress_clear_changes` 清掉。

调查结论（写进方案）：Babylon.js 标志是等轴测六边形开口盒（#bb464b/#e0684b），品牌资产 CC BY-ND 4.0 禁止演绎，所以盒子方向只画了一点透视婴儿床；MoonBit 官方是洋红兔子，洋红不作主视觉。未提交 git。

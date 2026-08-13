# TAIMM HTML 文档设计系统快照

此文件只在外部权威规范或参考 HTML 无法访问时使用。外部权威文件可访问时，以外部文件为准。

## 适用范围

适用于非 Web 前端页面性质的 HTML 阅读型产物：说明、设计、分析、方案、架构、流程、上线和验收文档。

不适用于 Vue/React 页面、管理后台功能页、官网、营销页或可部署 Web 应用。

## 设计 token

```css
:root {
  --ink: #f6f1e7;
  --muted: #a9b0ae;
  --paper: #0d1417;
  --paper-2: #121c20;
  --panel: rgba(22, 32, 36, 0.9);
  --line: rgba(207, 222, 216, 0.16);
  --line-strong: rgba(207, 222, 216, 0.32);
  --primary: #5fd6c7;
  --core: #edc56d;
  --risk: #ff826d;
  --secondary: #8ea7ff;
  --success: #8ed7a3;
  --warning: #ffc46b;
  --danger: #ff7c74;
  --shadow: 0 24px 80px rgba(0, 0, 0, 0.36);
  --radius: 20px;
}
```

## 字体

- 标题：`Georgia, "Noto Serif SC", "Songti SC", serif`
- 正文：`Bahnschrift, "Microsoft YaHei UI", "Microsoft YaHei", sans-serif`
- 代码：`Consolas, "SFMono-Regular", monospace`

## 页面质感

- 深色背景。
- 38px 左右的细网格。
- 青绿与金色的低透明环境光。
- 可内联 data URI 噪点；不得使用远程图片。
- 半透明面板、细边框、克制阴影。

## 默认组件

- Hero、eyebrow、摘要、元信息、主/次按钮。
- 固定或粘性章节导航，移动端自然展开。
- 指标卡、章节编号、摘要面板。
- 流程轨道、状态节点、泳道或矩阵。
- 表格、代码块、图例、成功/告警/危险提示。
- 页脚、返回顶部。

## 技术要求

- 单文件、UTF-8、离线可用。
- 内联 CSS/必要 JavaScript。
- 不使用 CDN、网络字体、远程图片或第三方脚本。
- 包含移动端、打印和减少动画规则。
- 宽组件内部滚动；正文页面不横向溢出。
- 实际渲染检查 1440×1000 与 390×844。

## 不合格判定

- 普通白底或模型默认主题。
- 单一蓝色/紫色主题。
- 只有段落和基础表格，没有视觉层级。
- 缺少移动端或打印适配。
- 依赖网络资源。
- 未做实际双端渲染却声称完成。


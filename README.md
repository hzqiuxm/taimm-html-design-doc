# TAIMM HTML Design Document

用于生成或重构 TAIMM 的离线单文件 HTML 阅读型文档：概设、技术方案、业务流程、架构说明、分析报告、上线方案和验收报告。它交付的是可审阅、可留档的技术报告页面，不是可部署的业务前端。

## 适用与边界

适用：

- 用户要求 `.html` 格式的说明、设计、方案、流程、架构、分析或验收文档；
- 既有 HTML 需要统一深色技术报告风格、移动端适配和打印规则；
- 开发任务需要用 HTML 展示概设、现状/目标关系、关键规则、影响和验收。

不适用：Vue/React/管理后台功能页、官网、营销页、仪表盘或其他可部署 Web 应用；也不用于只交付 Markdown、Word、PDF 或 PPT 的任务。

## 生成前需要明确

- 主题、读者、输出目录和文档类型；
- 需求、源码、数据库、接口或既有文档等事实来源；
- 目标分支/版本、基线日期及未验证边界；
- 用户指定的视觉规范、参考图或参考 HTML（如有）。

代码或数据结论必须有来源。无法核验的内容要显式标为“方案拟议”或“待确认”，不能用视觉效果掩盖证据不足。

## 概设 HTML 的内容标准

新版概设让第一次接触项目的读者先读懂问题和解法。首屏用三段短文交代背景、目标、方案。正文从「需求背景与目标 → 总体解决方案 → 整体架构 → 核心业务流程」开始，中间按业务增加章节，最后写「影响范围与风险 → 实施计划与验收」，可追加附录。小改造可用「功能关系与改造范围」代替整套架构。导航与各章主标题同名同序。

用 [概设片段](assets/concept-layout.html) 替换 [通用模板](assets/design-doc-template.html) 的 header、nav 和 main，根元素加 `data-document-kind="conceptual-design" data-concept-layout="v2"`。章节示例与取舍见[内容编排规范](references/概设内容编排规范.md)。详设按功能组织实现逻辑，分析报告优先呈现结论与证据。

用以下八项复核正文是否完整。

`change`（为何改与范围） · `context`（功能上下文） · `as-is`（现状） · `to-be`（目标） · `logic`（核心逻辑） · `impact`（影响与边界） · `acceptance`（验收） · `evidence`（事实、假设与待确认项）。

至少将最难理解的一条关系和最关键的一条规则/场景可视化。根据任务选择关系图、流程/时序、状态机、对账矩阵、决策表或场景推演；不要为凑视觉效果复制无关业务案例。

用 `data-concept-dimension` 标记正文覆盖项。旧概设未声明布局时继续检查八项覆盖，新概设还要检查首屏、目录锚点与标题、章节顺序。仅调整旧稿样式可保留旧布局。检查结构后仍需人工核对文意、图示与证据。

## 详设 HTML

详设按[详设页面规范](references/详设页面规范.md)组合通用模板、[详设片段](assets/detail-layout.html)和[内联样式](assets/detail-layout.css)，生成一个离线 HTML。开头给出需求、实现与改造范围。两级目录按标题定位，功能可以跳到开发任务与验收。详细取证材料放在附录。

新详设声明 `data-document-kind="detailed-design" data-detail-layout="v2"`。只排版旧文档可保留原版本，未声明布局的详设沿用通用检查。详设的工程内容和实施前提由配套的 [taimm-task-detail-design](https://github.com/hzqiuxm/taimm-task-detail-design) 维护。

## 视觉与技术要求

- 单文件 HTML：CSS 和必要 JavaScript 内联，不依赖 CDN、远程字体、远程图片或第三方脚本；
- 默认使用 Skill 内置的 TAIMM 深色技术报告设计系统；用户本次明确风格优先；
- 具备响应式、打印和 `prefers-reduced-motion` 规则；宽表格/流程仅组件内横向滚动；
- 交互仅增强阅读（目录、折叠、定位、辅助试算）；保留非交互可读内容、键盘可达性和 `aria-*` 语义；
- 不把静态设计文档做成业务应用，也不以普通 Markdown 转 HTML 或白底报告交付。

## 推荐请求方式

```text
结合需求文档、源码工程和现有接口材料，为“xxx”生成概设 HTML。
输出到 D:\project\...\xxx概设.html；读者为产品、研发和测试。
需说明现状/目标流程、核心规则、系统与数据影响、风险和验收，
并完成 1440px 桌面与 390px 移动端实际渲染验证。
```

如有参考图、专用模板或既有 HTML，请在请求中同时给出路径；它们优先于默认视觉风格。

## 验证

将 `<skill-dir>` 替换为本仓库目录，`<output.html>` 替换为生成文件：

```powershell
# 静态校验
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill-dir>\scripts\Test-HtmlDesignDoc.ps1" -HtmlPath "<output.html>" -SkipRender

# 桌面与移动端渲染校验
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill-dir>\scripts\Test-HtmlDesignDoc.ps1" -HtmlPath "<output.html>"
```

有 Playwright 时还会检测页面横向溢出，超过一屏且高度不超过 16000px 的页面会另存长图。更长的页面输出重叠的分段图。没有 Playwright 时需自行分段查看。结构回归可运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\evals\Test-ConceptLayout.ps1`。

完整校验后必须检查脚本生成的 `1440×1000` 与 `390×844` 截图，关注首屏、导航、最长表格/流程、风险区和页尾的裁切、溢出、重叠、对比度与空白平衡。浏览器不可用时可以完成静态校验，但必须如实说明未完成实际渲染验收。

详设回归执行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\evals\Test-DetailLayout.ps1`。章节导航、功能到任务与用例的跳转只验证静态关系。实际规则及引用是否正确需结合业务材料复核。

## 仓库结构

```text
SKILL.md                              入口规则与交付流程
assets/design-doc-template.html        默认单文件 HTML 起点
assets/concept-layout.html             概设 v2 首屏、目录与章节片段
assets/detail-layout.html / .css       详设首屏、两级目录与样式
references/
  详设页面规范.md                      详设两级导航与交叉引用
  HTML文档默认风格规范.md              深色技术报告视觉规范
  概设内容编排规范.md                  概设八维覆盖要求
  概设表达组件规范.md                  关系、规则与场景的表达选择
scripts/
  Test-HtmlDesignDoc.ps1               静态与双端渲染校验
  render-html.cjs                      HTML 渲染辅助脚本
evals/evals.json                       典型概设与重构行为评估
evals/Test-ConceptLayout.ps1           概设结构回归测试
evals/Test-DetailLayout.ps1            详设结构回归测试
```

## 维护

修改 Skill 时应：

1. 保持 `SKILL.md` 与资源路径一致；
2. 对内容或视觉规则新增可观察的评估用例；
3. 运行 Skill Creator 的 `quick_validate.py`；
4. 对代表性 HTML 执行静态和双端渲染校验；
5. 不提交个人路径、业务样例数据、密钥或远程依赖。

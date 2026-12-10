<div align="center">

<img src="docs/assets/icon.png" width="108" height="108" alt="诺达画板 Noda App Icon" />

# 诺达画板 · Noda

**专为 macOS 打造的纯 Swift 原生无限白板与架构画图工具**

*Excalidraw 的手绘温度 × Draw.io 的架构精度 × 本地优先 × AI 原生*

<p>
  <a href="https://woodui.com/noda/">
    <img src="https://img.shields.io/badge/Website-woodui.com%2Fnoda-4263EB?style=flat-square" alt="Official Website" />
  </a>
  <a href="https://woodui.com/noda/docs/">
    <img src="https://img.shields.io/badge/Docs-%E4%BD%BF%E7%94%A8%E6%89%8B%E5%86%8C-0EA5E9?style=flat-square" alt="User Guide" />
  </a>
  <a href="https://github.com/woodti/noda/releases/latest">
    <img src="https://img.shields.io/github/v/release/woodti/noda?style=flat-square&color=4263EB&label=Release" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-26%2B%20Apple%20Silicon-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 26+ Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-Pure%20Native-F05138?style=flat-square&logo=swift&logoColor=white" alt="Pure Swift" />
  <img src="https://img.shields.io/badge/Apple-Notarized-0CA678?style=flat-square&logo=apple&logoColor=white" alt="Apple Notarized" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-7950F2?style=flat-square" alt="MIT License" />
  </a>
  <a href="https://linux.do/">
    <img src="https://img.shields.io/badge/LINUX%20DO-%E6%96%B0%E7%9A%84%E7%90%86%E6%83%B3%E5%9E%8B%E7%A4%BE%E5%8C%BA-f8c12c?style=flat-square" alt="LINUX DO" />
  </a>
</p>

<p>
  <a href="https://woodui.com/noda/"><b>官方网站</b></a> ·
  <a href="https://woodui.com/noda/docs/"><b>使用手册</b></a> ·
  <a href="https://woodui.com/noda/download/"><b>直接下载</b></a> ·
  <a href="#双风格与主题工作室">视觉效果</a> ·
  <a href="#为什么选择诺达画板">横向对比</a> ·
  <a href="#安装与使用">安装方式</a> ·
  <a href="#常用快捷键">快捷键</a>
</p>

<!-- Keep these links. Translations will automatically update with the README. -->
[Deutsch](https://zdoc.app/de/woodti/noda) | 
[English](https://zdoc.app/en/woodti/noda) | 
[Español](https://zdoc.app/es/woodti/noda) | 
[Français](https://zdoc.app/fr/woodti/noda) | 
[日本語](https://zdoc.app/ja/woodti/noda) | 
[한국어](https://zdoc.app/ko/woodti/noda) | 
[Português](https://zdoc.app/pt/woodti/noda) | 
[Русский](https://zdoc.app/ru/woodti/noda)

<br />

<img src="docs/assets/hero-showcase.gif" alt="诺达画板 Noda 实机演示：双风格切换、工程蓝图、思维导图与交互表格" width="100%" />

</div>

---

> **相当于 Excalidraw 的手绘白板 + Draw.io 的架构精度，再加上原生思维导图、Markdown 表格与 AI Skills。**
> 诺达画板（Noda）完全基于 **Swift + SwiftUI + AppKit** 零第三方依赖原生构建，遵循 macOS 26 Liquid Glass 设计语言，安装包仅约 **3.5 MB**，零 Electron、秒开即用、120Hz 丝滑缩放。所有画板保存在你自己的 Mac 硬盘中，永久免费开源。
>
> 🌐 **官网**：[woodui.com/noda](https://woodui.com/noda/) ｜ 📖 **完整使用手册**：[woodui.com/noda/docs](https://woodui.com/noda/docs/) ｜ ⬇️ **下载页**：[woodui.com/noda/download](https://woodui.com/noda/download/)

---

## 双风格与主题工作室

同一张图，既能用来头脑风暴，也能直接放进技术评审文档。底部一键切换 **Excalidraw 手绘质感** 与 **Draw.io 精准架构风**，配合 **7 套精选画布主题**（暖纸白、纯净白、护眼青、晴空蓝、工程蓝图、暗夜深空、跟随系统）与 **5 种无限底纹**（点阵、工程方格、30° 等距网格、横线、纯色）。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/style-sketchy.png" alt="Excalidraw 手绘质感 + 暖纸白点阵" />
      <br />
      <sub><b>手绘质感 · 暖纸白</b> — 轻松表达构思，自带手绘温度</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/style-blueprint.png" alt="Draw.io 精准架构风 + 工程蓝图主题" />
      <br />
      <sub><b>精准架构 · 工程蓝图</b> — 锐利矢量与正交路由，汇报直接可用</sub>
    </td>
  </tr>
</table>

- **多分页工作簿（`⌘T`）**：在同一份画板内自由组织「系统架构」「思维导图」「版本排期」等多张画布。
- **智能锚点连线**：悬停节点边缘直接拉出吸附箭头，移动节点自动跟随重路由，支持曲线、直线与 90° 正交线。

---

## 丝滑创作：思维导图、表格与排版

不止是画框框和箭头——诺达将工程师与产品经理最高频的 **架构图、思维导图、数据表格** 融于同一张无限画布，全键盘流畅操作。

<div align="center">
  <img src="docs/assets/canvas-workflow.gif" alt="悬浮文字排版条、属性检查器与思维导图三种自动布局演示" width="100%" />
</div>

<br />

- **原生交互式思维导图（`M`）**
  - `Tab` 新增子节点、`⌘↩` 新增同级节点，思路不断线。
  - 一键切换 **左右平衡 / 右侧展开 / 向下组织架构** 三种自动布局，支持分支一键折叠（`+N` 徽章）与 Markdown 大纲导出。
- **可编辑结构表格（`G`）**
  - 双击单元格无边框直编，`Tab` / `⇧Tab` 连续跳转（末格自动加行），拖拽竖线自由调列宽。
  - 复制任意 **Markdown 表格** 在画布 `⌘V` 粘贴，瞬间生成可编辑交互表格，亦支持一键导出回 Markdown。
- **直观文字与悬浮排版**
  - 支持直接拖拽画文本框、双击任意图形编辑文字；选中即浮现顶部 **Liquid Glass 排版条**（字号 `A- / A+`、加粗、字体、对齐、颜色），拖动纯文本框四角可直接缩放字号。

---

## AI 原生、画廊与毫秒级拼音搜索

从灵感到成图、从几张草稿到上百份架构文档，一切都在本地毫秒级响应。

<div align="center">
  <img src="docs/assets/ai-search-gallery.gif" alt="画廊文件夹、拼音首字母搜索、AI & Skills 工作室、Mermaid 双向编辑与 ⌘K 命令面板" width="100%" />
</div>

<br />

- **AI & Skills 架构工作室（`⇧⌘A`）**
  - **四大模式**：一句话生成 **架构图**、**思维导图**、**数据表格**，以及对现有画布进行局部增删改的 **精准改图**（所有改动可单步 `⌘Z` 撤销）。
  - **可叠加 `SKILL.md` 技能体系**：内置云原生架构师、AI Agent & RAG 蓝图、产品流程图、数据库 ER、Apple 原生架构、故障排查等 8 套专业技能，支持随时新建或导入 Markdown Skill 沉淀团队画图规范。
  - **灵活模型接入**：支持 DeepSeek、Apple Intelligence 端侧模型、任意 OpenAI 兼容接口（自动补全 `/v1`）及免密钥本地 **Ollama**，设置内支持一键「测试连接」。
- **视觉画廊与本地文件夹（`⇧⌘O`）**
  - 所见即所得实时缩略图画廊，直接映射 `~/Documents/Noda/` 下的真实嵌套文件夹，支持置顶、移动分类与副本复制；随时可用 Finder、Git 或 iCloud 自由管理备份。
- **毫秒级全栈拼音搜索（`⌘F`）& 系统 Spotlight**
  - 支持 **中文全拼与拼音首字母**（输入 `jg` 秒中「架构」、`swdt` 秒中「思维导图」）、多词组合、`#标签`、`@角色` 筛选与画廊跨画板全文穿透检索。
  - 画板保存自动同步 macOS **Spotlight**，系统 `⌘Space` 也能直达对应画板。
- **开放格式，拒绝锁定**
  - 内置 **Mermaid 双向工作室（`⇧⌘M`）**，代码与画布自由互转。
  - 原生导入/导出 **Excalidraw（`.excalidraw`）**、矢量 **SVG** 与 **2× 高清 PNG**（支持 `⇧⌘C` 一键复制高清图到剪贴板）。

---

## 为什么选择诺达画板

| 特性 | 诺达画板（Noda） | Excalidraw | Draw.io | Apple 无边记 |
| :--- | :---: | :---: | :---: | :---: |
| **纯原生 macOS 性能（零 Electron）** | ✅ Swift 原生 | ❌ Web / PWA | ❌ Electron / Web | ✅ 原生 |
| **手绘质感 ↔ 精准架构一键切换** | ✅ 双引擎 | 仅手绘 | 仅架构 | ❌ |
| **原生思维导图（多布局）& 交互表格** | ✅ 深度原生 | ❌ | 部分支持 | ❌ |
| **真实本地文件夹 + 缩略图画廊** | ✅ 本地优先 | 需手动管理 | 需手动管理 | 仅 iCloud |
| **中文拼音全文秒搜 + Spotlight** | ✅ 毫秒跨画板 | ❌ | ❌ | 基础搜索 |
| **AI Skills 生成 + 精准局部改图** | ✅ 原生内置 | 基础文生图 | ❌ | ❌ |
| **Mermaid & Excalidraw 双向互通** | ✅ 均支持 | 仅单向导入 | 部分支持 | ❌ |
| **开源 & 永久免费** | ✅ MIT 开源 | ✅ MIT | ✅ Apache-2.0 | 免费闭源 |

---

## 安装与使用

> **系统要求**：macOS 26.0+ · Apple Silicon（M 系列芯片）

### 方式一：Homebrew 安装（推荐）

```bash
brew install --cask woodti/tap/noda
```

### 方式二：直接下载安装包

前往 [官网下载页](https://woodui.com/noda/download/) 或 [GitHub Releases](https://github.com/woodti/noda/releases/latest) 下载最新的 `Noda-x.y.z-arm64.dmg`（已通过 Apple Developer ID 签名与公证，无拦截弹窗），双击后将 **Noda.app**（中文系统自动显示为 **诺达画板**）拖入 **Applications** 即可使用；Spotlight 搜 `noda` 或 `诺达画板` 均可直接唤起，也支持从 Finder 双击直接打开 `.noda` / `.excalidraw` 文件。

### 方式三：从源码编译运行

```bash
git clone https://github.com/woodti/noda.git
cd noda
swift run Noda
```

如需构建可分发的 `.app` 或 `.dmg`：

```bash
./scripts/build-app.sh
open dist/Noda.app
```

### 配置 AI（可选）

不配置任何密钥即可离线使用全部画布、思维导图、表格、画廊与搜索功能。如需启用 AI 生成与精准改图：

1. 在 `~/.env` 中添加密钥（仅本机运行时读取，不上传任何无关数据）：
   ```bash
   DEEPSEEK_API="sk-your-key"
   ```
2. 或按 `⌘,` 打开设置窗口，切换为 **Apple Intelligence 端侧模型**、任意 **OpenAI 兼容接口** 或免密钥本地 **Ollama**，点击「测试连接」即可验证。

> 更多图文教程请查阅在线使用手册：[https://woodui.com/noda/docs/](https://woodui.com/noda/docs/)

---

## 常用快捷键

<details>
<summary>点击展开完整键盘操作速查表</summary>

| 分类 | 快捷键 | 功能 |
| :--- | :--- | :--- |
| **画布导航** | `Space + 拖拽` / 双指滑动 | 平移无限画布 |
| | `⌘0` / `⌘1` | 重置缩放 / 适配全部内容 |
| | `⌘T` | 新建画布分页 |
| **核心工具** | `V` / `H` | 选择工具 / 抓手平移 |
| | `R` / `U` / `O` / `D` / `B` | 矩形 / 圆角卡片 / 椭圆 / 菱形 / 数据库 |
| | `A` / `L` / `P` / `T` | 箭头连线 / 直线 / 自由画笔 / 文本框 |
| | `N` / `M` / `G` / `F` | 便签 / 思维导图 / 可编辑表格 / 分组框 |
| **导图与表格** | `Tab` / `⌘↩` | 导图新增子节点 / 同级节点（表格内跳转单元格） |
| **搜索与效率** | `⌘F` | 毫秒级全栈搜索（支持拼音、`#标签`、`@角色`） |
| | `⌘K` | 聚焦风格命令面板 |
| | `⇧⌘O` | 打开画廊与文件夹总览 |
| | `⇧⌘A` / `⇧⌘M` | 打开 AI & Skills 工作室 / Mermaid 双向工作室 |
| **分享与导出** | `⇧⌘C` | 复制 2× 高清 PNG 到剪贴板 |
| | `⌘,` | 打开应用设置 |

</details>

---

## 致谢

本项目分享于 [LINUX DO](https://linux.do/) —— 真诚、友善、团结、专业的技术社区。

诺达画板（Noda）以纯 Swift 零第三方依赖原生构建，在交互理念、渲染风格与开放格式互通上深受以下优秀开源项目启发与支持，特此致谢：

- [Excalidraw](https://github.com/excalidraw/excalidraw) & [Rough.js](https://github.com/rough-stuff/rough) — 启发了手绘笔触渲染质感，并兼容 `.excalidraw` 开放文件双向读写
- [Draw.io (diagrams.net)](https://github.com/jgraph/drawio) — 启发了精准架构矢量风格、正交路由连线与多分页工作簿体验
- [tldraw](https://github.com/tldraw/tldraw) — 启发了轻盈流畅的无限画布交互与本地优先理念
- [Mermaid](https://github.com/mermaid-js/mermaid) — 启发了流程图与思维导图的文本 ↔ 画布双向转换能力
- [Homebrew](https://github.com/Homebrew/brew) — 提供简洁顺滑的 macOS 一键安装与分发体验

## 参与贡献与开源协议

- 欢迎提交 [Issue](https://github.com/woodti/noda/issues) 反馈建议、提交 Pull Request，或分享你编写的架构/产品 `SKILL.md` 技能模板。
- 想了解内部模块与数据格式设计，可阅读 [架构文档](docs/ARCHITECTURE.md)。
- 本项目基于 [MIT License](LICENSE) 开源。

<div align="center">
  <br />
  <sub>如果诺达画板帮你画出了一张满意的架构图或导图，欢迎点一个 <b>⭐ Star</b> 支持纯原生 macOS 开源软件！</sub>
</div>

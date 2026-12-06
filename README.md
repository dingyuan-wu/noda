# 诺达画板（Noda）

**一句话定位**：专为 macOS 26+ 打造的纯 Swift 原生、本地优先、AI 原生无限白板与架构画图工具。

## 产品决策

- **开源协议**：开源（MIT License）
- **分发方式**：GitHub Release DMG（带 Applications 快捷方式）+ Homebrew（`woodti/homebrew-tap`）
- **收费方式**：永久免费开源
- **反馈渠道**：GitHub Issues（内置在 `⌘,` 设置 → 关于与反馈）

## 核心特性

- **双风格原生渲染引擎**：一键切换 **Excalidraw 手绘质感**（确定性种子双笔触 + 斜线填充 + SF Pro Rounded）与 **Draw.io 精准架构风**（锐利矢量 + 90° 正交路由）。
- **画廊与嵌套文件夹管理（`⇧⌘O`）**：类似 Apple Freeform 的视觉缩略图画廊，支持在 `~/Documents/Noda/` 下创建真实嵌套文件夹、画板置顶、移动分类、副本复制与实时缓存缩略图。
- **原生交互式思维导图（`M`）与可编辑表格（`G`）**：
  - 导图支持 `Tab` 新增子节点、`⌘↩` 同级节点、左右平衡/右侧/向下组织三种自动布局、分支折叠（`+N` 徽章）与 Markdown 大纲导出。
  - 表格支持双击单元格无边框编辑、`Tab` / `Shift+Tab` 跳转（末尾自动加行）、拖动竖线调列宽、底边/右边 `+` 快捷加行列、粘贴 Markdown 表格秒生成与双向导出。
- **画布背景与主题工作室**：暖纸白、纯净白、护眼青、晴空蓝、工程蓝图、暗夜深空、跟随系统 + 自定义取色器；支持点阵、工程主次方格、30° 等距网格、横线、纯色 5 种底纹。
- **AI 原生与 Skills 工作室（`⇧⌘A`）**：
  - 支持 **DeepSeek Flash（`deepseek-flash`）**、**Apple Intelligence 端侧 `FoundationModels`** 与自定义 OpenAI-Compatible 接口；密钥仅在运行时从 `~/.env` 或 `./.env` 读取（绝不写入源码）。
  - 支持多选叠加 **Markdown `SKILL.md` 技能**（内置 8 套专业 Skill + 自定义/导入）与自定义全局 System Prompt。
  - 四大生成模式：**架构图 / 思维导图 / 表格 / 精准改图（Surgical Patch）**——基于 Token 优化的 `BoardSemanticSnapshot` 与 10 种原子 `CanvasOperation` 补丁协议，单步可撤销。
- **毫秒级全栈搜索与系统 Spotlight 集成**：
  - 常驻增量内存索引（`BoardSearchIndex`），彻底脱离大图片资产、打字零磁盘 I/O；
  - 支持**中文全拼与首字母**（如 `swdt` 命中「思维导图」）、空格多词 AND、`#标签`、`@角色` 语法、分类筛选胶囊（全部 / 图形 / 导图 / 表格 / 备注）、命中关键词高亮与 `↑↓↵` 全键盘跳转；
  - **画廊全文搜索**直接穿透检索所有画板内的节点、表格与备注并在卡片上显示命中片段；保存画板自动同步 macOS **CoreSpotlight**，系统 `⌘Space` 也能搜到画板。
- **全键盘效率与开放格式**：`⌘K` 命令面板、标准 `⌘,` 设置窗口、`.noda` Schema v3（含 SHA-256 资产去重与 `metadata` 扩展）、双向 `.excalidraw` / Mermaid / SVG / 2× PNG 导出。

## 快速开始

- 环境要求：macOS 26.0+、Apple Silicon（arm64）、Swift 6.2+

```bash
# 运行核心单元测试
swift test

# 开发模式运行
swift run Noda

# 打包并自动签名 .app（有 Developer ID 自动启用 Hardened Runtime，否则 ad-hoc）
./scripts/build-app.sh
open dist/Noda.app

# 打包带 Applications 快捷方式的发布 DMG
VERSION=0.1.0 ./scripts/build-dmg.sh
```

## AI 密钥配置

在 `~/.env` 或项目目录 `./.env` 中配置：

```bash
DEEPSEEK_API="sk-..."
```

## 架构与数据格式

详细设计请阅读 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

# Noda Architecture & Data Model (Schema v3)

Noda is cleanly split into two Swift packages/targets:

- **`NodaCore`**: Platform-independent document schema, rendering engine, spatial index, Mermaid/Markdown codecs, Skills library, and AI Surgical Patch protocol.
- **`Noda`**: macOS 26+ native UI (`SwiftUI` Liquid Glass HUD + `AppKit` 120Hz `NSView` infinite canvas).

## 1. Document Schema v3 (Extensible & Backward Compatible)

`BoardDocument` (`schemaVersion = 3`) cleanly decodes legacy v1 (single-page) and v2 (inline image) `.noda` JSON files automatically:

- **`pages: [BoardPage]`**: Multi-page workspace tabs inside one portable `.noda` file.
- **`assets: [UUID: BoardAsset]`**: Content-addressed (SHA-256 deduplicated) binary asset store inspired by tldraw & Excalidraw. Images are stored once per document and referenced by `element.assetID`, keeping Undo snapshots lightweight and AI context free of base64 blobs.
- **`metadata: [String: JSONValue]`**: Strongly-typed recursive JSON extension bag on both `BoardDocument` and `CanvasElement`, enabling future plugins, Skills, and MCP tools to persist structured data without schema migrations.
- **Rich Semantic Fields on `CanvasElement`**:
  - `semanticRole: SemanticRole?` (`client`, `gateway`, `service`, `database`, `cache`, `queue`, `aiAgent`, `decision`, `group`, `topic`, `dataTable`, `note`, ...)
  - `notes: String` (hidden/collapsible spec notes, searchable via `⌘F` and readable by AI)
  - `linkURL: String?` (clickable external/doc link)
  - `tableData: TableData?` (rows, custom `columnWeights`, header/stripe toggles)
  - `mindMapParentID / mindMapLevel / isMindMapCollapsed / mindMapLayout`

## 2. Performance, Search & History Primitives

- **`SpatialGridIndex`**: Uniform spatial hash grid (`256 pt` cells) supporting $O(k)$ point/rect queries for multi-thousand-element boards.
- **`BoardSearchIndex` + `SpotlightIndexer`**: Asset-free incremental in-memory search index (single-board `upsert`/`remove`, zero disk re-decoding on keystrokes) supporting multi-word AND queries, Chinese full Pinyin & initials via `CFStringTransform`, `#tag` & `@role` structured filters, relevance ranking, Gallery full-content matching, and automatic macOS `CoreSpotlight` sync.
- **`HistoryManager`**: Stores asset-free `HistorySnapshot` records with named action labels (e.g. `撤销 新增 Redis 缓存并创建指标表`) so Undo/Redo never duplicates image bytes.

## 3. AI-Native Protocol (`CanvasAIProtocol`)

Designed to power both Noda's built-in AI Studio (`DeepSeek Flash` / `Apple Intelligence` / OpenAI-Compatible) and future **MCP Servers & CLIs**:

1. **`BoardSemanticSnapshot`**: Compresses the active page into a token-efficient JSON graph with short deterministic refs (`n1`, `t1`, `m1`, `e1`) mapped bidirectionally to real element UUIDs.
2. **`CanvasPatchBatch` (`CanvasOperation`)**: 10 atomic surgical operations (`createNode` with relative placement `near`/`placement`, `updateNode`, `deleteNode`, `connect`, `createMindMap`, `addMindMapChildren`, `createTable`, `updateTableCell`, `groupInFrame`, `setBoardStyle`).
3. **`CanvasPatchEngine`**: Applies an entire AI/MCP patch batch deterministically inside a **single named Undo transaction** without disturbing unrelated canvas layout.

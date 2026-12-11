import Foundation
import Testing
@testable import NodaCore

@Suite("NodaCore Engine Tests")
struct NodaCoreTests {
    @Test("BoardDocument v2 multi-page JSON round-trip preserves pages, themes, and elements")
    func boardJSONRoundTrip() throws {
        var original = BoardDocument.sampleWelcomeBoard()
        original.themePreset = .blueprint
        original.background = .isometric
        original.gridOpacity = 0.30

        let data = try original.encodeJSON()
        let decoded = try BoardDocument.decodeJSON(from: data)

        #expect(decoded.id == original.id)
        #expect(decoded.title == original.title)
        #expect(decoded.pages.count == 2)
        #expect(decoded.themePreset == .blueprint)
        #expect(decoded.background == .isometric)
        #expect(decoded.elements.count == original.elements.count)
        #expect(decoded.resolvedBackgroundColor(systemDarkMode: false).isDarkColor)
    }

    @Test("BoardDocument v1 legacy single-page JSON decodes cleanly into pages")
    func legacyV1Decode() throws {
        let legacyJSON = """
        {
          "schemaVersion": 1,
          "id": "11111111-2222-3333-4444-555555555555",
          "title": "Legacy Board",
          "renderStyle": "sketchy",
          "background": "dots",
          "gridSize": 24,
          "snapToGrid": false,
          "elements": [
            {
              "id": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
              "kind": "rectangle",
              "frame": { "x": 10, "y": 20, "width": 120, "height": 60 },
              "text": "Legacy Node"
            }
          ],
          "viewport": { "offset": { "x": 0, "y": 0 }, "zoom": 1.0 }
        }
        """
        let doc = try BoardDocument.decodeJSON(from: Data(legacyJSON.utf8))
        #expect(doc.pages.count == 1)
        #expect(doc.elements.count == 1)
        #expect(doc.elements.first?.text == "Legacy Node")
    }

    @Test("Excalidraw bidirectional import and export")
    func excalidrawInterop() throws {
        let board = BoardDocument.sampleWelcomeBoard()
        let data = try ExcalidrawCodec.exportData(from: board)
        let imported = try ExcalidrawCodec.importDocument(from: data, title: "RoundTrip")

        #expect(imported.title == "RoundTrip")
        #expect(imported.elements.count == board.elements.count)
        #expect(imported.elements.contains { $0.text.contains("Noda Canvas Engine") })
    }

    @Test("RoughEngine generates deterministic paths for same seed")
    func roughEngineDeterminism() {
        let el = CanvasElement(
            kind: .rectangle,
            frame: Rect2D(x: 10, y: 20, width: 160, height: 80),
            seed: 424242
        )
        let p1 = RoughEngine.shapeStrokePath(for: el, documentStyle: .sketchy)
        let p2 = RoughEngine.shapeStrokePath(for: el, documentStyle: .sketchy)

        #expect(p1.boundingBox == p2.boundingBox)
        #expect(!p1.isEmpty)

        let arch = RoughEngine.shapeStrokePath(for: el, documentStyle: .architectural)
        #expect(abs(arch.boundingBox.width - 160) < 0.01)
        #expect(abs(arch.boundingBox.height - 80) < 0.01)
    }

    @Test("Mermaid parser handles subgraphs, shapes, labels, and round-trip export")
    func mermaidBidirectional() {
        let source = """
        ```mermaid
        flowchart LR
            subgraph Edge
                C(macOS Client) --> G[API Gateway]
            end
            G -->|auth| D{Valid Token?}
            D -->|Yes| DB[(PostgreSQL)]
            D -.->|No| E((401 Reject))
        ```
        """
        let parsed = MermaidEngine.parse(source)
        #expect(parsed.direction == .leftRight)
        #expect(parsed.nodes.count == 5)
        #expect(parsed.edges.count == 4)
        #expect(parsed.subgraphs == ["Edge"])
        #expect(parsed.nodes.first { $0.key == "D" }?.kind == .diamond)
        #expect(parsed.nodes.first { $0.key == "DB" }?.kind == .database)
        #expect(parsed.nodes.first { $0.key == "E" }?.kind == .ellipse)

        let elements = MermaidEngine.generateElements(from: source, renderStyle: .architectural)
        #expect(elements.contains { $0.kind == .frame && $0.text == "Edge" })
        #expect(elements.filter { $0.kind.isConnector }.count == 4)

        let doc = BoardDocument(title: "MermaidTest", elements: elements)
        let exported = MermaidEngine.export(document: doc)
        #expect(exported.contains("flowchart"))
        #expect(exported.contains("API Gateway"))
        #expect(exported.contains("PostgreSQL"))
        #expect(exported.contains("-.->"))
    }

    @Test("DiagramSkill Markdown round-trip and SkillLibrary persistence")
    func diagramSkillMarkdownAndLibrary() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noda-skills-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let library = SkillLibrary(skillsDirectory: tmpDir)
        let custom = DiagramSkill(
            id: "custom-k8s",
            name: "K8s 集群架构师",
            icon: "server.rack",
            category: .architecture,
            summary: "绘制 Kubernetes Pod/Ingress/Service 拓扑图",
            instructions: "Always group Pods inside Deployment subgraphs.",
            promptTemplate: "画一个多可用区 K8s 集群部署图",
            preferredStyle: .architectural,
            isBuiltIn: false
        )

        let savedURL = try library.saveSkill(custom)
        let raw = try String(contentsOf: savedURL, encoding: .utf8)
        let parsed = DiagramSkill.fromMarkdown(raw, fileURL: savedURL)

        #expect(parsed.id == "custom-k8s")
        #expect(parsed.name == "K8s 集群架构师")
        #expect(parsed.preferredStyle == .architectural)
        #expect(parsed.instructions.contains("Deployment subgraphs"))
        #expect(parsed.promptTemplate == "画一个多可用区 K8s 集群部署图")

        let all = library.loadAllSkills()
        #expect(all.count >= DiagramSkill.builtInSkills.count + 1)

        let composed = AIDiagramService.composeSystemPrompt(base: "BASE PROMPT", activeSkills: [parsed])
        #expect(composed.contains("BASE PROMPT"))
        #expect(composed.contains("K8s 集群架构师"))
        #expect(composed.contains("Deployment subgraphs"))
    }

    @Test("EnvConfigLoader reads quoted DEEPSEEK_API keys safely")
    func envConfigLoaderParsing() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("noda-test-\(UUID().uuidString).env")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try """
        # comment
        DEEPSEEK_API="sk-test-token-123"
        export CUSTOM_MODEL='deepseek-flash'
        """.write(to: tmp, atomically: true, encoding: .utf8)

        let parsed = EnvConfigLoader.loadDotEnv(at: tmp)
        #expect(parsed["DEEPSEEK_API"] == "sk-test-token-123")
        #expect(parsed["CUSTOM_MODEL"] == "deepseek-flash")
    }

    @Test("Connector bindings, orthogonal routing, and endpoint handle hit-testing")
    func connectorBindingsAndEndpoints() {
        let a = CanvasElement(kind: .rectangle, frame: Rect2D(x: 0, y: 0, width: 100, height: 60), zIndex: 1)
        let b = CanvasElement(kind: .rectangle, frame: Rect2D(x: 300, y: 120, width: 100, height: 60), zIndex: 2)
        let arrow = CanvasElement(
            kind: .arrow,
            frame: .zero,
            points: [.zero, .zero],
            zIndex: 3,
            startBinding: ElementBinding(elementID: a.id, anchor: .right),
            endBinding: ElementBinding(elementID: b.id, anchor: .left),
            routing: .orthogonal
        )
        let doc = BoardDocument(elements: [a, b, arrow])
        let pts = CanvasGeometryEngine.resolvedConnectorPoints(for: arrow, in: doc)

        #expect(pts.count == 4)
        #expect(pts.first == Point2D(x: 100, y: 30))
        #expect(pts.last == Point2D(x: 300, y: 150))

        #expect(CanvasGeometryEngine.hitTestConnectorEndpoint(point: Point2D(x: 101, y: 31), connector: arrow, in: doc, zoom: 1.0) == .start)
        #expect(CanvasGeometryEngine.hitTestConnectorEndpoint(point: Point2D(x: 299, y: 149), connector: arrow, in: doc, zoom: 1.0) == .end)
    }

    @Test("SVG and PNG renderer succeed across Paper and Blueprint themes")
    func svgAndPNGRenderThemes() {
        var doc = BoardDocument.sampleWelcomeBoard()
        let svg = SVGExporter.exportSVG(for: doc)
        #expect(svg.contains("<svg"))
        #expect(svg.contains("#FAF7F2"))

        doc.themePreset = .blueprint
        doc.background = .grid
        let png = CanvasRenderer.renderPNGData(for: doc, scale: 1.0)
        #expect(png != nil)
        #expect((png?.count ?? 0) > 1000)
    }

    @Test("BoardStore pages, grouping, distribution, undo/redo, style toggle, and cross-board search")
    @MainActor
    func storeFullWorkflow() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noda-ws-\(UUID().uuidString)", isDirectory: true)
        let tmpSkills = tmpDir.appendingPathComponent("Skills", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let ws = WorkspaceManager(rootURL: tmpDir)
        let store = BoardStore(workspace: ws, skillLibrary: SkillLibrary(skillsDirectory: tmpSkills), loadInitialWorkspace: false)

        // Multi-page test
        store.addPage(name: "后端架构")
        #expect(store.document.pages.count == 3)

        let n1 = CanvasElement(kind: .rectangle, frame: Rect2D(x: 0, y: 0, width: 100, height: 60), text: "Gateway")
        let n2 = CanvasElement(kind: .rectangle, frame: Rect2D(x: 80, y: 0, width: 100, height: 60), text: "Kafka Event Bus", tags: ["messaging"])
        let n3 = CanvasElement(kind: .rectangle, frame: Rect2D(x: 400, y: 0, width: 100, height: 60), text: "Postgres")
        store.addElement(n1)
        store.addElement(n2)
        store.addElement(n3)

        // Distribute horizontally
        store.selectedIDs = [n1.id, n2.id, n3.id]
        store.distributeSelected(.horizontal)
        let movedN2 = store.document.element(withID: n2.id)!
        #expect(abs(movedN2.frame.midX - 250.0) < 0.5)

        // Grouping expands selection
        store.groupSelectedElements()
        store.selectedIDs.removeAll()
        store.selectElementExpandingGroup(n1.id, additive: false)
        #expect(store.selectedIDs == Set([n1.id, n2.id, n3.id]))

        // Cross-board & cross-page search
        store.saveCurrentBoard(silent: true)
        store.searchQuery = "Kafka"
        #expect(store.searchMatches == [n2.id])
        #expect(store.crossBoardHits.contains { $0.snippet.contains("Kafka") && $0.pageName == "后端架构" })

        // Dual style switch + undo/redo
        store.setRenderStyle(.architectural)
        #expect(store.document.renderStyle == .architectural)
        store.undo()
        #expect(store.document.renderStyle == .sketchy)
        store.redo()
        #expect(store.document.renderStyle == .architectural)
    }

    @Test("MindMap tree creation, Tab-child/sibling, collapse, layout switch, and Mermaid mindmap import")
    @MainActor
    func mindMapWorkflow() {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noda-mm-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let store = BoardStore(workspace: WorkspaceManager(rootURL: tmpDir), skillLibrary: SkillLibrary(skillsDirectory: tmpDir), loadInitialWorkspace: false)
        store.document.elements.removeAll()

        let rootID = store.insertMindMap(at: Point2D(x: 400, y: 300), rootTitle: "产品规划", branches: ["Q1", "Q2"])!
        #expect(store.document.elements.filter { $0.kind == .mindMapNode }.count == 3)

        let q1 = store.document.elements.first { $0.text == "Q1" }!
        let leafID = store.addMindMapChild(to: q1.id, text: "上线思维导图")!
        #expect(store.document.element(withID: leafID)?.mindMapLevel == 2)

        // Collapse hides descendants
        store.toggleMindMapCollapse(nodeID: q1.id)
        let hidden = MindMapLayoutEngine.hiddenNodeIDs(in: store.document.elements)
        #expect(hidden.contains(leafID))
        store.toggleMindMapCollapse(nodeID: q1.id)

        // Layout switch to downTree places children below root
        store.setMindMapLayout(.downTree, for: rootID)
        let rootAfter = store.document.element(withID: rootID)!
        let q1After = store.document.element(withID: q1.id)!
        #expect(q1After.frame.minY > rootAfter.frame.maxY)

        // Markdown outline export
        let outline = MindMapLayoutEngine.toMarkdownOutline(rootID: rootID, in: store.document.elements)
        #expect(outline.contains("# 产品规划"))
        #expect(outline.contains("- Q1"))
        #expect(outline.contains("  - 上线思维导图"))

        // Mermaid `mindmap` auto-detection
        let mermaidMM = """
        ```mermaid
        mindmap
          root((Noda))
            Canvas
              Sketchy
              Architectural
            AI
              DeepSeek Flash
        ```
        """
        let generated = MermaidEngine.generateElements(from: mermaidMM)
        #expect(generated.count == 6)
        #expect(generated.allSatisfy { $0.kind == .mindMapNode })
        #expect(generated.first?.text == "Noda")

        // Deleting a branch deletes its descendants cleanly
        store.selectedIDs = [q1.id]
        store.deleteSelectedElements()
        #expect(store.document.element(withID: q1.id) == nil)
        #expect(store.document.element(withID: leafID) == nil)
    }

    @Test("Table Markdown round-trip, cell hit-test, row/col ops, search, and SVG/PNG render")
    @MainActor
    func tableWorkflow() {
        let md = """
        | 引擎 | 速度 | 特点 |
        | --- | --- | --- |
        | DeepSeek Flash | 极快 | 性价比高 |
        | Apple Intelligence | 端侧 | 离线隐私 |
        """
        let parsed = TableData.fromMarkdown(md)
        #expect(parsed != nil)
        #expect(parsed?.rowCount == 3)
        #expect(parsed?.colCount == 3)
        #expect(parsed?.cell(row: 1, col: 0) == "DeepSeek Flash")
        #expect(parsed?.toMarkdown().contains("| DeepSeek Flash | 极快 | 性价比高 |") == true)

        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noda-tbl-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let store = BoardStore(workspace: WorkspaceManager(rootURL: tmpDir), skillLibrary: SkillLibrary(skillsDirectory: tmpDir), loadInitialWorkspace: false)
        store.document.elements.removeAll()

        let tblID = store.insertTable(at: Point2D(x: 300, y: 200), data: parsed!)
        store.addTableRow(elementID: tblID)
        store.addTableColumn(elementID: tblID)
        store.updateTableCell(elementID: tblID, row: 3, col: 3, value: "已验证")

        let el = store.document.element(withID: tblID)!
        #expect(el.tableData?.rowCount == 4)
        #expect(el.tableData?.colCount == 4)
        #expect(el.tableData?.cell(row: 3, col: 3) == "已验证")

        // Hit-test bottom-right cell
        let hitCell = CanvasGeometryEngine.tableCellAt(
            point: Point2D(x: el.frame.maxX - 8, y: el.frame.maxY - 8),
            in: el
        )
        #expect(hitCell?.row == 3 && hitCell?.col == 3)

        // Full-text search finds text inside table cells
        store.saveCurrentBoard(silent: true)
        store.searchQuery = "已验证"
        #expect(store.searchMatches == [tblID])
        #expect(store.crossBoardHits.contains { $0.snippet.contains("已验证") })

        // SVG & PNG rendering include table
        let svg = SVGExporter.exportSVG(for: store.document)
        #expect(svg.contains("DeepSeek Flash"))
        let png = CanvasRenderer.renderPNGData(for: store.document, scale: 1.0)
        #expect((png?.count ?? 0) > 1000)
    }

    @Test("Anchor port hit-test, rotation handle, and table column divider weights")
    func interactiveHandlesAndPorts() {
        let box = CanvasElement(kind: .rectangle, frame: Rect2D(x: 100, y: 100, width: 160, height: 80), rotation: 0.5)
        #expect(CanvasGeometryEngine.hitTestAnchorPort(point: Point2D(x: 260, y: 140), element: box, zoom: 1.0) == .right)
        #expect(CanvasGeometryEngine.hitTestAnchorPort(point: Point2D(x: 180, y: 100), element: box, zoom: 1.0) == .top)

        let rotPt = CanvasGeometryEngine.rotationHandlePosition(for: box.frame, zoom: 1.0)
        #expect(CanvasGeometryEngine.hitTestRotationHandle(point: rotPt, selectionRect: box.frame, zoom: 1.0))

        var tableData = TableData(rows: [["A", "B", "C"], ["1", "2", "3"]])
        tableData.columnWeights = [0.2, 0.5, 0.3]
        let tbl = CanvasElement(kind: .table, frame: Rect2D(x: 0, y: 0, width: 500, height: 100), tableData: tableData)
        let xs = CanvasGeometryEngine.tableColumnXs(for: tbl)
        #expect(abs(xs[1] - 100.0) < 0.5)
        #expect(abs(xs[2] - 350.0) < 0.5)
        #expect(CanvasGeometryEngine.hitTestTableColumnDivider(point: Point2D(x: 101, y: 50), tableElement: tbl, zoom: 1.0) == 1)
        #expect(CanvasGeometryEngine.hitTestTableColumnDivider(point: Point2D(x: 349, y: 50), tableElement: tbl, zoom: 1.0) == 2)
    }

    @Test("Schema v3 Asset Store deduplicates binaries, migrates legacy inline images, and persists JSONValue metadata")
    func assetStoreAndExtensibleMetadata() throws {
        var doc = BoardDocument(title: "AssetTest")
        let fakePNG = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4, 5])
        let id1 = doc.registerAsset(data: fakePNG, mimeType: "image/png", pixelWidth: 100, pixelHeight: 80)
        let id2 = doc.registerAsset(data: fakePNG, mimeType: "image/png", pixelWidth: 100, pixelHeight: 80)
        #expect(id1 == id2)
        #expect(doc.assets.count == 1)

        // Legacy inline image auto-migrates into asset store on decode
        let legacyImgEl = CanvasElement(
            kind: .image,
            frame: Rect2D(x: 0, y: 0, width: 200, height: 150),
            imageData: Data([9, 8, 7, 6]),
            semanticRole: .custom,
            notes: "架构截图说明",
            linkURL: "https://example.com/spec",
            metadata: [
                "plugin": .string("noda-mcp"),
                "priority": .int(1),
                "flags": .array([.bool(true), .string("verified")]),
            ]
        )
        doc.elements = [legacyImgEl]
        doc.metadata["repo"] = .string("noda-mac")

        let encoded = try doc.encodeJSON()
        let decoded = try BoardDocument.decodeJSON(from: encoded)
        #expect(decoded.schemaVersion == BoardDocument.currentSchemaVersion)
        #expect(decoded.metadata["repo"] == .string("noda-mac"))
        let restored = decoded.elements.first!
        #expect(restored.assetID != nil)
        #expect(restored.imageData == nil)
        #expect(decoded.resolvedImageData(for: restored) == Data([9, 8, 7, 6]))
        #expect(restored.notes == "架构截图说明")
        #expect(restored.metadata["plugin"] == .string("noda-mcp"))
    }

    @Test("SpatialGridIndex accurately queries 500-element canvas in O(k)")
    func spatialGridIndexAccuracy() {
        var els: [CanvasElement] = []
        for i in 0..<500 {
            let x = Double((i % 25) * 180)
            let y = Double((i / 25) * 140)
            els.append(CanvasElement(kind: .rectangle, frame: Rect2D(x: x, y: y, width: 120, height: 60)))
        }
        let index = SpatialGridIndex(elements: els, cellSize: 256)
        #expect(index.count == 500)

        let probe = els[137]
        let hits = index.query(point: probe.frame.center, radius: 4)
        #expect(hits.contains(probe.id))
        #expect(hits.count < 10)
    }

    @Test("CanvasAIProtocol builds token-efficient semantic snapshot and executes surgical Patch batch in one Undo transaction")
    @MainActor
    func aiSemanticSnapshotAndSurgicalPatch() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noda-patch-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let store = BoardStore(workspace: WorkspaceManager(rootURL: tmpDir), skillLibrary: SkillLibrary(skillsDirectory: tmpDir), loadInitialWorkspace: false)

        let built = CanvasAIProtocol.buildSnapshot(for: store.document)
        #expect(!built.snapshot.nodes.isEmpty)
        #expect(!built.snapshot.edges.isEmpty)
        let firstNodeRef = built.snapshot.nodes.first { $0.kind == "roundedRectangle" }!.ref

        let llmJSON = """
        ```json
        {
          "summary": "新增 Redis 缓存并创建指标表",
          "operations": [
            {
              "op": "createNode",
              "ref": "redis1",
              "kind": "database",
              "text": "Redis Cache",
              "role": "cache",
              "near": "\(firstNodeRef)",
              "placement": "below",
              "stroke": "red",
              "fill": "fillRed",
              "notes": "TTL 5分钟，降低 DB 读压"
            },
            {
              "op": "connect",
              "from": "\(firstNodeRef)",
              "to": "redis1",
              "label": "Cache Hit",
              "routing": "orthogonal"
            },
            {
              "op": "updateNode",
              "target": "\(firstNodeRef)",
              "notes": "已接入本地缓存降级"
            },
            {
              "op": "createTable",
              "ref": "kpi",
              "rows": [["指标", "目标"], ["P99 延迟", "< 20ms"]]
            },
            {
              "op": "updateTableCell",
              "target": "kpi",
              "row": 1,
              "col": 1,
              "value": "< 10ms"
            },
            {
              "op": "setBoardStyle",
              "theme": "blueprint",
              "renderStyle": "architectural"
            }
          ]
        }
        ```
        """

        let batch = try CanvasAIProtocol.decodePatchBatch(from: llmJSON)
        let initialCount = store.document.elements.count
        let report = store.applyAIPatch(batch: batch, refMap: built.refToUUID)

        #expect(report.appliedCount == 6)
        #expect(report.warnings.isEmpty)
        #expect(store.document.elements.count == initialCount + 3)
        #expect(store.document.themePreset == .blueprint)
        #expect(store.document.renderStyle == .architectural)
        #expect(store.document.elements.contains { $0.text == "Redis Cache" && $0.semanticRole == .cache && $0.notes.contains("TTL") })
        #expect(store.document.elements.contains { $0.kind == .table && $0.tableData?.cell(row: 1, col: 1) == "< 10ms" })
        #expect(store.undoActionName == "新增 Redis 缓存并创建指标表")

        // Search finds newly added AI notes too!
        store.searchQuery = "降级"
        #expect(!store.searchMatches.isEmpty)

        // Single Undo rolls back the entire 6-op AI patch cleanly!
        store.undo()
        #expect(store.document.elements.count == initialCount)
        #expect(store.document.themePreset == .paper)
        #expect(store.document.renderStyle == .sketchy)
    }

    @Test("WorkspaceManager nested folders, move/pin/duplicate, and cached thumbnails")
    @MainActor
    func foldersAndGalleryThumbnails() throws {
        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("noda-folders-\(UUID().uuidString)", isDirectory: true)
        let tmpCache = tmpRoot.appendingPathComponent(".cache", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let ws = WorkspaceManager(rootURL: tmpRoot, thumbnailCacheURL: tmpCache)
        let store = BoardStore(workspace: ws, skillLibrary: SkillLibrary(skillsDirectory: tmpRoot.appendingPathComponent("Skills")), loadInitialWorkspace: false)

        // Create nested folders
        store.createFolder(name: "系统架构")
        store.createFolder(name: "后端", parentPath: "系统架构")
        #expect(store.folders.count == 1)
        #expect(store.folders.first?.children.first?.relativePath == "系统架构/后端")

        // Create board directly inside nested folder
        store.createNewBoard(title: "支付链路", inFolder: "系统架构/后端")
        let paymentSummary = store.boards.first { $0.title == "支付链路" }!
        #expect(paymentSummary.folderPath == "系统架构/后端")

        // Pin + Duplicate + Move back to root
        store.togglePinBoard(paymentSummary)
        let pinned = store.boards.first { $0.title == "支付链路" }!
        #expect(pinned.isPinned)

        store.duplicateBoard(pinned)
        #expect(store.boards.contains { $0.title == "支付链路 副本" })

        store.moveBoard(pinned, toFolder: "")
        let moved = store.boards.first { $0.title == "支付链路" }!
        #expect(moved.folderPath == "")

        // Thumbnail rendering & disk cache
        let thumb1 = ws.thumbnailPNGData(for: moved)
        let thumb2 = ws.thumbnailPNGData(for: moved)
        #expect(thumb1 != nil && thumb1 == thumb2)
    }

    @Test("BoardSearchIndex supports Chinese Pinyin/initials, multi-word AND, #tag, @role, ranking, and Gallery content matching")
    @MainActor
    func advancedSearchEngine() {
        let py = PinyinHelper.pinyinForms(for: "思维导图")
        #expect(py.full == "siweidaotu")
        #expect(py.initials == "swdt")

        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("noda-search-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let ws = WorkspaceManager(rootURL: tmpRoot)
        let store = BoardStore(workspace: ws, skillLibrary: SkillLibrary(skillsDirectory: tmpRoot.appendingPathComponent("Skills")), loadInitialWorkspace: false)
        store.document.title = "订单系统架构"
        store.document.elements = [
            CanvasElement(
                kind: .roundedRectangle,
                frame: Rect2D(x: 0, y: 0, width: 160, height: 60),
                text: "支付网关服务",
                tags: ["core", "payment"],
                semanticRole: .gateway,
                notes: "支持灰度分流与熔断降级"
            ),
            CanvasElement(
                kind: .mindMapNode,
                frame: Rect2D(x: 200, y: 0, width: 140, height: 48),
                text: "思维导图规划",
                tags: ["plan"],
                semanticRole: .topic
            ),
            CanvasElement(
                kind: .table,
                frame: Rect2D(x: 0, y: 120, width: 320, height: 120),
                tags: ["metrics"],
                semanticRole: .dataTable,
                tableData: TableData(rows: [["中间件", "状态"], ["Kafka 重试队列", "已上线"]])
            ),
        ]
        store.saveCurrentBoard(silent: true)

        // 1. Pinyin full & initials search
        store.searchQuery = "swdt"
        #expect(store.searchHits.contains { $0.snippet.contains("思维导图规划") })

        store.searchQuery = "zhifuwangguan"
        #expect(store.searchHits.contains { $0.snippet.contains("支付网关服务") })

        // 2. Multi-word AND + #tag + @role structured search
        store.searchQuery = "熔断 #payment @gateway"
        #expect(store.searchHits.contains { $0.badge == "备注" && $0.snippet.contains("熔断") })

        // 3. Category filter (.table only)
        store.searchCategoryFilter = .table
        store.searchQuery = "Kafka"
        #expect(store.searchHits.count == 1)
        #expect(store.searchHits.first?.category == .table)
        #expect(store.searchHits.first?.snippet.contains("Kafka 重试队列") == true)

        // 4. Gallery full-content search finds board by hidden table cell!
        store.searchCategoryFilter = .all
        let galleryHits = store.gallerySearchMatches(for: "Kafka")
        let boardURL = store.currentFileURL!.standardizedFileURL
        #expect(galleryHits[boardURL] != nil)
        #expect(galleryHits[boardURL]?.badge == "表格")
    }

    @Test("UpdateChecker parses semantic versions and evaluates update availability")
    func updateCheckerSemantics() {
        #expect(AppVersion("v0.1.2")! > AppVersion("0.1.1")!)
        #expect(AppVersion("1.0.0")! > AppVersion("0.9.9")!)
        #expect(AppVersion("v0.1.1-beta") == AppVersion("0.1.1"))
        #expect(AppVersion("invalid") == nil)

        let url = URL(string: "https://github.com/woodti/noda/releases/tag/v0.2.0")!
        let newer = UpdateChecker.evaluate(currentVersion: "0.1.1", latestTag: "v0.2.0", releaseURL: url)
        #expect(newer == .updateAvailable(latestVersion: "0.2.0", releaseURL: url, releaseNotes: ""))

        let same = UpdateChecker.evaluate(currentVersion: "0.1.1", latestTag: "v0.1.1", releaseURL: url)
        #expect(same == .upToDate(currentVersion: "0.1.1"))
    }

    @Test("AIDiagramService normalizes OpenAI-compatible endpoints and detects localhost")
    func aiEndpointNormalization() {
        #expect(
            AIDiagramService.normalizedChatCompletionsEndpoint("https://api.example.com/v1")
                == "https://api.example.com/v1/chat/completions"
        )
        #expect(
            AIDiagramService.normalizedChatCompletionsEndpoint("http://localhost:11434/v1/")
                == "http://localhost:11434/v1/chat/completions"
        )
        #expect(
            AIDiagramService.normalizedChatCompletionsEndpoint("https://api.deepseek.com/chat/completions")
                == "https://api.deepseek.com/chat/completions"
        )
        #expect(AIDiagramService.isLocalEndpoint("http://localhost:11434/v1/chat/completions"))
        #expect(AIDiagramService.isLocalEndpoint("http://127.0.0.1:8080/v1"))
        #expect(!AIDiagramService.isLocalEndpoint("https://api.openai.com/v1/chat/completions"))
    }

    @Test("Excalidraw export embeds official repo URL and dark midnight hachure renders cleanly")
    func excalidrawURLAndDarkCanvasRender() throws {
        var doc = BoardDocument.sampleWelcomeBoard()
        let exported = try ExcalidrawCodec.exportData(from: doc)
        let jsonString = String(decoding: exported, as: UTF8.self)
        #expect(jsonString.contains("https://github.com/woodti/noda"))
        #expect(!jsonString.contains("noda-app"))

        doc.themePreset = .midnight
        doc.renderStyle = .sketchy
        let png = CanvasRenderer.renderPNGData(for: doc, scale: 1.0)
        #expect(png != nil && (png?.count ?? 0) > 1000)

        let darkIndigo = CanvasColor.indigo.readableCGColor(darkCanvas: true)
        let lightIndigo = CanvasColor.indigo.cgColor(darkCanvas: false)
        #expect((darkIndigo.components?[0] ?? 0) > (lightIndigo.components?[0] ?? 0))
    }

    @Test("Vertical text alignment renders cleanly across CanvasRenderer, SVGExporter, and ExcalidrawCodec")
    func verticalTextAlignmentAndExcalidrawRoundTrip() throws {
        let topBox = CanvasElement(
            kind: .rectangle,
            frame: Rect2D(x: 40, y: 40, width: 220, height: 180),
            text: "Top Header",
            textVerticalAlignment: .top,
            textColor: .ink,
            strokeColor: .indigo,
            fillColor: .fillBlue
        )
        let midBox = CanvasElement(
            kind: .rectangle,
            frame: Rect2D(x: 300, y: 40, width: 220, height: 180),
            text: "Mid Label",
            textVerticalAlignment: .middle,
            strokeColor: .teal,
            fillColor: .fillTeal
        )
        let botBox = CanvasElement(
            kind: .rectangle,
            frame: Rect2D(x: 560, y: 40, width: 220, height: 180),
            text: "Bottom Footer",
            textVerticalAlignment: .bottom,
            strokeColor: .purple,
            fillColor: .fillPurple
        )

        let doc = BoardDocument(title: "VerticalAlign", elements: [topBox, midBox, botBox])
        let png = CanvasRenderer.renderPNGData(for: doc, scale: 1.0)
        #expect(png != nil && (png?.count ?? 0) > 1000)

        // SVG y-coordinates must strictly satisfy top < middle < bottom
        let svg = SVGExporter.exportSVG(for: doc)
        func extractTextY(_ label: String) -> Double? {
            let pattern = #"y="([0-9.]+)"[^>]*>"# + NSRegularExpression.escapedPattern(for: label)
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: svg, range: NSRange(svg.startIndex..., in: svg)),
                  let range = Range(match.range(at: 1), in: svg) else { return nil }
            return Double(svg[range])
        }
        let yTop = try #require(extractTextY("Top Header"))
        let yMid = try #require(extractTextY("Mid Label"))
        let yBot = try #require(extractTextY("Bottom Footer"))
        #expect(yTop < yMid)
        #expect(yMid < yBot)

        // Excalidraw bidirectional verticalAlign preservation
        let exData = try ExcalidrawCodec.exportData(from: doc)
        let imported = try ExcalidrawCodec.importDocument(from: exData, title: "Reimported")
        #expect(imported.elements.first { $0.text == "Top Header" }?.textVerticalAlignment == .top)
        #expect(imported.elements.first { $0.text == "Mid Label" }?.textVerticalAlignment == .middle)
        #expect(imported.elements.first { $0.text == "Bottom Footer" }?.textVerticalAlignment == .bottom)
    }

    @Test("Forward-compatible schema preserves unknown future element kinds, nested groupIDs, parentID, textColor, and page metadata")
    @MainActor
    func forwardCompatibleSchemaAndNestedGroups() throws {
        let legacyGroupID = UUID()
        let parentFrameID = UUID()
        let pageID = UUID()
        let docID = UUID()
        let knownElID = UUID()

        let futureJSON = """
        {
          "schemaVersion": 4,
          "id": "\(docID.uuidString)",
          "title": "Future Board",
          "renderStyle": "futureWatercolor",
          "background": "hexGrid",
          "themePreset": "hologram",
          "activePageID": "\(pageID.uuidString)",
          "pages": [
            {
              "id": "\(pageID.uuidString)",
              "name": "Page 1",
              "metadata": { "slideIndex": 1, "speakerNote": "Demo" },
              "viewport": { "offset": { "x": 0, "y": 0 }, "zoom": 1.0 },
              "elements": [
                {
                  "id": "\(knownElID.uuidString)",
                  "kind": "rectangle",
                  "frame": { "x": 10, "y": 20, "width": 160, "height": 90 },
                  "text": "Legacy Grouped Node",
                  "groupID": "\(legacyGroupID.uuidString)",
                  "parentID": "\(parentFrameID.uuidString)",
                  "textColor": { "hex": "#1E1E24" },
                  "semanticRole": "quantumRouter",
                  "fillStyle": "watercolor"
                },
                {
                  "id": "\(UUID().uuidString)",
                  "kind": "codeBlock3D",
                  "frame": { "x": 200, "y": 20, "width": 240, "height": 120 },
                  "code": "print('future')"
                }
              ]
            }
          ]
        }
        """

        let decoded = try BoardDocument.decodeJSON(from: Data(futureJSON.utf8))
        #expect(decoded.renderStyle == .sketchy)
        #expect(decoded.background == .dots)
        #expect(decoded.themePreset == .paper)
        #expect(decoded.pages.count == 1)
        #expect(decoded.pages[0].metadata["speakerNote"]?.stringValue == "Demo")
        #expect(decoded.pages[0].elements.count == 1)
        #expect(decoded.pages[0].unknownElements.count == 1)

        let el = decoded.pages[0].elements[0]
        #expect(el.textVerticalAlignment == .middle)
        #expect(el.textColor?.hex == "#1E1E24")
        #expect(el.groupIDs == [legacyGroupID])
        #expect(el.groupID == legacyGroupID)
        #expect(el.parentID == parentFrameID)
        #expect(el.semanticRole == nil)
        #expect(el.fillStyle == .hachure)

        // Round-trip save must NOT lose the future unknown element!
        let reencoded = try decoded.encodeJSON()
        let reencodedStr = String(decoding: reencoded, as: UTF8.self)
        #expect(reencodedStr.contains("codeBlock3D"))
        let redecoded = try BoardDocument.decodeJSON(from: reencoded)
        #expect(redecoded.pages[0].unknownElements.count == 1)

        // Nested group / ungroup in BoardStore peels one level at a time
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noda-groups-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let store = BoardStore(workspace: WorkspaceManager(rootURL: tmpDir))
        let a = CanvasElement(kind: .rectangle, frame: Rect2D(x: 0, y: 0, width: 80, height: 50), text: "A")
        let b = CanvasElement(kind: .rectangle, frame: Rect2D(x: 100, y: 0, width: 80, height: 50), text: "B")
        let c = CanvasElement(kind: .rectangle, frame: Rect2D(x: 200, y: 0, width: 80, height: 50), text: "C")
        store.document.elements = [a, b, c]

        store.selectedIDs = [a.id, b.id]
        store.groupSelectedElements()
        let innerGid = store.document.element(withID: a.id)?.groupID
        #expect(innerGid != nil)

        store.selectedIDs = [a.id, b.id, c.id]
        store.groupSelectedElements()
        #expect(store.document.element(withID: a.id)?.groupIDs.count == 2)
        #expect(store.document.element(withID: c.id)?.groupIDs.count == 1)

        // Ungrouping peels only the outer group, preserving inner A+B group!
        store.ungroupSelectedElements()
        #expect(store.document.element(withID: a.id)?.groupIDs == [innerGid!])
        #expect(store.document.element(withID: c.id)?.groupIDs.isEmpty == true)
    }
}

//
//  ModuleIndex.swift
//  index2swift
//
//  Created by garyrobertellis on 11/9/25.
//


// Index2Swift — Format UI, Schema, and Responsibility-Aware Generator
// All Swift. Drop these into your macOS SwiftUI app project.
// Files are combined here for delivery; split into separate files in Xcode.

// MARK: - 1) Canonical Template Provider
import SwiftUI
import Foundation
import Combine

public let MODULE_INDEX_TEMPLATE: String = """
# <ModuleName> Module Index (Table of Contents)

## Instruction or Decision
<One clear directive or decision statement.>

## Deliverables / Specs / Acceptance Criteria
- <What must be produced>
- <Key constraints (APIs, platforms, perf, a11y)>
- <Definition of Done / measurable checks>

## Sections
### <Section Heading>
<Short explanatory text.>

### <Section Heading>
<Short explanatory text.>

## Code Snippet
```swift
// Optional illustrative snippet (not generated)
// file=Sources/<Module>/Snippets/Example.swift
// responsibility=views
// <paste minimal example or pseudocode>
```

<!-- FILES_START -->

1. <FileName>.swift
- Meta
  - path: Sources/<Module>/<FileName>.swift
  - imports: [Foundation, SwiftUI]
  - access: public
  - availability: []                        # e.g., ["@available(iOS 17, *)"]

- Models
  - Enums
    - <EnumName> (<caseA>, <caseB>)
  - Structs
    - <StructName> (<propA>, <propB>) : <Conformance, ...>
  - Classes
    - <ClassName> (<propA>, <propB>) : <Conformance, ...>

- Views (SwiftUI)
  - <ViewStructName> : View

- View Models
  - <TypeName> : ObservableObject

- Utilities / Managers
  - <TypeName>

- Protocols
  - <ProtocolName>

- Variables / Properties
  - Globals
    - [public] let <name>: <Type>
  - <OwnerType>
    - [public] [static] let|var <name>: <Type> [= <default>]

- Functions
  - <OwnerType>
    - [public] [static|class] [mutating] func <name>(<param: Type, ...>) [async] [throws] -> <ReturnType>
    - init(<param: Type, ...>)

2. <NextFile>.swift
- Models
  - Enums
    - ...
- Functions
  - <OwnerType>
    - ...
<!-- FILES_END -->
"""

// MARK: - 2) Data Models (Codable + Identifiable)
public struct ModuleIndex: Identifiable, Codable {
    public var id: String { moduleName }
    public let moduleName: String
    public var files: [FileEntry]
}

public struct FileEntry: Identifiable, Codable {
    public let id = UUID()
    public let order: Int
    public var fileName: String
    public var meta: Meta = .init()
    public var models: Models = .init()
    public var views: [String] = []
    public var viewModels: [String] = []
    public var utils: [String] = []
    public var protocols: [String] = []
    public var vars: OwnerGroup = .init()
    public var funcs: OwnerGroup = .init()
}

public struct Meta: Codable { public var path: String?; public var imports: [String] = []; public var access: String?; public var availability: [String] = [] }

public struct Models: Codable { public struct EnumCase: Codable { public let name: String; public let cases: [String] }
    public struct TypeDecl: Codable { public let name: String; public let props: [String]; public let conformances: [String] }
    public var enums: [EnumCase] = []; public var structs: [TypeDecl] = []; public var classes: [TypeDecl] = []
    public var hasAny: Bool { !(enums.isEmpty && structs.isEmpty && classes.isEmpty) }
}

public struct OwnerGroup: Codable { public var items: [String:[String]] = [:]; public var hasAny: Bool { !items.isEmpty } }

// MARK: - 3) Responsibility Routing
public enum Responsibility: String, CaseIterable { case models, views, viewModels, utilities, protocols }

public struct ResponsibilityRouter {
    public static func folder(for r: Responsibility) -> String {
        switch r {
        case .models: return "Models"
        case .views: return "Views"
        case .viewModels: return "ViewModels"
        case .utilities: return "Utilities"
        case .protocols: return "Protocols"
        }
    }

    /// Infer a primary responsibility for a file, if Meta.path is not provided.
    public static func infer(for file: FileEntry) -> Responsibility? {
        if file.models.hasAny { return .models }
        if !file.views.isEmpty { return .views }
        if !file.viewModels.isEmpty { return .viewModels }
        if !file.utils.isEmpty { return .utilities }
        if !file.protocols.isEmpty { return .protocols }
        return nil
    }
}

// MARK: - 4) Parser: Files Region + Snippets
public enum ParseError: Error, LocalizedError { case headerMissing, noFiles; public var errorDescription: String? {
    switch self { case .headerMissing: return "Missing '# <Module> Module Index' header."; case .noFiles: return "No file entries found." }
} }

public enum SectionKey: String { case meta = "Meta", models = "Models", views = "Views (SwiftUI)", viewModels = "View Models", utils = "Utilities / Managers", protocols = "Protocols", vars = "Variables/Properties", funcs = "Functions" }
public enum SubModelKey: String { case enums = "Enums", structs = "Structs", classes = "Classes" }

public struct CodeSnippet { public let language: String; public let code: String; public let pathHint: String?; public let fileHint: String?; public let responsibilityHint: String? }

public struct IndexParser {
    public static func parse(markdown: String) throws -> ModuleIndex {
        let lines = markdown.components(separatedBy: .newlines)
        let moduleName = try parseModuleName(lines: lines)
        let blocks = findFileBlocks(lines: lines)
        guard !blocks.isEmpty else { throw ParseError.noFiles }
        var files: [FileEntry] = []
        for (order, name, range) in blocks { var fe = FileEntry(order: order, fileName: name); parseSections(lines: Array(lines[range]), into: &fe); files.append(fe) }
        return ModuleIndex(moduleName: moduleName, files: files)
    }

    public static func extractSnippets(markdown: String, language: String? = nil) -> [CodeSnippet] {
        let pattern = #"(?:^|\n)```([A-Za-z0-9_+-]*)([^\n`]*)\n([\s\S]*?)\n```"#
        guard let rx = try? NSRegularExpression(pattern: pattern) else { return [] }
        let full = markdown as NSString
        let matches = rx.matches(in: markdown, range: NSRange(location: 0, length: full.length))
        var out: [CodeSnippet] = []
        for m in matches {
            let lang = full.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            if let filter = language, !lang.isEmpty, lang.lowercased() != filter.lowercased() { continue }
            let attrs = full.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            let body  = full.substring(with: m.range(at: 3))
            var attrMap: [String:String] = [:]
            if !attrs.isEmpty { for part in attrs.split(separator: " ") { let kv = part.split(separator: "=", maxSplits: 1).map(String.init); if kv.count==2 { attrMap[kv[0]] = kv[1] } } }
            var pathHint: String? = attrMap["file"] ?? attrMap["path"]
            var responsibility: String? = attrMap["responsibility"]
            var fileHint: String?
            // Inspect first 3 lines for inline hints
            for l in body.split(separator: "\n").prefix(3) {
                let s = l.trimmingCharacters(in: .whitespaces)
                if s.hasPrefix("// file:") || s.hasPrefix("// path:") { pathHint = s.split(separator: ":", maxSplits:1).last.map{String($0).trimmingCharacters(in: .whitespaces)} }
                if s.hasPrefix("// @file=") || s.hasPrefix("// @path=") { pathHint = s.split(separator: "=", maxSplits:1).last.map{String($0).trimmingCharacters(in: .whitespaces)} }
                if s.hasPrefix("// name:") || s.hasPrefix("// fileName:") { fileHint = s.split(separator: ":", maxSplits:1).last.map{String($0).trimmingCharacters(in: .whitespaces)} }
                if s.hasPrefix("// responsibility=") { responsibility = s.split(separator: "=", maxSplits:1).last.map{String($0).trimmingCharacters(in: .whitespaces)} }
            }
            out.append(.init(language: lang.isEmpty ? "plain" : lang, code: body, pathHint: pathHint, fileHint: fileHint, responsibilityHint: responsibility))
        }
        return out
    }

    // MARK: internals
    private static func parseModuleName(lines: [String]) throws -> String {
        if let first = lines.first(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("# ") }),
           let mod = first.components(separatedBy: " Module Index").first?.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces) {
            return mod
        }
        throw ParseError.headerMissing
    }

    private static func findFileBlocks(lines: [String]) -> [(Int,String,Range<Int>)] {
        var headings: [(Int, Int, String)] = []
        let rx = try! NSRegularExpression(pattern: #"^\s*(\d+)\.\s+([A-Za-z0-9_]+\.swift)\s*$"#, options: [.anchorsMatchLines])
        for (i,l) in lines.enumerated() { if let m = rx.firstMatch(in: l, options: [], range: NSRange(location: 0, length: l.utf16.count)) {
            let ord = Int((l as NSString).substring(with: m.range(at:1))) ?? 0
            let name = (l as NSString).substring(with: m.range(at:2))
            headings.append((i,ord,name))
        } }
        var result: [(Int,String,Range<Int>)] = []
        for (idx,(li,ord,name)) in headings.enumerated() { let start = li+1; let end = (idx+1<headings.count) ? headings[idx+1].0 : lines.count; result.append((ord,name,start..<end)) }
        return result.sorted{ $0.0 < $1.0 }
    }

    private static func parseSections(lines: [String], into fe: inout FileEntry) {
        let headerSet: Set<String> = [SectionKey.meta.rawValue,SectionKey.models.rawValue,"Views","Views (SwiftUI)",SectionKey.viewModels.rawValue,SectionKey.utils.rawValue,SectionKey.protocols.rawValue,SectionKey.vars.rawValue,"Variables / Properties",SectionKey.funcs.rawValue]
        var i=0; var current: String? = nil; var mode: String? = nil
        while i < lines.count {
            let L = lines[i].trimmingCharacters(in: .whitespaces)
            if L.hasPrefix("- ") { let title = String(L.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if headerSet.contains(title) {
                    current = title; mode = nil
                    let (block,next) = collectIndented(from: i+1, lines: lines)
                    switch title {
                    case SectionKey.meta.rawValue: parseMeta(block, into: &fe.meta)
                    case SectionKey.models.rawValue: parseModels(block, into: &fe.models)
                    case "Views","Views (SwiftUI)": fe.views = parseFlat(block)
                    case SectionKey.viewModels.rawValue: fe.viewModels = parseFlat(block)
                    case SectionKey.utils.rawValue: fe.utils = parseFlat(block)
                    case SectionKey.protocols.rawValue: fe.protocols = parseFlat(block)
                    case SectionKey.vars.rawValue, "Variables / Properties": fe.vars = parseOwnerGroup(block)
                    case SectionKey.funcs.rawValue: fe.funcs = parseOwnerGroup(block)
                    default: break
                    }
                    i = next; continue
                }
            }
            i += 1
        }
    }

    private static func collectIndented(from idx:Int, lines:[String]) -> ([String], Int) {
        var j = idx; var block:[String]=[]
        while j < lines.count {
            let s = lines[j]
            // next section or next file heading
            if s.trimmingCharacters(in: .whitespaces).hasPrefix("- ") && !s.hasPrefix("  ") { break }
            if s.trimmingCharacters(in: .whitespaces).range(of: #"^\d+\.\s+[A-Za-z0-9_]+\.swift$"#, options: .regularExpression) != nil { break }
            block.append(s); j += 1
        }
        return (block,j)
    }

    private static func parseMeta(_ lines:[String], into meta: inout Meta) {
        for raw in lines { let s = raw.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("- path:") { meta.path = s.replacingOccurrences(of: "- path:", with: "").trimmingCharacters(in: .whitespaces) }
            else if s.hasPrefix("- imports:") { if let arr = s.components(separatedBy: "[").dropFirst().first?.components(separatedBy: "]").first { meta.imports = arr.split(separator: ",").map{ $0.trimmingCharacters(in: .whitespaces) }.filter{ !$0.isEmpty } } }
            else if s.hasPrefix("- access:") { meta.access = s.replacingOccurrences(of: "- access:", with: "").trimmingCharacters(in: .whitespaces) }
            else if s.hasPrefix("- availability:") { if let arr = s.components(separatedBy: "[").dropFirst().first?.components(separatedBy: "]").first { meta.availability = arr.split(separator: ",").map{ $0.trimmingCharacters(in: .whitespaces) } } }
        }
    }

    private static func parseModels(_ lines:[String], into models: inout Models) {
        var mode: SubModelKey? = nil
        for raw in lines {
            let s = raw.trimmingCharacters(in: .whitespaces)
            if s == "- Enums" { mode = .enums; continue }
            if s == "- Structs" { mode = .structs; continue }
            if s == "- Classes" { mode = .classes; continue }
            if s.hasPrefix("- ") {
                let line = String(s.dropFirst(2))
                let (name, inside, conf) = parseTypeLine(line)
                switch mode {
                case .enums: models.enums.append(.init(name: name, cases: inside))
                case .structs: models.structs.append(.init(name: name, props: inside, conformances: conf))
                case .classes: models.classes.append(.init(name: name, props: inside, conformances: conf))
                case .none: break
                }
            }
        }
    }

    private static func parseFlat(_ lines:[String]) -> [String] {
        lines.compactMap{ let s=$0.trimmingCharacters(in: .whitespaces); guard s.hasPrefix("- ") else {return nil}; return String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
    }

    private static func parseOwnerGroup(_ lines:[String]) -> OwnerGroup {
        var og = OwnerGroup(); var owner: String? = nil
        for raw in lines { let s = raw.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("- ") { let v = String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if v.lowercased().hasPrefix("globals") || v.lowercased().hasPrefix("global") { owner = "Global"; og.items["Global"] = [] }
                else if v.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil { owner = v; og.items[owner!] = [] }
                else if let cur = owner { v.split(separator: ";").map{ $0.trimmingCharacters(in: .whitespaces) }.filter{ !$0.isEmpty }.forEach{ og.items[cur, default: []].append($0) } }
            } else if let cur = owner, !s.isEmpty { og.items[cur, default: []].append(s) }
        }
        og.items = og.items.filter{ !$0.value.isEmpty }
        return og
    }

    private static func parseTypeLine(_ s:String) -> (name:String, inside:[String], conformances:[String]) {
        let namePart = s.components(separatedBy: "(").first!.trimmingCharacters(in: .whitespaces)
        var inside:[String]=[]; var conf:[String]=[]
        if let ps = s.firstIndex(of: "("), let pe = s.lastIndex(of: ")"), ps < pe { let ins = s[s.index(after: ps)..<pe]; inside = ins.split(separator: ",").map{ $0.trimmingCharacters(in: .whitespaces) }.filter{ !$0.isEmpty } }
        if s.contains(":") { let after = s.split(separator: ":", maxSplits: 1).last!; conf = after.split(separator: ",").map{ $0.trimmingCharacters(in: .whitespaces) }.filter{ !$0.isEmpty } }
        return (namePart, inside, conf)
    }
}

// MARK: - 5) Code Generator with Responsibility-aware paths + Snippets
public struct CodeGenerator {
    public init() {}

    public func generate(from index: ModuleIndex, into root: URL, dryRun: Bool, splitByResponsibility: Bool = true) throws {
        let module = index.moduleName
        for file in index.files {
            let relPath: String
            if let path = file.meta.path, !path.isEmpty { relPath = path }
            else if splitByResponsibility, let r = ResponsibilityRouter.infer(for: file) {
                relPath = "Sources/\(module)/\(ResponsibilityRouter.folder(for: r))/\(file.fileName)"
            } else {
                relPath = "Sources/\(module)/\(file.fileName)"
            }
            try writeFile(at: root.appendingPathComponent(relPath), content: render(file: file, module: module, sourceRelPath: relPath), dryRun: dryRun)
        }
    }

    public func generateSnippets(from markdown: String, module: String, into root: URL, dryRun: Bool) throws {
        let snippets = IndexParser.extractSnippets(markdown: markdown, language: "swift")
        guard !snippets.isEmpty else { return }
        var counter = 1
        for snip in snippets {
            let relPath: String
            if let hinted = snip.pathHint, !hinted.isEmpty { relPath = hinted }
            else {
                // Route by responsibility hint if present; default to Snippets/
                if let r = snip.responsibilityHint.flatMap({ Responsibility(rawValue: $0.lowercased()) }) {
                    relPath = "Sources/\(module)/\(ResponsibilityRouter.folder(for: r))/Snippets/Snippet_\(counter).swift"
                } else {
                    relPath = "Sources/\(module)/Snippets/Snippet_\(counter).swift"
                }
            }
            counter += 1
            let header = """
            // Generated from embedded code snippet
            // @codegen:module=\(module) @codegen:snippet
            """
            let content = header + "\n" + snip.code.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
            try writeFile(at: root.appendingPathComponent(relPath), content: content, dryRun: dryRun)
        }
    }

    // MARK: Rendering
    private func render(file: FileEntry, module: String, sourceRelPath: String) -> String {
        var out:[String] = []
        let now = ISO8601DateFormatter().string(from: Date())
        out.append("""
        // \(file.fileName)
        // Generated by Index2Swift on \(now)
        // Source: \(sourceRelPath)
        // @codegen:module=\(module) @codegen:indexBlock=\(file.order)
        """)
        // Imports
        var imports = file.meta.imports
        if imports.isEmpty { imports.append("Foundation"); if !file.views.isEmpty { imports.append("SwiftUI") } }
        imports = Array(LinkedHashSet(imports))
        out.append("")
        imports.forEach{ out.append("import \($0)") }
        out.append("")
        file.meta.availability.forEach{ out.append($0) }
        if !file.meta.availability.isEmpty { out.append("") }
        let access = (file.meta.access ?? "public").trimmingCharacters(in: .whitespaces)
        // Models
        for e in file.models.enums { out.append(emitEnum(name: e.name, cases: e.cases, access: access)) }
        let viewSet = Set(file.views)
        for s in file.models.structs { out.append(emitStruct(name: s.name, conformances: s.conformances, access: access, isView: viewSet.contains(s.name))) }
        for c in file.models.classes { out.append(emitClass(name: c.name, conformances: c.conformances, access: access)) }
        for v in file.views where !file.models.structs.map({$0.name}).contains(v) { out.append(emitStruct(name: v, conformances: ["View"], access: access, isView: true)) }
        let declared = Set(file.models.structs.map{$0.name}).union(file.models.classes.map{$0.name}).union(file.views)
        for vm in file.viewModels where !declared.contains(vm) { out.append(emitClass(name: vm, conformances: ["ObservableObject"], access: access)) }
        for u in file.utils where !declared.contains(u) { out.append(emitStruct(name: u, conformances: [], access: access, isView: false)) }
        for p in file.protocols { out.append(emitProtocol(name: p, access: access)) }
        // Vars
        if file.vars.hasAny { out.append("// MARK: - Variables / Properties")
            for (owner, items) in file.vars.items.sorted(by: { $0.key < $1.key }) {
                out.append("// Owner: \(owner)")
                if owner == "Global" { for it in items { out.append(renderGlobalVar(it, access: access)) } }
                else { out.append("extension \(owner) {"); for it in items { out.append("    \(renderMemberVar(it, access: access))") }; out.append("}\n") }
            }
        }
        // Funcs
        if file.funcs.hasAny { out.append("// MARK: - Functions")
            for (owner, items) in file.funcs.items.sorted(by: { $0.key < $1.key }) {
                out.append("// Owner: \(owner)")
                if owner == "Global" { for it in items { out.append(renderFunc(it, access: access)) } }
                else { out.append("extension \(owner) {"); for it in items { out.append("    \(renderFunc(it, access: access))") }; out.append("}\n") }
            }
        }
        out.append("")
        return out.joined(separator: "\n")
    }

    // MARK: Emit helpers
    private func emitEnum(name:String, cases:[String], access:String) -> String {
        var s = "\(access) enum \(name) {"; if !cases.isEmpty { for c in cases { s += "\n    case \(c)" }; s += "\n" }; s += "}\n"; return s
    }
    private func emitStruct(name:String, conformances:[String], access:String, isView:Bool) -> String {
        var tail = conformances.isEmpty ? "" : ": " + conformances.joined(separator: ", ")
        var body = ""; if isView && !tail.contains("View") { tail = tail.isEmpty ? ": View" : tail + ", View"; body = "public var body: some View { EmptyView() }" }
        return """
        \(access) struct \(name)\(tail) {
            \(body.isEmpty ? "" : body + "\n")}
        
        """
    }
    private func emitClass(name:String, conformances:[String], access:String) -> String {
        let tail = conformances.isEmpty ? "" : ": " + conformances.joined(separator: ", ")
        return """
        \(access) final class \(name)\(tail) { }
        
        """
    }
    private func emitProtocol(name:String, access:String) -> String { "\(access) protocol \(name) { }\n" }
    private func renderGlobalVar(_ spec:String, access:String) -> String {
        let parts = spec.split(separator: ":", maxSplits: 1).map{ $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return "\(access) var \(spec) { fatalError(\"TODO\") }" }
        return "\(access) var \(parts[0]): \(parts[1]) { fatalError(\"TODO: provide \(parts[0])\") }"
    }
    private func renderMemberVar(_ spec:String, access:String) -> String {
        let regex = try! NSRegularExpression(pattern: #"^(?:\[(public|internal|open|fileprivate|private)\]\s+)?(?:(\[(?:static|class)\])\s+)?(let|var)?\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(.+)$"#)
        if let m = regex.firstMatch(in: spec, range: NSRange(location: 0, length: spec.utf16.count)) {
            func grab(_ i:Int)->String?{ guard let r = Range(m.range(at:i), in: spec) else { return nil }; return String(spec[r]) }
            let acc = grab(1) ?? access; let staticKW = grab(2) != nil ? "static " : "static "; let decl = grab(3) ?? "var"; let name = grab(4) ?? "prop"; let ty = grab(5)?.trimmingCharacters(in: .whitespaces) ?? "Any"
            return "\(acc) \(staticKW)\(decl) \(name): \(ty) { fatalError(\"TODO: provide \(name)\") }"
        }
        let parts = spec.split(separator: ":", maxSplits: 1).map{ $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2 { return "\(access) static var \(parts[0]): \(parts[1]) { fatalError(\"TODO: provide \(parts[0])\") }" }
        return "\(access) static var \(spec) { fatalError(\"TODO\") }"
    }
    private func renderFunc(_ sig:String, access:String) -> String {
        let s = sig.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("init") { return "\(access) \(s) { /* TODO */ }" }
        let withFunc = s.contains(" func ") || s.hasPrefix("func ") ? s : "func " + s
        let final = ["public","internal","open","fileprivate","private"].contains{ withFunc.hasPrefix($0) } ? withFunc : "\(access) " + withFunc
        return final + " { fatalError(\"TODO\") }"
    }
    private func writeFile(at url: URL, content: String, dryRun: Bool) throws {
        if dryRun { print("— dry-run: would write \(url.path)"); return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }
}

private struct LinkedHashSet<T: Hashable>: Sequence { private var order:[T]=[]; private var set:Set<T>=[]; init(_ items:[T]){ for t in items { if !set.contains(t){ set.insert(t); order.append(t) } } }; func makeIterator() -> IndexingIterator<[T]> { order.makeIterator() } }

// MARK: - 6) SwiftUI Form (editable) + Table (preview)
public struct ModuleIndexFormView: View {
    @State public var moduleName: String = "Layout"
    @State public var files: [FileEntry] = []
    @State public var previewIndex: ModuleIndex? = nil

    public init() {}

    public var body: some View {
        HStack(spacing: 16) {
            // Left: Form
            ScrollView {
                Form {
                    Section("Module") {
                        TextField("Module Name", text: $moduleName)
                        Button("Add File") { files.append(FileEntry(order: files.count+1, fileName: "NewFile.swift")) }
                    }
                    ForEach(Array(files.enumerated()), id: \.element.id) { idx, _ in
                        Section("\(files[idx].order). \(files[idx].fileName)") {
                            TextField("File name", text: $files[idx].fileName)

                            TextField("Meta.path", text: Binding(
                                get: { files[idx].meta.path ?? "" },
                                set: { files[idx].meta.path = $0.isEmpty ? nil : $0 }
                            ))

                            TextField("Meta.imports (comma)", text: Binding(
                                get: { files[idx].meta.imports.joined(separator: ", ") },
                                set: { files[idx].meta.imports = $0
                                    .split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespaces) } }
                            ))

                            TextField("Meta.access (public/internal)", text: Binding(
                                get: { files[idx].meta.access ?? "" },
                                set: { files[idx].meta.access = $0.isEmpty ? nil : $0 }
                            ))

                            DisclosureGroup("Models") {
                                Text("Add under your generator using the index doc; this form is a light editor for quick trials.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                EditableList(title: "Views (SwiftUI)", items: $files[idx].views,       placeholder: "BadgeView")
                                EditableList(title: "View Models",     items: $files[idx].viewModels,  placeholder: "BadgeViewModel")
                                EditableList(title: "Utilities",       items: $files[idx].utils,       placeholder: "LayoutTokens")
                                EditableList(title: "Protocols",       items: $files[idx].protocols,   placeholder: "LayoutProviding")
                            }

                            DisclosureGroup("Vars (by owner)")  { OwnerGroupEditor(group: $files[idx].vars) }
                            DisclosureGroup("Funcs (by owner)") { OwnerGroupEditor(group: $files[idx].funcs) }
                        }
                    }
                    Button("Build Preview") {
                        previewIndex = ModuleIndex(moduleName: moduleName, files: files)
                    }
                    // Export actions
                    exportControls(markdownSource: nil)
                }
            }
            .frame(minWidth: 420)

            Divider()

            // Right: Table preview
            VStack(alignment: .leading, spacing: 8) {
                Text("Preview").font(.title3.weight(.semibold))
                if let idx = previewIndex { ModuleIndexTableView(index: idx) }
                else { Text("Build a preview to see the table.").foregroundStyle(.secondary) }
                Spacer()
            }
            .frame(minWidth: 420)
        }
        .padding(16)
    }
}

struct EditableList: View { let title:String; @Binding var items:[String]; var placeholder:String = ""
    var body: some View {
        VStack(alignment: .leading) {
            HStack { Text(title).font(.subheadline.weight(.semibold)); Spacer(); Button("+") { items.append(placeholder.isEmpty ? "Item" : placeholder) } }
            ForEach(items.indices, id: \.self) { i in HStack { TextField(placeholder, text: Binding(get: { items[i] }, set: { items[i] = $0 })) ; Button(role:.destructive){ items.remove(at: i) } label: { Image(systemName: "trash") } } }
        }
    }
}

struct OwnerGroupEditor: View { @Binding var group: OwnerGroup; @State private var newOwner = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { TextField("Owner name (Global or Type)", text: $newOwner); Button("Add Owner") { if !newOwner.isEmpty { group.items[newOwner, default: []] = []; newOwner = "" } } }
            ForEach(group.items.keys.sorted(), id: \.self) { owner in
                VStack(alignment: .leading) {
                    HStack { Text(owner).font(.subheadline.weight(.semibold)); Spacer(); Button(role:.destructive){ group.items.removeValue(forKey: owner) } label: { Image(systemName: "trash") } }
                    ForEach(group.items[owner]!.indices, id: \.self) { i in HStack { TextField("spec/signature", text: Binding(get: { group.items[owner]![i] }, set: { group.items[owner]![i] = $0 })) ; Button(role:.destructive){ group.items[owner]!.remove(at: i) } label: { Image(systemName: "minus.circle") } } }
                    Button("Add Item") { group.items[owner, default: []].append("") }
                }
            }
        }
    }
}

public struct ModuleIndexTableView: View {
    public let index: ModuleIndex
    public init(index: ModuleIndex) { self.index = index }
    public var body: some View {
        Table(index.files) {
            TableColumn("#") { Text("\($0.order)") }.width(20)
            TableColumn("File") { Text($0.fileName) }
            TableColumn("Meta.path") { Text($0.meta.path ?? "(default)") }
            TableColumn("Models") { Text($0.models.hasAny ? "Yes" : "-") }
            TableColumn("Views") { Text($0.views.isEmpty ? "-" : String($0.views.count)) }
            TableColumn("VMs") { Text($0.viewModels.isEmpty ? "-" : String($0.viewModels.count)) }
            TableColumn("Utils") { Text($0.utils.isEmpty ? "-" : String($0.utils.count)) }
            TableColumn("Protocols") { Text($0.protocols.isEmpty ? "-" : String($0.protocols.count)) }
        }
        .frame(minHeight: 260)
    }
}

// MARK: - 7) JSON Schema (displayed via Swift) + Example JSON
public let MODULE_INDEX_JSON_SCHEMA: String = """
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "https://example.com/schemas/module-index.schema.json",
  "title": "ModuleIndex",
  "type": "object",
  "required": ["moduleName", "files"],
  "properties": {
    "moduleName": { "type": "string" },
    "files": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["order", "fileName"],
        "properties": {
          "order": { "type": "integer", "minimum": 1 },
          "fileName": { "type": "string", "pattern": "\\.swift$" },
          "meta": {
            "type": "object",
            "properties": {
              "path": { "type": ["string", "null"] },
              "imports": { "type": "array", "items": { "type": "string" } },
              "access": { "type": ["string", "null"], "enum": ["public", "internal", "open", null] },
              "availability": { "type": "array", "items": { "type": "string" } }
            },
            "additionalProperties": false
          },
          "models": {
            "type": "object",
            "properties": {
              "enums": { "type": "array", "items": {"type":"object","required":["name"],"properties":{"name":{"type":"string"},"cases":{"type":"array","items":{"type":"string"}}}} },
              "structs": { "type": "array", "items": {"type":"object","required":["name"],"properties":{"name":{"type":"string"},"props":{"type":"array","items":{"type":"string"}},"conformances":{"type":"array","items":{"type":"string"}}}} },
              "classes": { "type": "array", "items": {"type":"object","required":["name"],"properties":{"name":{"type":"string"},"props":{"type":"array","items":{"type":"string"}},"conformances":{"type":"array","items":{"type":"string"}}}} }
            },
            "additionalProperties": false
          },
          "views": { "type": "array", "items": { "type": "string" } },
          "viewModels": { "type": "array", "items": { "type": "string" } },
          "utils": { "type": "array", "items": { "type": "string" } },
          "protocols": { "type": "array", "items": { "type": "string" } },
          "vars": { "type": "object", "additionalProperties": { "type": "array", "items": { "type": "string" } } },
          "funcs": { "type": "object", "additionalProperties": { "type": "array", "items": { "type": "string" } } }
        },
        "additionalProperties": false
      }
    }
  },
  "additionalProperties": false
}
"""

public struct SchemaView: View { public init() {} ; public var body: some View {
    VStack(alignment: .leading, spacing: 12) {
        Text("Module Index JSON Schema").font(.title3.weight(.semibold))
        ScrollView { Text(MODULE_INDEX_JSON_SCHEMA).textSelection(.enabled).font(.system(.body, design: .monospaced)).padding(12).background(.ultraThinMaterial).cornerRadius(10) }
    }.padding(16)
} }

public let EXAMPLE_INDEX_JSON: String = """
{
  "moduleName": "Layout",
  "files": [
    { "order": 1, "fileName": "LayoutTokens.swift", "meta": {"imports":["Foundation","SwiftUI"], "access":"public"},
      "models": {"enums":[{"name":"SpacingScale","cases":["s","m","l"]}],"structs":[{"name":"LayoutTokens","props":["spacingTable","radiusTable","shadowTable"],"conformances":["Sendable"]}],"classes":[]},
      "views": [], "viewModels": [], "utils": ["LayoutTokens"], "protocols": [],
      "vars": {"LayoutTokens": ["static let spacingTable: [SpacingScale: CGFloat]"]},
      "funcs": {"LayoutTokens": ["static func spacing(_ scale: SpacingScale) -> CGFloat"]}
    }
  ]
}
"""

public struct ExampleView: View { public init() {} ; public var body: some View {
    VStack(alignment: .leading, spacing: 12) {
        Text("Example JSON").font(.title3.weight(.semibold))
        ScrollView { Text(EXAMPLE_INDEX_JSON).textSelection(.enabled).font(.system(.body, design: .monospaced)).padding(12).background(.ultraThinMaterial).cornerRadius(10) }
    }.padding(16)
} }

// MARK: - 8) Minimal App Harness (optional)
public struct FormatReferenceView: View {
    @State private var copied = false
    public init() {}
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Module Index Format").font(.title2.weight(.semibold)); Spacer(); Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(MODULE_INDEX_TEMPLATE, forType: .string); withAnimation { copied = true }; DispatchQueue.main.asyncAfter(deadline: .now()+1.2){ withAnimation{ copied=false } } } label: { Label(copied ? "Copied!" : "Copy", systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc") } }
            ScrollView { Text(MODULE_INDEX_TEMPLATE).textSelection(.enabled).font(.system(.body, design: .monospaced)).padding(14).background(.ultraThinMaterial).cornerRadius(12) }
        }.padding(16)
    }
}

// MARK: - 9) Template Registry (built-in formats + fallback resolution)
import RegexBuilder

public struct TemplateDescriptor: Identifiable, Codable {
    public let id: String
    public let name: String
    public let version: String
    public let summary: String
    public let content: String
    public let patterns: [String]   // regexes to detect this format
    public let adapter: TemplateAdapterKind
    public var detectedBy: String? = nil
    public var isFallback: Bool { adapter == .passThrough && patterns.isEmpty }
    public var detected: Bool { detectedBy != nil }
}

public enum TemplateAdapterKind: String, Codable { case passThrough, filesListV1 }

public final class TemplateRegistry: ObservableObject {
    public static let shared = TemplateRegistry()
    @Published public private(set) var templates: [TemplateDescriptor]
    private init() {
        self.templates = [
            // 1) Your canonical Module Index — PASS THROUGH
            TemplateDescriptor(
                id: "module-index-v1",
                name: "Module Index (v1)",
                version: "1.0.0",
                summary: "Numbered .swift file blocks with Meta/Models/Views/etc between FILES_START/FILES_END.",
                content: MODULE_INDEX_TEMPLATE,
                patterns: [#"(?m)^<!--\s*FILES_START\s*-->"#, #"(?m)^\s*\d+\.\s+[A-Za-z0-9_]+\.swift\s*$"#],
                adapter: .passThrough
            ),
            // 2) Simple Files List → adapt into Module Index blocks with filenames only
            TemplateDescriptor(
                id: "files-list-v1",
                name: "Simple Files List",
                version: "0.1.0",
                summary: "Plain list of Swift files (.swift), one per line.",
                content: """
                # Files List
                Sources/<Module>/
                LayoutTokens.swift
                SpacingAndGrid.swift
                SafeAreasAndMargins.swift
                """,
                patterns: [#"(?mi)^[A-Za-z0-9_/.-]+\.swift$"#],
                adapter: .filesListV1
            )
        ]
    }

    // Detect best-fit template for a given markdown/text
    public func detect(in text: String) -> TemplateDescriptor? {
        for var t in templates {
            for p in t.patterns {
                if let _ = try? NSRegularExpression(pattern: p).firstMatch(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length)) {
                    t.detectedBy = p
                    return t
                }
            }
        }
        return nil
    }

    /// Try to adapt any known format to canonical Module Index markdown.
    public func adaptToModuleIndex(moduleName: String?, text: String, using descriptor: TemplateDescriptor?) -> String? {
        let d = descriptor
        switch d?.adapter {
        case .passThrough?:
            return text // already Module Index style
        case .filesListV1?:
            return Self.makeModuleIndexFromFilesList(moduleName: moduleName ?? "Module", text: text)
        case .none:
            return nil
        }
    }

    private static func makeModuleIndexFromFilesList(moduleName: String, text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        let files = lines.filter { $0.trimmingCharacters(in: .whitespaces).hasSuffix(".swift") }
        var blocks: [String] = []
        for (i,f) in files.enumerated() {
            let name = URL(fileURLWithPath: f).lastPathComponent
            blocks.append("""
            \(i+1). \(name)
            - Meta
              - path: Sources/\(moduleName)/\(name)
            """)
        }
        return """
        # \(moduleName) Module Index (Table of Contents)

        <!-- FILES_START -->
        \(blocks.joined(separator: "\n"))
        <!-- FILES_END -->
        """
    }
}

// MARK: - 10) Fallback-aware Resolver used by the app
public enum ResolveResult { case parsed(ModuleIndex), adapted(String), failed(String) }

public struct IndexResolver {
    public static func resolve(markdown: String) -> ResolveResult {
        // 1) Try direct parse
        if let parsed = try? IndexParser.parse(markdown: markdown) { return .parsed(parsed) }
        // 2) Detect and adapt via registry
        let reg = TemplateRegistry.shared
        let descriptor = reg.detect(in: markdown)
        let moduleGuess = guessModuleName(from: markdown) ?? "Module"
        if let moduleDoc = reg.adaptToModuleIndex(moduleName: moduleGuess, text: markdown, using: descriptor) {
            if let reparsed = try? IndexParser.parse(markdown: moduleDoc) { return .parsed(reparsed) }
            return .adapted(moduleDoc)
        }
        // 3) Last resort: inject empty Module Index wrapper with FILES markers
        let fallback = """
        # \(moduleGuess) Module Index (Table of Contents)
        <!-- FILES_START -->
        <!-- FILES_END -->
        """
        if let reparsed = try? IndexParser.parse(markdown: fallback) {
            return .parsed(reparsed)
        }
        return .failed("Could not resolve or adapt document into a Module Index.")
    }

    private static func guessModuleName(from text: String) -> String? {
        let ns = text as NSString

        // Header: "# <Module> Module Index"
        if let rx = try? NSRegularExpression(
            pattern: #"^#\s+(.+?)\s+Module Index"#,
            options: [.anchorsMatchLines]
        ),
           let m = rx.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
           m.numberOfRanges > 1 {
            let r = m.range(at: 1)
            return ns.substring(with: r).trimmingCharacters(in: .whitespaces)
        }

        // Sources/<Module>/ pattern
        if let rx2 = try? NSRegularExpression(pattern: #"Sources/([A-Za-z][A-Za-z0-9_]*)"#),
           let m2 = rx2.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
           m2.numberOfRanges > 1 {
            return ns.substring(with: m2.range(at: 1))
        }

        // Fallback: first CamelCase token
        if let rx3 = try? NSRegularExpression(pattern: #"\b([A-Z][A-Za-z0-9]+)\b"#),
           let m3 = rx3.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
           m3.numberOfRanges > 1 {
            return ns.substring(with: m3.range(at: 1))
        }

        return nil
    }
}

// MARK: - 9) Export + Document APIs
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

public enum ExportError: Error, LocalizedError {
    case userCancelled
    case writeFailed(String)
    public var errorDescription: String? {
        switch self {
        case .userCancelled: return "Cancelled"
        case .writeFailed(let m): return m
        }
    }
}

public struct ModuleIndexRenderer {
    public init() {}
    public func render(_ index: ModuleIndex) -> String {
        var out: [String] = []
        out.append("# \(index.moduleName) Module Index (Table of Contents)")
        out.append("\n<!-- FILES_START -->")
        for (i, f) in index.files.enumerated() {
            out.append("\n\(i+1). \(f.fileName)")
            if f.meta.path != nil || !f.meta.imports.isEmpty || f.meta.access != nil || !f.meta.availability.isEmpty {
                out.append("- Meta")
                if let p = f.meta.path { out.append("  - path: \(p)") }
                if !f.meta.imports.isEmpty { out.append("  - imports: [\(f.meta.imports.joined(separator: ", "))]") }
                if let a = f.meta.access { out.append("  - access: \(a)") }
                if !f.meta.availability.isEmpty { out.append("  - availability: [\(f.meta.availability.joined(separator: ", "))]") }
            }
            if f.models.hasAny {
                out.append("- Models")
                if !f.models.enums.isEmpty {
                    out.append("  - Enums")
                    for e in f.models.enums {
                        let cases = e.cases.joined(separator: ", ")
                        out.append("    - \(e.name) (\(cases))")
                    }
                }
                if !f.models.structs.isEmpty {
                    out.append("  - Structs")
                    for s in f.models.structs {
                        let props = s.props.joined(separator: ", ")
                        let conf = s.conformances.isEmpty ? "" : " : \(s.conformances.joined(separator: ", "))"
                        out.append("    - \(s.name) (\(props))\(conf)")
                    }
                }
                if !f.models.classes.isEmpty {
                    out.append("  - Classes")
                    for c in f.models.classes {
                        let props = c.props.joined(separator: ", ")
                        let conf = c.conformances.isEmpty ? "" : " : \(c.conformances.joined(separator: ", "))"
                        out.append("    - \(c.name) (\(props))\(conf)")
                    }
                }
            }
            if !f.views.isEmpty { out.append("- Views (SwiftUI)"); for v in f.views { out.append("  - \(v)") } }
            if !f.viewModels.isEmpty { out.append("- View Models"); for v in f.viewModels { out.append("  - \(v)") } }
            if !f.utils.isEmpty { out.append("- Utilities / Managers"); for u in f.utils { out.append("  - \(u)") } }
            if !f.protocols.isEmpty { out.append("- Protocols"); for p in f.protocols { out.append("  - \(p)") } }
            if f.vars.hasAny {
                out.append("- Variables/Properties")
                for (owner, items) in f.vars.items.sorted(by: { $0.key < $1.key }) {
                    out.append("  - \(owner)")
                    for it in items { out.append("    - \(it)") }
                }
            }
            if f.funcs.hasAny {
                out.append("- Functions")
                for (owner, items) in f.funcs.items.sorted(by: { $0.key < $1.key }) {
                    out.append("  - \(owner)")
                    for it in items { out.append("    - \(it)") }
                }
            }
        }
        out.append("<!-- FILES_END -->")
        return out.joined(separator: "\n")
    }
}

public final class ExportManager {
    public init() {}

    #if os(macOS)
    public func saveIndexMarkdown(_ index: ModuleIndex) throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "\(index.moduleName)_Index.md"
        guard panel.runModal() == .OK, let url = panel.url else { throw ExportError.userCancelled }
        let content = ModuleIndexRenderer().render(index)
        try content.data(using: .utf8)?.write(to: url)
    }

    public func exportSwiftFiles(_ index: ModuleIndex, includeSnippetsFrom markdown: String? = nil) throws {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let dir = panel.url else { throw ExportError.userCancelled }
        let gen = CodeGenerator()
        try gen.generate(from: index, into: dir, dryRun: false, splitByResponsibility: true)
        if let md = markdown { try gen.generateSnippets(from: md, module: index.moduleName, into: dir, dryRun: false) }
    }

    public func createSwiftPackage(_ index: ModuleIndex) throws {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let base = panel.url else { throw ExportError.userCancelled }
        let root = base.appendingPathComponent(index.moduleName, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let pkg = root.appendingPathComponent("Package.swift")
        let packageSwift = """
        // swift-tools-version: 5.10
        import PackageDescription

        let package = Package(
            name: "\(index.moduleName)",
            platforms: [.macOS(.v13), .iOS(.v17)],
            products: [ .library(name: "\(index.moduleName)", targets: ["\(index.moduleName)"]) ],
            targets: [ .target(name: "\(index.moduleName)", path: "Sources/\(index.moduleName)") ]
        )
        """
        try packageSwift.data(using: .utf8)!.write(to: pkg)
        let src = root.appendingPathComponent("Sources/\(index.moduleName)", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        let gen = CodeGenerator()
        try gen.generate(from: index, into: root, dryRun: false, splitByResponsibility: true)
        NSWorkspace.shared.open(root)
    }
    #endif
}

// MARK: - 9.1) FileDocument support (for Index docs)
public extension UTType {
    static var index2swiftIndex: UTType { UTType(exportedAs: "com.gary.index2swift.index", conformingTo: .plainText) }
}

public struct ModuleIndexDocument: FileDocument {
    public static var readableContentTypes: [UTType] = [.index2swiftIndex, .plainText]
    public var markdown: String
    public var index: ModuleIndex

    public init(markdown: String) {
        self.markdown = markdown
        if let parsed = try? IndexParser.parse(markdown: markdown) {
            self.index = parsed
        } else {
            self.index = ModuleIndex(moduleName: "Module", files: [])
        }
    }

    public init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        let md = String(data: data, encoding: .utf8) ?? ""
        self.init(markdown: md)
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let rendered = ModuleIndexRenderer().render(index)
        let data = rendered.data(using: .utf8) ?? Data()
        return .init(regularFileWithContents: data)
    }
}

// MARK: - 9.2) Hook export actions into the Form UI
extension ModuleIndexFormView {
    @ViewBuilder
    public func exportControls(markdownSource: String?) -> some View {
        #if os(macOS)
        HStack {
            Button("Save Index Doc…") { do { try ExportManager().saveIndexMarkdown(currentIndex) } catch { NSAlert(error: error).runModal() } }
            Button("Export Swift…") { do { try ExportManager().exportSwiftFiles(currentIndex, includeSnippetsFrom: markdownSource) } catch { NSAlert(error: error).runModal() } }
            Button("Create Swift Package…") { do { try ExportManager().createSwiftPackage(currentIndex) } catch { NSAlert(error: error).runModal() } }
        }
        #endif
    }

    private var currentIndex: ModuleIndex { ModuleIndex(moduleName: moduleName, files: files) }
}


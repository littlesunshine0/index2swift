import SwiftUI
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#endif

struct ContentView: View {
    @State private var indexURL: URL?
    @State private var projectRoot: URL?
    @State private var parseResult: ModuleIndex?
    @State private var parseError: String?
    @State private var didGenerate: Bool = false
    @State private var dryRun: Bool = true

    // Build a robust list of supported UTTypes for the index file,
    // without referencing UTType.markdown (not available on older SDKs).
    private var supportedIndexContentTypes: [UTType] {
        var types: [UTType] = [.plainText, .utf8PlainText, .text, .data]
        if let md = UTType(filenameExtension: "md") {
            types.append(md)
        }
        return types
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Index → Swift Generator")
                .font(.largeTitle).bold()

            HStack(spacing: 12) {
                // Drop zone for the Index.md file
                DropZone(
                    title: indexURL == nil ? "Drop Index.md here" : indexURL!.lastPathComponent,
                    subtitle: "Your “# <Module> Module Index (Table of Contents)” markdown",
                    supportedContentTypes: supportedIndexContentTypes
                ) { urls in
                    if let u = urls.first {
                        indexURL = u
                        parseDoc()
                    }
                }

                // Drop zone for the destination project root folder
                DropZone(
                    title: projectRoot == nil ? "Drop Destination Folder here" : projectRoot!.lastPathComponent,
                    subtitle: "Root folder where generated files will be written",
                    supportedContentTypes: [.folder]
                ) { urls in
                    if let u = urls.first {
                        projectRoot = u
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    #if canImport(AppKit)
                    Button {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        panel.canCreateDirectories = true
                        panel.allowsMultipleSelection = false
                        if panel.runModal() == .OK {
                            projectRoot = panel.url
                        }
                    } label: {
                        Label(projectRoot == nil ? "Choose Project Root…" : projectRoot!.path, systemImage: "folder")
                    }
                    #endif

                    Toggle("Dry Run (don’t write files, just preview)", isOn: $dryRun)
                        .toggleStyle(.switch)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            if let parseError {
                Text("Parse Error: \(parseError)").foregroundColor(.red)
            }

            if let result = parseResult {
                PreviewView(result: result)
            } else {
                Text("Drop an index file to parse.").foregroundColor(.secondary)
            }

            HStack {
                Spacer()
                Button {
                    generateFiles()
                } label: {
                    Label("Generate", systemImage: "hammer")
                }
                .keyboardShortcut(.defaultAction)
                .disabled(parseResult == nil || projectRoot == nil)
            }
        }
        .padding(20)
        // Optional global drop handler for quick index file dropping
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            providers.first?.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil, completionHandler: { (item, _) in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil)
                else { return }
                DispatchQueue.main.async {
                    indexURL = url
                    parseDoc()
                }
            })
            return true
        }
    }

    private func parseDoc() {
        parseError = nil
        didGenerate = false
        guard let url = indexURL, let text = try? String(contentsOf: url, encoding: .utf8) else {
            parseError = "Could not read file."
            return
        }
        do {
            parseResult = try IndexParser.parse(markdown: text)
        } catch {
            parseError = error.localizedDescription
            parseResult = nil
        }
    }

    private func generateFiles() {
        guard let result = parseResult, let root = projectRoot else { return }
        do {
            let codegen = CodeGenerator()
            try codegen.generate(from: result, into: root, dryRun: dryRun)
            didGenerate = true
            #if canImport(AppKit)
            NSSound(named: .init("Glass"))?.play()
            #endif
        } catch {
            parseError = "Generation failed: \(error.localizedDescription)"
            #if canImport(AppKit)
            NSSound.beep()
            #endif
        }
    }
}

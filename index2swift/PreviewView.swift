//
//  PreviewView.swift
//  index2swift
//
//  Created by garyrobertellis on 11/9/25.
//


import SwiftUI

struct PreviewView: View {
    let result: ModuleIndex

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(result.moduleName + " Module").font(.title2).bold()
                Spacer()
                Text("\(result.files.count) file(s)").foregroundColor(.secondary)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(result.files) { f in
                        FileEntryCard(file: f)
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }
}

struct FileEntryCard: View {
    let file: FileEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(file.order). \(file.fileName)").font(.headline)
            if let path = file.meta.path { Text("→ \(path)").font(.caption).foregroundColor(.secondary) }

            Grid(alignment: .topLeading, horizontalSpacing: 18, verticalSpacing: 6) {
                if file.models.hasAny {
                    GridRow { badge("Models"); Text(modelsSummary(file.models)).font(.subheadline) }
                }
                if !file.views.isEmpty {
                    GridRow { badge("Views"); Text(file.views.joined(separator: ", ")).font(.subheadline) }
                }
                if !file.viewModels.isEmpty {
                    GridRow { badge("ViewModels"); Text(file.viewModels.joined(separator: ", ")).font(.subheadline) }
                }
                if !file.utils.isEmpty {
                    GridRow { badge("Utilities/Managers"); Text(file.utils.joined(separator: ", ")).font(.subheadline) }
                }
                if !file.protocols.isEmpty {
                    GridRow { badge("Protocols"); Text(file.protocols.joined(separator: ", ")).font(.subheadline) }
                }
                if file.vars.hasAny {
                    GridRow { badge("Vars"); Text(ownersSummary(file.vars)).font(.subheadline) }
                }
                if file.funcs.hasAny {
                    GridRow { badge("Funcs"); Text(ownersSummary(file.funcs)).font(.subheadline) }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func badge(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(Capsule().fill(.thinMaterial))
    }

    private func modelsSummary(_ models: Models) -> String {
        var parts: [String] = []
        if !models.enums.isEmpty {
            let names = models.enums.map { $0.name }
            parts.append("Enums: " + names.joined(separator: ", "))
        }
        if !models.structs.isEmpty {
            let names = models.structs.map { $0.name }
            parts.append("Structs: " + names.joined(separator: ", "))
        }
        if !models.classes.isEmpty {
            let names = models.classes.map { $0.name }
            parts.append("Classes: " + names.joined(separator: ", "))
        }
        return parts.joined(separator: "  •  ")
    }

    private func ownersSummary(_ group: OwnerGroup) -> String {
        // Show owners with counts, e.g., "Global(2), LayoutTokens(3)"
        let entries = group.items
            .sorted { $0.key < $1.key }
            .map { owner, items in
                let count = items.count
                return count > 0 ? "\(owner)(\(count))" : owner
            }
        return entries.joined(separator: ", ")
    }
}

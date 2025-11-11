//
//  DropZone.swift
//  index2swift
//
//  Created by garyrobertellis on 11/9/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct DropZone: View {
    let title: String
    let subtitle: String
    let supportedContentTypes: [UTType]
    let onDropURLs: ([URL]) -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(subtitle).font(.subheadline).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(minWidth: 360, maxWidth: 480, minHeight: 96)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    hovering ? Color("accentColor") : Color("quaternaryColor"),
                    lineWidth: hovering ? 2 : 1
                )
        )
        .background(RoundedRectangle(cornerRadius: 14).fill(.ultraThinMaterial))
        .onDrop(of: supportedContentTypes.map(\.identifier), isTargeted: $hovering) { providers in
            var urls: [URL] = []
            let group = DispatchGroup()
            for item in providers {
                group.enter()
                _ = item.loadObject(ofClass: URL.self) { url, _ in
                    if let u = url { urls.append(u) }
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                if !urls.isEmpty { onDropURLs(urls) }
            }
            return true
        }
    }
}

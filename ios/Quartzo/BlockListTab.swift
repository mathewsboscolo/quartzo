import FamilyControls
import ManagedSettings
import SwiftUI

struct BlockListTab: View {
    @Environment(MobileStore.self) private var store
    @State private var picking = false
    @State private var selection = FamilyActivitySelection()
    @State private var input = ""

    var body: some View {
        let picked = store.state.selection
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: "Block list", subtitle: "What stays out while you focus.")

                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                SectionLabel(text: "Apps")
                                Spacer()
                                Text(summary(picked)).font(.system(size: 12.5)).foregroundStyle(.secondary)
                            }
                            if picked.applicationTokens.isEmpty && picked.categoryTokens.isEmpty {
                                Text("Pick the apps and categories that pull you away.")
                                    .foregroundStyle(.secondary)
                            } else {
                                VStack(alignment: .leading, spacing: 10) {
                                    ForEach(Array(picked.applicationTokens), id: \.self) { token in
                                        Label(token).labelStyle(.titleAndIcon)
                                    }
                                    ForEach(Array(picked.categoryTokens), id: \.self) { token in
                                        Label(token).labelStyle(.titleAndIcon)
                                    }
                                }
                            }
                            Button("Choose apps") {
                                selection = picked
                                picking = true
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                SectionLabel(text: "Websites")
                                Spacer()
                                Label("Synced with your Mac", systemImage: "icloud")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 8) {
                                TextField("youtube.com", text: $input)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                                    .submitLabel(.done)
                                    .onSubmit(add)
                                    .padding(12)
                                    .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                Button("Add", action: add).buttonStyle(ChipStyle(selected: true))
                            }
                            ForEach(store.state.sites, id: \.self) { site in
                                HStack {
                                    Text(String(site.prefix(1)).uppercased())
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Theme.background)
                                        .frame(width: 30, height: 30)
                                        .background(Theme.violet.opacity(0.85), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Text(site)
                                    Spacer()
                                    if !store.isLocked {
                                        Button {
                                            store.removeSite(site)
                                        } label: {
                                            Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                                        }
                                        .foregroundStyle(.secondary)
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            Text(store.isLocked
                                 ? "Deep focus: you can add, but not remove, until the session ends."
                                 : "Safari and other browsers show a Screen Time page for these sites.")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
        }
        .familyActivityPicker(isPresented: $picking, selection: $selection)
        .onChange(of: picking) { _, open in
            if !open { store.setSelection(selection) }
        }
    }

    private func add() {
        if store.addSite(input) { input = "" }
    }

    private func summary(_ s: FamilyActivitySelection) -> String {
        var parts: [String] = []
        if !s.applicationTokens.isEmpty { parts.append("\(s.applicationTokens.count) apps") }
        if !s.categoryTokens.isEmpty { parts.append("\(s.categoryTokens.count) categories") }
        if !s.webDomainTokens.isEmpty { parts.append("\(s.webDomainTokens.count) sites") }
        return parts.joined(separator: " · ")
    }
}

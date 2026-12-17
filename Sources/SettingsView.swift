import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var store = SettingsStore.shared
    @State private var testName = ""
    @State private var newExt = ""
    @State private var refresh = 0
    @State private var message: String?

    var body: some View {
        Form {
            fileTypesSection
            rulesSection
            testSection
            Section {
                Toggle("Match upper/lower case exactly", isOn: $store.caseSensitive)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 620, minHeight: 520)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            refresh += 1
        }
        .alert("Switchboard", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        } message: {
            Text(message ?? "")
        }
    }

    // MARK: Rules

    private var rulesSection: some View {
        Section {
            ForEach(store.rules) { rule in
                let i = store.rules.firstIndex(where: { $0.id == rule.id }) ?? 0
                RuleRow(rule: ruleBinding(rule.id),
                        canMoveUp: i > 0,
                        canMoveDown: i < store.rules.count - 1,
                        moveUp: { move(rule.id, by: -1) },
                        moveDown: { move(rule.id, by: 1) },
                        delete: { store.rules.removeAll { $0.id == rule.id } })
            }
            Button {
                store.rules.append(Rule())
            } label: {
                Label("Add Rule", systemImage: "plus")
            }
        } header: {
            Text("Rules")
        } footer: {
            Text("Checked top to bottom. The first rule whose text appears in the file name decides which app opens it.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func ruleBinding(_ id: UUID) -> Binding<Rule> {
        Binding(
            get: { store.rules.first { $0.id == id } ?? Rule() },
            set: { new in
                if let i = store.rules.firstIndex(where: { $0.id == id }) { store.rules[i] = new }
            })
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let i = store.rules.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard j >= 0, j < store.rules.count else { return }
        store.rules.swapAt(i, j)
    }

    // MARK: File types

    private var fileTypesSection: some View {
        Section {
            ForEach(store.fileTypes) { entry in
                FileTypeRow(entry: entry,
                            fallback: fallbackBinding(entry.id),
                            isRouted: { _ = refresh; return Router.isSwitchboardDefault(forExtension: entry.ext) }(),
                            route: { route(entry.ext) },
                            unroute: { unroute(entry.ext) },
                            remove: { remove(entry) })
            }
            HStack {
                TextField("New file types", text: $newExt, prompt: Text("Add file types, e.g. 3mf, stl, gcode"))
                    .labelsHidden()
                    .onSubmit(addType)
                Button("Add", action: addType)
                    .disabled(parsedExts.isEmpty)
            }
        } header: {
            Text("File types Switchboard handles")
        } footer: {
            Text("Only these file types go through Switchboard. Every other file type is ignored and opens exactly as it normally would. The app next to each type is used when no rule matches.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var parsedExts: [String] {
        newExt.split(whereSeparator: { $0 == "," || $0 == " " })
            .map { SettingsStore.normalize(String($0)) }
            .filter { !$0.isEmpty }
    }

    private func fallbackBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { store.fileTypes.first { $0.id == id }?.fallbackAppPath ?? "" },
            set: { new in
                if let i = store.fileTypes.firstIndex(where: { $0.id == id }) { store.fileTypes[i].fallbackAppPath = new }
            })
    }

    /// Add the typed file types and immediately make Switchboard the app that opens them.
    private func addType() {
        for e in parsedExts where !store.fileTypes.contains(where: { $0.ext == e }) {
            store.fileTypes.append(FileTypeEntry(ext: e))
            route(e)
        }
        newExt = ""
    }

    private func route(_ ext: String) {
        Router.makeSwitchboardDefault(forExtension: ext) { error in
            if let error { message = "Couldn't make Switchboard the default for .\(ext): \(error.localizedDescription)\n\nYou can also do it in Finder: Get Info on a .\(ext) file → Open with → Switchboard → Change All." }
            refresh += 1
        }
    }

    private func unroute(_ ext: String) {
        Router.restoreDefault(forExtension: ext) { error in
            if let error { message = error.localizedDescription }
            refresh += 1
        }
    }

    private func remove(_ entry: FileTypeEntry) {
        if Router.isSwitchboardDefault(forExtension: entry.ext) {
            Router.restoreDefault(forExtension: entry.ext) { _ in
                store.fileTypes.removeAll { $0.id == entry.id }
                refresh += 1
            }
        } else {
            store.fileTypes.removeAll { $0.id == entry.id }
        }
    }

    // MARK: Test

    private var testSection: some View {
        Section("Try a file name") {
            TextField("Test file name", text: $testName, prompt: Text("e.g. Benchy (U1).3mf"))
                .labelsHidden()
            if !testName.trimmingCharacters(in: .whitespaces).isEmpty {
                testResult
            }
        }
    }

    @ViewBuilder private var testResult: some View {
        switch Router.destination(forFileName: testName) {
        case .rule(let path, let text):
            ResultLine(path: path, text: "Matches “\(text)” → opens in \(AppInfo.name(path))")
        case .fallback(let path), .systemDefault(let path):
            ResultLine(path: path, text: "No rule matches → opens in \(AppInfo.name(path)) (default app)")
        case .unknown:
            Label("No rule matches and there's no default app for this file type. Switchboard will ask you which app to use.",
                  systemImage: "questionmark.circle")
                .foregroundStyle(.secondary)
        case .ignored:
            Label("Not one of your Switchboard file types, so Switchboard ignores it and it opens normally.",
                  systemImage: "minus.circle")
                .foregroundStyle(.secondary)
        }
    }
}

private struct ResultLine: View {
    let path: String
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: AppInfo.icon(path)).resizable().frame(width: 20, height: 20)
            Text(text)
        }
    }
}

struct RuleRow: View {
    @Binding var rule: Rule
    let canMoveUp: Bool
    let canMoveDown: Bool
    let moveUp: () -> Void
    let moveDown: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("On", isOn: $rule.enabled)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Turn this rule on or off")
            TextField("File name contains", text: $rule.text, prompt: Text("Name contains, e.g. (PrusaXL)"))
                .labelsHidden()
                .frame(minWidth: 160)
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            AppPickerButton(path: $rule.appPath)
            Menu {
                Button("Move Up", action: moveUp).disabled(!canMoveUp)
                Button("Move Down", action: moveDown).disabled(!canMoveDown)
                Divider()
                Button("Delete Rule", role: .destructive, action: delete)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .opacity(rule.enabled ? 1 : 0.5)
    }
}

struct FileTypeRow: View {
    let entry: FileTypeEntry
    @Binding var fallback: String
    let isRouted: Bool
    let route: () -> Void
    let unroute: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(".\(entry.ext)")
                .font(.body.monospaced())
                .frame(width: 64, alignment: .leading)
            AppPickerButton(path: $fallback, placeholder: "Choose default app…")
            Spacer()
            if isRouted {
                Label("Active", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .labelStyle(.titleAndIcon)
            } else {
                Label("Not active", systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                    .labelStyle(.titleAndIcon)
                    .help("macOS isn't sending .\(entry.ext) files to Switchboard yet")
                Button("Fix", action: route)
                    .help("Make Switchboard the app that opens .\(entry.ext) files")
            }
            Button(role: .destructive, action: remove) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Remove this file type")
        }
    }
}

struct AppPickerButton: View {
    @Binding var path: String
    var placeholder = "Choose App…"

    var body: some View {
        Button {
            if let p = AppInfo.chooseApp(message: "Choose the app that should open these files") {
                path = p
            }
        } label: {
            HStack(spacing: 6) {
                if AppInfo.exists(path) {
                    Image(nsImage: AppInfo.icon(path)).resizable().frame(width: 16, height: 16)
                    Text(AppInfo.name(path)).lineLimit(1)
                } else if !path.isEmpty {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("App not found").lineLimit(1)
                } else {
                    Text(placeholder).foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 160, alignment: .leading)
        }
    }
}

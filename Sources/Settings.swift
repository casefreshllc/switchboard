import AppKit
import UniformTypeIdentifiers

/// One "if the file name contains X, open it with app Y" rule.
struct Rule: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var text: String = ""
    var appPath: String = ""
    var enabled: Bool = true
}

/// A file type Switchboard handles, plus the app to use when no rule matches.
struct FileTypeEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var ext: String
    var fallbackAppPath: String = ""
}

private struct SavedSettings: Codable {
    var rules: [Rule]
    var fileTypes: [FileTypeEntry]
    var caseSensitive: Bool
}

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private let key = "SwitchboardSettings.v1"
    private var loading = true

    @Published var rules: [Rule] = [] { didSet { save() } }
    @Published var fileTypes: [FileTypeEntry] = [] { didSet { save() } }
    @Published var caseSensitive = false { didSet { save() } }

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(SavedSettings.self, from: data) {
            rules = saved.rules
            fileTypes = saved.fileTypes
            caseSensitive = saved.caseSensitive
        } else {
            // First launch: start with Steven's two examples, apps not chosen yet.
            rules = [Rule(text: "(PrusaXL)"), Rule(text: "(U1)")]
            fileTypes = [FileTypeEntry(ext: "3mf")]
        }
        loading = false
    }

    private func save() {
        guard !loading else { return }
        let saved = SavedSettings(rules: rules, fileTypes: fileTypes, caseSensitive: caseSensitive)
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Is this one of the file types Switchboard is told to handle?
    func handles(extension ext: String) -> Bool {
        let e = Self.normalize(ext)
        return !e.isEmpty && fileTypes.contains { $0.ext == e }
    }

    func fallbackPath(forExtension ext: String) -> String? {
        let e = Self.normalize(ext)
        return fileTypes.first { $0.ext == e && !$0.fallbackAppPath.isEmpty }?.fallbackAppPath
    }

    func setFallback(_ path: String, forExtension ext: String) {
        let e = Self.normalize(ext)
        guard !e.isEmpty else { return }
        if let i = fileTypes.firstIndex(where: { $0.ext == e }) {
            fileTypes[i].fallbackAppPath = path
        } else {
            fileTypes.append(FileTypeEntry(ext: e, fallbackAppPath: path))
        }
    }

    static func normalize(_ ext: String) -> String {
        var e = ext.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while e.hasPrefix(".") { e.removeFirst() }
        return e
    }
}

struct SimpleError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum AppInfo {
    static func exists(_ path: String) -> Bool {
        !path.isEmpty && FileManager.default.fileExists(atPath: path)
    }

    static func isSelf(_ url: URL) -> Bool {
        if url.standardizedFileURL.path == Bundle.main.bundleURL.standardizedFileURL.path { return true }
        if let id = Bundle(url: url)?.bundleIdentifier, id == Bundle.main.bundleIdentifier { return true }
        return false
    }

    /// An app we can actually hand files to (exists, and isn't Switchboard itself).
    static func usable(_ path: String) -> Bool {
        exists(path) && !isSelf(URL(fileURLWithPath: path))
    }

    static func name(_ path: String) -> String {
        ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    static func icon(_ path: String) -> NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    static func chooseApp(message: String) -> String? {
        let panel = NSOpenPanel()
        panel.message = message
        panel.prompt = "Choose"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

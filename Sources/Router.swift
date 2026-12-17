import AppKit
import UniformTypeIdentifiers

enum Destination {
    case rule(appPath: String, ruleText: String)
    case fallback(appPath: String)
    case systemDefault(appPath: String)
    case unknown
    /// Not a file type Switchboard handles: open it however macOS normally would.
    case ignored(appPath: String?)
}

private final class ErrorBox { var messages: [String] = [] }

enum Router {
    /// Decide which app a file name should open in.
    static func destination(forFileName name: String, store: SettingsStore = .shared) -> Destination {
        let ext = (name as NSString).pathExtension
        guard store.handles(extension: ext) else {
            return .ignored(appPath: otherApp(forExtension: ext)?.path)
        }
        let options: String.CompareOptions = store.caseSensitive ? [] : [.caseInsensitive]
        for rule in store.rules where rule.enabled {
            let text = rule.text.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, AppInfo.usable(rule.appPath) else { continue }
            if name.range(of: text, options: options) != nil {
                return .rule(appPath: rule.appPath, ruleText: text)
            }
        }
        if let fb = store.fallbackPath(forExtension: ext), AppInfo.usable(fb) {
            return .fallback(appPath: fb)
        }
        if let app = otherApp(forExtension: ext) {
            return .systemDefault(appPath: app.path)
        }
        return .unknown
    }

    /// The app macOS would use for this type, skipping Switchboard itself.
    private static func otherApp(forExtension ext: String) -> URL? {
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return nil }
        if let app = NSWorkspace.shared.urlForApplication(toOpen: type), !AppInfo.isSelf(app) {
            return app
        }
        return NSWorkspace.shared.urlsForApplications(toOpen: type).first { !AppInfo.isSelf($0) }
    }

    /// Open each file in its matching app. Calls completion on the main thread when done.
    static func open(_ urls: [URL], completion: @escaping () -> Void) {
        var groups: [String: [URL]] = [:]
        for url in urls {
            var appPath: String?
            switch destination(forFileName: url.lastPathComponent) {
            case .rule(let p, _), .fallback(let p), .systemDefault(let p):
                appPath = p
            case .ignored(let p):
                // Only reached if a non-listed file is sent to Switchboard by hand
                // (Open With). Pass it straight on; with no other app, do nothing.
                appPath = p
            case .unknown:
                let ext = SettingsStore.normalize(url.pathExtension)
                let label = ext.isEmpty ? "this file" : ".\(ext) files"
                if let chosen = AppInfo.chooseApp(message: "No rule matched \"\(url.lastPathComponent)\" and there's no default app for \(label). Choose the app to use when no rule matches.") {
                    SettingsStore.shared.setFallback(chosen, forExtension: ext)
                    appPath = chosen
                }
            }
            if let p = appPath { groups[p, default: []].append(url) }
        }

        guard !groups.isEmpty else { completion(); return }

        let group = DispatchGroup()
        let errors = ErrorBox()
        for (path, files) in groups {
            group.enter()
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.open(files, withApplicationAt: URL(fileURLWithPath: path), configuration: config) { _, error in
                DispatchQueue.main.async {
                    if let error {
                        errors.messages.append("\(AppInfo.name(path)): \(error.localizedDescription)")
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            if !errors.messages.isEmpty {
                let alert = NSAlert()
                alert.messageText = "Switchboard couldn't open everything"
                alert.informativeText = errors.messages.joined(separator: "\n")
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
            completion()
        }
    }

    // MARK: - Default-app handling

    static func currentDefaultApp(forExtension ext: String) -> URL? {
        guard let type = UTType(filenameExtension: SettingsStore.normalize(ext)) else { return nil }
        return NSWorkspace.shared.urlForApplication(toOpen: type)
    }

    static func isSwitchboardDefault(forExtension ext: String) -> Bool {
        currentDefaultApp(forExtension: ext).map(AppInfo.isSelf) ?? false
    }

    /// Make Switchboard the default app for a file type, remembering the old default as the fallback.
    static func makeSwitchboardDefault(forExtension ext: String, completion: @escaping (Error?) -> Void) {
        let e = SettingsStore.normalize(ext)
        guard let type = UTType(filenameExtension: e) else {
            completion(SimpleError("macOS doesn't recognize .\(e) as a file type.")); return
        }
        if let current = NSWorkspace.shared.urlForApplication(toOpen: type), !AppInfo.isSelf(current),
           SettingsStore.shared.fallbackPath(forExtension: e) == nil {
            SettingsStore.shared.setFallback(current.path, forExtension: e)
        }
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type) { error in
            DispatchQueue.main.async { completion(error) }
        }
    }

    /// Hand the file type back to its fallback app.
    static func restoreDefault(forExtension ext: String, completion: @escaping (Error?) -> Void) {
        let e = SettingsStore.normalize(ext)
        guard let type = UTType(filenameExtension: e) else {
            completion(SimpleError("macOS doesn't recognize .\(e) as a file type.")); return
        }
        guard let fb = SettingsStore.shared.fallbackPath(forExtension: e), AppInfo.usable(fb) else {
            completion(SimpleError("Choose a default app for .\(e) first, so macOS has something to switch back to.")); return
        }
        NSWorkspace.shared.setDefaultApplication(at: URL(fileURLWithPath: fb), toOpen: type) { error in
            DispatchQueue.main.async { completion(error) }
        }
    }
}

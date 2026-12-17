import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Stay out of the Dock while just routing files; the settings window switches this to .regular.
app.setActivationPolicy(.accessory)
app.run()

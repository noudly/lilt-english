import AppKit
import InputMethodKit

private let app = NSApplication.shared
private let bundle = Bundle.main
private let connection = bundle.object(forInfoDictionaryKey:"InputMethodConnectionName") as! String
private let server = IMKServer(name:connection,bundleIdentifier:bundle.bundleIdentifier!)
app.setActivationPolicy(.accessory)
guard server != nil, LiltInputController.sharedEngine != nil else { exit(1) }
withExtendedLifetime(server) { app.run() }

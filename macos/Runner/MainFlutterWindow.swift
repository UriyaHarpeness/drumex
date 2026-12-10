import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    // Shown until Flutter draws its first frame.
    flutterViewController.backgroundColor = NSColor.windowBackgroundColor
    self.contentViewController = flutterViewController
    self.minSize = NSSize(width: 480, height: 480)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerBookmarks(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()

    // Attaching the Flutter view resets the frame, so size the window once that has settled.
    DispatchQueue.main.async {
      self.setContentSize(NSSize(width: 1280, height: 828))
      self.center()
    }
  }
}

/// Security-scoped bookmarks, so a library folder picked once stays readable in later runs of
/// the sandboxed app. "create" takes a path and returns the bookmark (base64); "resolve" takes
/// a bookmark, starts accessing it and returns its path, or nil when it can't be reached.
private func registerBookmarks(_ messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(name: "drumex/bookmarks", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    switch call.method {
    case "create":
      guard let path = call.arguments as? String else {
        result(FlutterError(code: "args", message: "expected a path", details: nil))
        return
      }
      do {
        let data = try URL(fileURLWithPath: path, isDirectory: true).bookmarkData(
          options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        result(data.base64EncodedString())
      } catch {
        result(FlutterError(code: "bookmark", message: error.localizedDescription, details: nil))
      }
    case "resolve":
      guard let text = call.arguments as? String, let data = Data(base64Encoded: text) else {
        result(nil)
        return
      }
      var stale = false
      guard
        let url = try? URL(
          resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
          bookmarkDataIsStale: &stale),
        url.startAccessingSecurityScopedResource()
      else {
        result(nil)
        return
      }
      result(url.path)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.minSize = NSSize(width: 480, height: 480)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    // Attaching the Flutter view resets the frame, so size the window once that has settled.
    DispatchQueue.main.async {
      self.setContentSize(NSSize(width: 1280, height: 828))
      self.center()
    }
  }
}

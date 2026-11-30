import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  static let frameAutosaveKey = NSWindow.FrameAutosaveName("MewsicMainWindow")
  static let defaultSize = NSSize(width: 1320, height: 840)

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    self.minSize = NSSize(width: 420, height: 520)

    restoreOrApplyDefaultFrame(usingName: Self.frameAutosaveKey)

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(persistFrame),
      name: NSWindow.willCloseNotification,
      object: self
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(persistFrame),
      name: NSApplication.willTerminateNotification,
      object: nil
    )

    RegisterGeneratedPlugins(registry: flutterViewController)

    let messenger = flutterViewController.engine.binaryMessenger
    LinkRouter.shared.attach(to: messenger)
    SpotlightIndexer.shared.attach(to: messenger)
    CatalogLocation.attach(to: messenger)
    FolderAccess.attach(to: messenger)

    super.awakeFromNib()
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func restoreOrApplyDefaultFrame(usingName name: NSWindow.FrameAutosaveName) {
    if !self.setFrameUsingName(name) {
      applyDefaultFrame()
    }
    self.setFrameAutosaveName(name)
  }

  func applyDefaultFrame() {
    if let screen = self.screen ?? NSScreen.main {
      let visible = screen.visibleFrame
      let width = min(Self.defaultSize.width, visible.width)
      let height = min(Self.defaultSize.height, visible.height)
      let origin = NSPoint(
        x: visible.midX - width / 2,
        y: visible.midY - height / 2
      )
      self.setFrame(
        NSRect(origin: origin, size: NSSize(width: width, height: height)),
        display: true
      )
    } else {
      self.setContentSize(Self.defaultSize)
      self.center()
    }
  }

  @objc private func persistFrame() {
    // Fullscreen uses the display's whole frame; keep the windowed size instead.
    guard !styleMask.contains(.fullScreen) else { return }
    saveFrame(usingName: Self.frameAutosaveKey)
  }
}

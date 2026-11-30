import Cocoa
import FlutterMacOS
import XCTest

@testable import Mewsic

class RunnerTests: XCTestCase {

  func testWindowSizeIsRememberedAndRestored() {
    let testKey = NSWindow.FrameAutosaveName("MewsicTestWindowFrame_\(UUID().uuidString)")
    defer { NSWindow.removeFrame(usingName: testKey) }

    // First launch: no saved frame yet -> applies comfortable default size.
    let first = MainFlutterWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    first.restoreOrApplyDefaultFrame(usingName: testKey)
    XCTAssertGreaterThanOrEqual(first.frame.width, 1000)
    XCTAssertGreaterThanOrEqual(first.frame.height, 620)

    // User resizes the window and closes it.
    let target = NSRect(x: 120, y: 140, width: 1120, height: 730)
    first.setFrame(target, display: false)
    first.saveFrame(usingName: testKey)

    // Next launch: a fresh window restores the saved dimensions.
    let second = MainFlutterWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    second.restoreOrApplyDefaultFrame(usingName: testKey)
    XCTAssertEqual(second.frame.width, target.width, accuracy: 2.0)
    XCTAssertEqual(second.frame.height, target.height, accuracy: 2.0)
  }

}

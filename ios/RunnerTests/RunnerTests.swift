import AVFAudio
import Foundation
import XCTest

final class RunnerTests: XCTestCase {
  func testSavesStayOutOfCloudBackup() throws {
    let directory = try XCTUnwrap(
      FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    ).appendingPathComponent("Flitfold", isDirectory: true)
    let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isExcludedFromBackupKey])
    XCTAssertEqual(values.isDirectory, true)
    XCTAssertEqual(values.isExcludedFromBackup, true)
  }

  func testAllPackagedSoundsDecodeOffline() throws {
    let audio = Bundle.main.bundleURL.appendingPathComponent(
      "Frameworks/App.framework/flutter_assets/assets/audio", isDirectory: true)
    let names = ["tap", "escape", "block", "chain", "hint", "undo", "win", "fail", "valley"]
    for name in names {
      let player = try AVAudioPlayer(contentsOf: audio.appendingPathComponent("\(name).wav"))
      XCTAssertGreaterThan(player.duration, 0.05, name)
      if name == "valley" {
        XCTAssertEqual(player.duration, 48, accuracy: 0.025)
      }
    }
  }
}

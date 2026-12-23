import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import XCTest

@testable import Boopify

final class VectorTests: XCTestCase {
  private let catalog = Catalog.shared
  private let exportPath = ProcessInfo.processInfo.environment["BOOPIFY_PNG_TESTS"]

  private func bitmap(
    _ asset: IconData, _ style: BopStyle, _ state: BopState, dark: Bool,
    time: Double = 0, motion: Bool = true, progress: Double? = nil,
    pixels: Int = 120, tint: String? = nil
  ) throws -> Data {
    let variant = try XCTUnwrap(asset.styles[style.rawValue])
    let ctx = try XCTUnwrap(
      CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
        bytesPerRow: 4 * pixels, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: 1, y: -1)
    let ink = rgb(dark ? "#f6f6f8" : "#202023")
    let painter = Painter(ink: ink, tint: tint.map { rgb($0) } ?? ink, opacity: 0.2, dark: dark)
    painter.draw(
      variant, on: ctx, side: CGFloat(pixels), state: state, time: time, progress: progress,
      motion: motion)
    let bytes = Data(bytes: try XCTUnwrap(ctx.data), count: pixels * pixels * 4)
    if let folder = exportPath, pixels == 120 {
      let name = [
        asset.slug, style.rawValue, state.rawValue, dark ? "dark" : "light", String(Int(time)),
      ].joined(separator: "_")
      let file = URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")
      let destination = try XCTUnwrap(
        CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil))
      CGImageDestinationAddImage(destination, try XCTUnwrap(ctx.makeImage()), nil)
      XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
    return bytes
  }

  func testMasksGradientsAndMovement() throws {
    for name in [
      "camera", "bell", "chat", "magic-link", "piggy-bank", "wallet", "music", "payment-terminal",
      "folder", "send", "star", "upload",
    ] {
      let item = try XCTUnwrap(catalog.read(name, bundle: .main), name)
      for style in BopStyle.allCases {
        let duration = try XCTUnwrap(item.styles[style.rawValue]).duration
        for dark in [true, false] {
          let rest = try bitmap(item, style, .idle, dark: dark)
          let mid = try bitmap(item, style, .action, dark: dark, time: floor(duration * 0.34))
          let end = try bitmap(item, style, .action, dark: dark, time: duration)
          XCTAssertEqual(rest, end)
          XCTAssertNotEqual(rest, mid, "No movement in \(name) \(style)")
          let strongest = stride(from: 3, to: rest.count, by: 4).map { rest[$0] }.max() ?? 0
          if style == .tonal && name == "star" {
            XCTAssertEqual(strongest, 133, accuracy: 1)
          } else {
            XCTAssertGreaterThan(strongest, 200, "\(name) \(style)")
          }
        }
      }
    }
  }

  func testGlassOcclusion() throws {
    let headphones = try XCTUnwrap(catalog.read("headphones", bundle: .main))
    for style in [BopStyle.glass, .colorGlass] {
      for dark in [false,true] {
        let pixels = try bitmap(headphones, style, .idle, dark: dark, pixels: 116)
        var count = 0, total = 0, mismatches = 0
        for y in 45..<74 {
          for x in 3..<40 {
            let left = Int(pixels[4 * (116*y + x) + 3])
            let right = Int(pixels[4 * (116*y + 115 - x) + 3])
            guard left > 90, right > 90 else { continue }
            total += left - right
            count += 1
            if abs(left - right) > 24 { mismatches += 1 }
          }
        }
        XCTAssertGreaterThan(count, 500)
        XCTAssertLessThan(abs(total), 2 * count)
        XCTAssertLessThan(mismatches, count / 40)
      }
    }
    // Include the revised and overlapping shapes in the optional web comparison.
    for slug in [
      "headphones", "heart", "cloud", "email-draft", "camera-flash", "bank-transfer",
      "menu", "refresh", "mention", "retry", "offline-cloud", "unlock",
    ] {
      let icon = try XCTUnwrap(catalog.read(slug, bundle: .main))
      for style in [BopStyle.glass, .colorGlass] {
        let duration = try XCTUnwrap(icon.styles[style.rawValue]).duration
        for dark in [false, true] {
          for t in [0.0, 0.24, 0.48, 0.75] {
            let pixels = try bitmap(icon, style, t == 0 ? .idle : .action, dark: dark,
              time: floor(t * duration))
            XCTAssertTrue(pixels.contains { $0 > 100 }, "Empty \(slug) \(style)")
          }
        }
      }
    }
  }

  func testBundledIcons() throws {
    let urls = try XCTUnwrap(
      Bundle.module.urls(forResourcesWithExtension: "bop", subdirectory: "boopify"))
    XCTAssertEqual(urls.count, 100)
    for url in urls {
      let name = url.deletingPathExtension().lastPathComponent
      let item = try XCTUnwrap(catalog.read(name, bundle: .main))
      XCTAssertEqual(item.styles.count, BopStyle.allCases.count)
      XCTAssertEqual(String(decoding: item.sound.prefix(4), as: UTF8.self), "RIFF")
      for style in BopStyle.allCases {
        for dark in [false, true] {
          let pixels = try bitmap(item, style, .idle, dark: dark, pixels: 36)
          XCTAssertTrue(pixels.contains { $0 > 100 }, "Empty \(name) \(style)")
        }
      }
    }
  }

  func testPlayback() throws {
    let icon = try XCTUnwrap(catalog.read("camera", bundle: .main))
    XCTAssertTrue(icon === catalog.read("camera", bundle: .main))
    XCTAssertNil(catalog.read("../camera", bundle: .main))
    XCTAssertNil(catalog.read("invalid-icon-name", bundle: .main))
    for cue in [BopState.action, .success, .error] {
      let player = try AVAudioPlayer(data: try XCTUnwrap(catalog.cue(cue, for: icon)))
      XCTAssertTrue(player.duration > 0)
      XCTAssertEqual(player.numberOfChannels, 2)
    }
    let rest = try bitmap(icon, .duotone, .idle, dark: false, pixels: 80)
    let still = try bitmap(
      icon, .duotone, .action, dark: false, time: 220, motion: false, pixels: 80)
    XCTAssertEqual(rest, still)
    XCTAssertNotEqual(
      rest,
      try bitmap(icon, .duotone, .action, dark: false, motion: false, progress: 0.25, pixels: 80))
    XCTAssertNotEqual(
      rest, try bitmap(icon, .duotone, .idle, dark: false, pixels: 80, tint: "#da2033"))
    for state in [BopState.pending, .success, .error] {
      let a = try bitmap(icon, .duotone, state, dark: false, time: 30)
      let b = try bitmap(icon, .duotone, state, dark: false, time: 320)
      XCTAssertNotEqual(a, b)
      XCTAssertEqual(
        try bitmap(icon, .duotone, state, dark: false, time: 70, motion: false, pixels: 80),
        try bitmap(icon, .duotone, state, dark: false, time: 590, motion: false, pixels: 80))
    }
  }
}

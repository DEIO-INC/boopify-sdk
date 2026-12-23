import AVFoundation
import SwiftUI

/// Native vector artwork. A standalone icon plays on tap. To use your own
/// button, set trigger to .manual and change playKey or supply a BopState.
public struct BopIcon: View {
  private let name: String
  private let style: BopStyle
  private let size: CGFloat
  private let color: Color?
  private let fill: Color?
  private let opacity: CGFloat
  private let dark: Bool?
  private let speed: Double
  private let motion: Bool
  private let sound: Bool
  private let volume: Double
  private let label: String?
  private let trigger: BopTrigger
  private let state: BopState?
  private let playKey: Int
  private let progress: Double?
  private let bundle: Bundle

  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var data: IconData?
  @State private var failed = false
  @State private var start = Date.distantPast
  @State private var running = false
  @State private var phase: BopState = .idle
  @State private var completion: Task<Void, Never>?
  @State private var audio: AVAudioPlayer?

  public init(
    _ name: String, style: BopStyle = .outline, size: CGFloat = 24,
    color: Color? = nil, fill: Color? = nil, opacity: CGFloat = 0.2,
    dark: Bool? = nil, speed: Double = 1, motion: Bool = true,
    sound: Bool = false, volume: Double = 0.55, label: String? = nil,
    trigger: BopTrigger = .tap, state: BopState? = nil,
    playKey: Int = 0, progress: Double? = nil, bundle: Bundle = .main
  ) {
    self.name = name
    self.style = style
    self.size = max(1, size)
    self.color = color
    self.fill = fill
    self.opacity = min(1, max(0, opacity))
    self.dark = dark
    self.speed = min(3, max(0.25, speed))
    self.motion = motion
    self.sound = sound
    self.volume = min(1, max(0, volume))
    self.label = label
    self.trigger = trigger
    self.state = state
    self.playKey = playKey
    self.progress = progress
    self.bundle = bundle
  }

  private var canMove: Bool { !reduce && motion && progress == nil }
  private var interactive: Bool { trigger == .tap && state == nil && progress == nil }
  private var showing: BopState {
    if let state, state != .idle { return state }
    return progress != nil ? .action : state ?? phase
  }

  public var body: some View {
    Group {
      if interactive {
        Button {
          begin(.action)
        } label: {
          picture.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label ?? data?.action ?? name))
      } else {
        picture.accessibilityElement(children: .ignore)
          .accessibilityHidden(label == nil)
          .accessibilityLabel(Text(label ?? ""))
          .accessibilityValue(Text(showing == .action || showing == .idle ? "" : showing.rawValue))
      }
    }
    .task(id: bundle.bundlePath + "/" + name) {
      reset()
      failed = false
      data = nil
      let slug = name
      let source = bundle
      let asset = await Task.detached(priority: .userInitiated) {
        Catalog.shared.read(slug, bundle: source)
      }.value
      guard !Task.isCancelled else { return }
      data = asset
      failed = asset == nil
      if asset != nil { begin(state ?? (trigger == .appear ? .action : .idle)) }
    }
    .onChange(of: state) { newValue in begin(newValue ?? .idle) }
    .onChange(of: playKey) { _ in begin(state ?? .action) }
    .onChange(of: canMove) { _ in begin(state ?? .idle, quiet: true) }
    .onChange(of: speed) { _ in begin(state ?? phase, quiet: true) }
    .onChange(of: style) { _ in begin(state ?? .idle, quiet: true) }
    .onChange(of: sound) { value in if !value { stopAudio() } }
    .onChange(of: volume) { value in audio?.volume = Float(value) }
    .onDisappear { reset() }
  }

  private var night: Bool { dark ?? (scheme == .dark) }
  private func resolve(_ value: Color?, fallback: CGColor) -> CGColor {
    guard let value else { return fallback }
    if let direct = value.cgColor { return direct }
    #if canImport(UIKit)
      let traits = UITraitCollection(userInterfaceStyle: night ? .dark : .light)
      return UIColor(value).resolvedColor(with: traits).cgColor
    #elseif canImport(AppKit)
      return NSColor(value).usingColorSpace(.sRGB)?.cgColor ?? fallback
    #else
      return fallback
    #endif
  }

  @ViewBuilder private var picture: some View {
    if let data, data.slug == name, let drawing = data.styles[style.rawValue] {
      let ink = resolve(color, fallback: rgb(night ? "#f6f6f8" : "#202023"))
      let painter = Painter(
        ink: ink, tint: resolve(fill, fallback: ink), opacity: opacity, dark: night)
      let stage = showing
      TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !running)) { clock in
        let ms = running ? max(0, clock.date.timeIntervalSince(start) * 1000 * speed) : 0
        Canvas { context, bounds in
          context.withCGContext { cg in
            painter.draw(
              drawing, on: cg, side: min(bounds.width, bounds.height),
              state: stage, time: ms, progress: progress, motion: canMove && running)
          }
        }
      }.frame(width: size, height: size)
    } else if failed {
      Image(systemName: "questionmark.square.dashed").resizable().frame(width: size, height: size)
    } else {
      Color.clear.frame(width: size, height: size)
    }
  }

  private func begin(_ event: BopState, quiet: Bool = false) {
    reset()
    guard let data, let variant = data.styles[style.rawValue] else { return }
    phase = event
    if !quiet, sound, volume > 0, progress == nil,
      let bytes = Catalog.shared.cue(event, for: data),
      let player = try? AVAudioPlayer(data: bytes)
    {
      player.volume = Float(volume)
      audio = player
      player.play()
    }
    guard canMove && event != .idle && variant.duration(for: event) > 0 else { return }
    start = Date()
    running = true
    guard event != .pending else { return }
    let duration = variant.duration(for: event) / speed
    completion = Task { @MainActor in
      try? await Task.sleep(nanoseconds: UInt64(min(60000, max(0, duration)) * 1_000_000))
      guard !Task.isCancelled else { return }
      running = false
      if event == .action { phase = .idle }
    }
  }

  private func stopAudio() {
    audio?.stop()
    audio = nil
  }
  private func reset() {
    completion?.cancel()
    completion = nil
    running = false
    phase = .idle
    stopAudio()
  }
}

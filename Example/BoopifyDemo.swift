import Boopify
import SwiftUI

@main struct BoopifyDemo: App {
  var body: some Scene { WindowGroup { Demo() } }
}

struct Demo: View {
  @State private var stage: BopState = .idle
  @State private var replay = 0
  @State private var muted = true
  @State private var night = false
  private let samples = [
    "lock", "mail", "magic-link", "shield", "bell", "folder",
    "wallet", "music", "shopping-bag",
  ]
  private var ink: Color {
    night ? Color(red: 0.58, green: 0.74, blue: 1) : Color(red: 0.06, green: 0.3, blue: 0.85)
  }
  private var paper: Color {
    night ? Color(red: 0.08, green: 0.11, blue: 0.16) : Color(red: 0.94, green: 0.96, blue: 0.99)
  }
  private var panel: Color { night ? .white.opacity(0.075) : .white }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        HStack {
          Text("Boopify").font(.title.bold()).tracking(-1.2)
          Spacer()
          Button(muted ? "Sound off" : "Sound on") { muted.toggle() }
          Button(night ? "Light" : "Dark") { night.toggle() }
        }.font(.subheadline.weight(.medium)).buttonStyle(.bordered)
        Button {
          stage = .action
          replay += 1
        } label: {
          VStack(spacing: 20) {
            BopIcon(
              "camera", style: .duotone, size: 130, color: ink,
              sound: !muted, trigger: .manual, state: stage, playKey: replay)
            Text("Take photo").font(.subheadline.bold())
          }.padding(.vertical, 26).frame(maxWidth: .infinity)
            .background(ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 26))
        }.accessibilityLabel("Take photo")
        HStack {
          ForEach([BopState.idle, .pending, .success, .error], id: \.self) { value in
            Button {
              stage = value
              replay += 1
            } label: {
              Text(value.rawValue.capitalized).font(.footnote.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 39)
                .foregroundStyle(stage == value ? .white : Color.primary)
                .background(stage == value ? Color.blue : panel, in: Capsule())
            }
          }
        }
        Text("Nine styles").font(.title2.bold()).tracking(-0.7)
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10
        ) {
          ForEach(Array(BopStyle.allCases.enumerated()), id: \.offset) { index, style in
            VStack(spacing: 8) {
              BopIcon(
                samples[index], style: style, size: 54, sound: !muted,
                label: samples[index].capitalized)
              Text(style.rawValue.replacingOccurrences(of: "-", with: " ").capitalized)
                .font(.caption.weight(.medium)).lineLimit(1)
            }.frame(maxWidth: .infinity, minHeight: 108)
              .background(panel, in: RoundedRectangle(cornerRadius: 17))
          }
        }
      }.padding(19)
    }.background(paper.ignoresSafeArea()).tint(ink)
      .preferredColorScheme(night ? .dark : .light)
  }
}

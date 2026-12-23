import CoreGraphics
import Foundation

/// The nine finishes available on every Boopify drawing.
public enum BopStyle: String, CaseIterable, Sendable {
  case outline, solid, duotone, tonal, glass
  case colorGlass = "color-glass"
  case enamel
  case pocketInk = "pocket-ink"
  case chums
}

public enum BopState: String, CaseIterable, Sendable {
  case idle, action, pending, success, error
}

public enum BopTrigger: String, Sendable {
  case tap, appear, manual
}

struct Stop: Decodable {
  let at: CGFloat
  let color: String
  let alpha: CGFloat
}

struct Gradient: Decodable {
  let axis: [CGFloat]
  let stops: [Stop]
}

struct Keyframe: Decodable {
  let t: Double
  let v: [CGFloat]
  let ease: [CGFloat]?
}

func sampleFrames(_ frames: [Keyframe]?, at time: Double?) -> [CGFloat]? {
  guard let time, let frames, let first = frames.first,
    let last = frames.last, time >= first.t
  else { return nil }
  if time >= last.t { return last.v }
  var lo = 0
  var hi = frames.count - 1
  while hi - lo > 1 {
    let mid = (lo + hi) / 2
    if frames[mid].t <= time { lo = mid } else { hi = mid }
  }
  let lhs = frames[lo]
  let rhs = frames[hi]
  guard rhs.t > lhs.t, lhs.v.count == rhs.v.count else { return lhs.v }
  let t = eased(CGFloat((time - lhs.t) / (rhs.t - lhs.t)), lhs.ease)
  return zip(lhs.v, rhs.v).map { $0 + ($1 - $0) * t }
}

struct Layer: Decodable {
  let children: [Layer]?
  let cmd: String?
  let p: [CGFloat]?
  let frames: [Keyframe]?
  let matrix: [CGFloat]?
  let clip: [CGFloat]?
  let fill: String?
  let stroke: String?
  let dash: [CGFloat]?
  let width: CGFloat?
  let alpha: CGFloat?
  let fillAlpha: CGFloat?
  let first: Bool?
  let isolate: Bool?
  let intersect: Bool?
  let blur: CGFloat?
  let shadow: [CGFloat]?
  let shadowColor: String?
  let rim: String?

  // Times are absolute source milliseconds. Shapes interpolate matching
  // control points, groups interpolate affine matrices, opacity and dash.
  func pose(_ time: Double?) -> [CGFloat]? {
    sampleFrames(frames, at: time)
  }

  func path(_ points: [CGFloat]) -> CGPath? {
    guard let cmd else { return nil }
    let result = CGMutablePath()
    var i = 0
    func point() -> CGPoint {
      defer { i += 2 }
      return CGPoint(x: points[i], y: points[i + 1])
    }
    for op in cmd.utf8 {
      switch op {
      case 77 where i + 2 <= points.count: result.move(to: point())
      case 76 where i + 2 <= points.count: result.addLine(to: point())
      case 81 where i + 4 <= points.count:
        let c = point()
        result.addQuadCurve(to: point(), control: c)
      case 67 where i + 6 <= points.count:
        let c1 = point()
        let c2 = point()
        result.addCurve(to: point(), control1: c1, control2: c2)
      case 90: result.closeSubpath()
      default: return nil
      }
    }
    return result
  }
}

func eased(_ progress: CGFloat, _ controls: [CGFloat]?) -> CGFloat {
  guard let c = controls, c.count == 4, progress > 0, progress < 1 else { return progress }
  func cubic(_ t: CGFloat, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
    let u = 1 - t
    return 3 * u * u * t * x + 3 * u * t * t * y + t * t * t
  }
  var low: CGFloat = 0
  var high: CGFloat = 1
  for _ in 0..<14 {
    let mid = (low + high) / 2
    if cubic(mid, c[0], c[2]) < progress { low = mid } else { high = mid }
  }
  return cubic((low + high) / 2, c[1], c[3])
}

struct Scene: Decodable {
  let size: CGFloat
  let nodes: [Layer]
  let paints: [String: Gradient]?
}

struct Drawing: Decodable {
  let duration: Double
  let light: Scene
  let dark: Scene?
  let rest: Scene?
  let restDark: Scene?
  let gestures: [String: [Keyframe]]?

  func duration(for state: BopState) -> Double {
    state == .action ? duration : (gestures?[state.rawValue]?.last?.t ?? 0)
  }

  func response(_ state: BopState, time: Double, motion: Bool) -> [CGFloat]? {
    guard let keys = gestures?[state.rawValue], let end = keys.last?.t, end > 0
    else { return nil }
    let ms: Double
    if state == .pending {
      ms = motion ? time.truncatingRemainder(dividingBy: end) : end * 0.46
    } else {
      ms = motion ? time : end
    }
    guard let pose = sampleFrames(keys, at: ms), pose.count == 6 else { return nil }
    return pose
  }

  func scene(dark useDark: Bool, live: Bool) -> Scene {
    if !live {
      if useDark, let restDark { return restDark }
      if let rest { return rest }
    }
    return useDark ? dark ?? light : light
  }
}

final class IconData: Decodable, @unchecked Sendable {
  let slug: String
  let schema: Int
  let name: String
  let action: String
  let sound: Data
  let styles: [String: Drawing]
}

/// Data is immutable after decoding. NSCache is safe for concurrent lookups.
final class Catalog: @unchecked Sendable {
  static let shared = Catalog()
  private let cache = NSCache<NSString, IconData>()

  private init() {
    cache.totalCostLimit = 12 * 1024 * 1024
    cache.countLimit = 64
  }

  func read(_ name: String, bundle: Bundle) -> IconData? {
    guard name.utf8.count < 160,
      name.range(of: #"^[a-z0-9]+(?:-[a-z0-9]+)*$"#, options: .regularExpression) != nil
    else { return nil }
    let key = (bundle.bundlePath + "/" + name) as NSString
    if let asset = cache.object(forKey: key) { return asset }
    let url =
      bundle.url(forResource: name, withExtension: "bop", subdirectory: "boopify")
      ?? bundle.url(forResource: name, withExtension: "bop")
      ?? Bundle.module.url(forResource: name, withExtension: "bop", subdirectory: "boopify")
    guard let url, let bytes = try? Data(contentsOf: url, options: .mappedIfSafe),
      let asset = try? JSONDecoder().decode(IconData.self, from: bytes),
      asset.schema == 1, asset.slug == name
    else { return nil }
    cache.setObject(asset, forKey: key, cost: bytes.count)
    return asset
  }

  func cue(_ state: BopState, for icon: IconData) -> Data? {
    if state == .action { return icon.sound }
    guard state == .success || state == .error,
      let url = Bundle.module.url(
        forResource: "result-" + state.rawValue,
        withExtension: "wav", subdirectory: "boopify")
    else { return nil }
    return try? Data(contentsOf: url, options: .mappedIfSafe)
  }
}

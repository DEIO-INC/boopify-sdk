import CoreGraphics
import Foundation

func rgb(_ value: String, _ alpha: CGFloat = 1) -> CGColor {
  let raw = Int(value.dropFirst(), radix: 16) ?? 0
  return CGColor(
    srgbRed: CGFloat((raw >> 16) & 255) / 255,
    green: CGFloat((raw >> 8) & 255) / 255,
    blue: CGFloat(raw & 255) / 255, alpha: alpha)
}

struct Painter {
  let ink: CGColor
  let tint: CGColor
  let opacity: CGFloat
  let dark: Bool

  func draw(
    _ drawing: Drawing, on ctx: CGContext, side: CGFloat,
    state: BopState, time: Double, progress: Double? = nil, motion: Bool = true
  ) {
    let pinned = progress.map { min(1, max($0, 0)) * drawing.duration }
    let cue = drawing.response(state, time: time, motion: motion && progress == nil)
    let ms = cue.map { Double($0[0]) * drawing.duration } ?? pinned ?? (motion ? time : 0)
    let live = cue != nil || (state == .action && (motion || pinned != nil) && ms < drawing.duration)
    let scene = drawing.scene(dark: dark, live: live)
    guard side > 0, scene.size > 0 else { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.scaleBy(x: side / 100, y: side / 100)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    if let cue {
      ctx.translateBy(x: 50 + cue[1], y: 50 + cue[2])
      ctx.rotate(by: cue[3] * .pi / 180)
      ctx.scaleBy(x: cue[4], y: cue[5])
      ctx.translateBy(x: -50, y: -50)
    }
    ctx.scaleBy(x: 100 / scene.size, y: 100 / scene.size)
    for node in scene.nodes {
      draw(node, in: scene, on: ctx, ms: live ? ms : nil)
    }
  }

  private func alpha(_ value: CGFloat?) -> CGFloat {
    value == -1 ? opacity : (value ?? 1)
  }

  private func draw(
    _ node: Layer, in scene: Scene, on ctx: CGContext,
    ms: Double?, rim: (color: CGColor, width: CGFloat)? = nil
  ) {
    let key = node.pose(ms)
    let group = node.children != nil
    let vector = group && key?.count == 8 ? key : nil
    let visibility = vector?[6] ?? alpha(node.alpha)
    if visibility <= 0 { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    if let m = vector ?? node.matrix, m.count >= 6 {
      ctx.concatenate(
        CGAffineTransform(
          a: m[0], b: m[1], c: m[2],
          d: m[3], tx: m[4], ty: m[5]))
    }
    if let box = node.clip, box.count == 4 {
      ctx.clip(to: CGRect(x: box[0], y: box[1], width: box[2], height: box[3]))
    }
    if let dash = node.dash, !dash.isEmpty {
      ctx.setLineDash(phase: vector?[7] ?? 0, lengths: dash)
    }
    if let children = node.children {
      let grouped = node.isolate == true || visibility != 1 || node.shadow != nil
      if let s = node.shadow, s.count == 4, let shade = node.shadowColor {
        let scale = hypot(ctx.ctm.a, ctx.ctm.b)
        // Core Graphics shadow offsets use device space, including
        // the opposite Y convention from the source artwork.
        let dy = ctx.ctm.d < 0 ? -s[1] : s[1]
        ctx.setShadow(
          offset: CGSize(width: scale * s[0], height: scale * dy),
          blur: max(0, s[2] * scale * 1.75), color: rgb(shade, s[3]))
      }
      if node.intersect == true { ctx.setBlendMode(.destinationIn) }
      if grouped {
        ctx.setAlpha(visibility)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      }
      if let edge = node.rim, rim == nil {
        let tone = (color: rgb(edge, 0.92), width: 3 * hypot(ctx.ctm.a, ctx.ctm.b))
        for child in children { draw(child, in: scene, on: ctx, ms: ms, rim: tone) }
      }
      if let blur = node.blur, blur > 0 {
        // Integrate a separable three-point Gaussian on the same vector
        // paths. The center carries half the weight on each axis.
        let offset = blur * CGFloat(2).squareRoot()
        for y in -1...1 {
          for x in -1...1 {
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(x) * offset, y: CGFloat(y) * offset)
            ctx.setBlendMode(.plusLighter)
            ctx.setAlpha(CGFloat((x == 0 ? 2 : 1) * (y == 0 ? 2 : 1)) / 16)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            for child in children { draw(child, in: scene, on: ctx, ms: ms, rim: rim) }
            ctx.endTransparencyLayer()
            ctx.restoreGState()
          }
        }
      } else {
        for child in children { draw(child, in: scene, on: ctx, ms: ms, rim: rim) }
      }
      if grouped { ctx.endTransparencyLayer() }
      return
    }
    guard let pts = key ?? node.p, let shape = node.path(pts) else { return }
    if let rim {
      ctx.setStrokeColor(rim.color)
      ctx.setFillColor(rim.color)
      // Dilation is specified before the optional 48-unit child transform.
      let extra = rim.width / max(0.001, hypot(ctx.ctm.a, ctx.ctm.b))
      ctx.setLineWidth((node.stroke == nil ? 0 : (node.width ?? 1)) + extra)
      ctx.addPath(shape)
      ctx.drawPath(using: node.fill == nil ? .stroke : .fillStroke)
      return
    }
    let hasStroke = node.stroke != nil && (node.width ?? 1) > 0
    if hasStroke { ctx.setLineWidth(node.width ?? 1) }
    func component(_ stroke: Bool) {
      guard let token = stroke ? node.stroke : node.fill,
        !stroke || hasStroke
      else { return }
      ctx.saveGState()
      defer { ctx.restoreGState() }
      ctx.setAlpha(visibility * (stroke ? 1 : alpha(node.fillAlpha)))
      ctx.addPath(shape)
      if let gradient = scene.paints?[token] {
        var box = shape.boundingBoxOfPath
        if stroke {
          ctx.replacePathWithStrokedPath()
          if box.width == 0 || box.height == 0 { box = ctx.boundingBoxOfPath }
        }
        ctx.clip()
        shade(gradient, box: box, on: ctx)
        return
      }
      let color: CGColor
      switch token {
      case "cut":
        ctx.setBlendMode(.destinationOut)
        color = rgb("#000000")
      case "ink": color = ink
      case "fill": color = tint
      case "half":
        ctx.setBlendMode(.copy)
        color = ink.copy(alpha: 0.522) ?? ink
      default: color = rgb(token)
      }
      if stroke {
        ctx.setStrokeColor(color)
        ctx.strokePath()
      } else {
        ctx.setFillColor(color)
        ctx.fillPath()
      }
    }
    component(node.first == true)
    component(node.first != true)
  }

  private func shade(_ value: Gradient, box: CGRect, on ctx: CGContext) {
    guard !box.isEmpty, let colorspace = CGColorSpace(name: CGColorSpace.sRGB) else { return }
    let colors = value.stops.map { rgb($0.color, $0.alpha) } as CFArray
    let positions = value.stops.map(\.at)
    guard
      let gradient = CGGradient(
        colorsSpace: colorspace, colors: colors,
        locations: positions)
    else { return }
    let a = value.axis
    guard a.count == 4 || a.count == 3 else { return }
    ctx.translateBy(x: box.minX, y: box.minY)
    ctx.scaleBy(x: box.width, y: box.height)
    let start = CGPoint(x: a[0], y: a[1])
    let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    if a.count == 3 {
      ctx.drawRadialGradient(
        gradient, startCenter: start, startRadius: 0,
        endCenter: start, endRadius: a[2], options: options)
    } else {
      ctx.drawLinearGradient(
        gradient, start: start, end: CGPoint(x: a[2], y: a[3]), options: options)
    }
  }
}

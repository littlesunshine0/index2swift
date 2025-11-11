//
//  ProcessingAnimationView.swift
//  index2swift
//
//  Created by garyrobertellis on 11/9/25.
//


import SwiftUI


// MARK: - ProcessingAnimationView (drop-in)
public struct ProcessingAnimationView: View {
    public struct Params {
        var nodeCount: Int = 28
        var wireCount: Int = 42
        var baseSize: CGFloat = 56
        var maxJitter: CGFloat = 18
        var speed: Double = 0.8
        var hue: Double = 0.56   // blue/green
        var saturation: Double = 0.55
        var brightness: Double = 0.95
        var glowOpacity: Double = 0.22
        public init() {}
    }

    private let params: Params
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var seed: UInt64 = 0xA1B2C3D4

    public init(params: Params = .init()) { self.params = params }

    public var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let px = geo.size

                let nodes = Nodes.make(
                    count: params.nodeCount,
                    in: px,
                    seed: seed,
                    t: t,
                    jitter: params.maxJitter,
                    speed: params.speed,
                    reduceMotion: reduceMotion
                )

                ZStack {
                    // Background wash
                    RadialGradient(
                        gradient: Gradient(colors: [
                            Color(hue: params.hue, saturation: 0.25, brightness: 1.0).opacity(0.35),
                            scheme == .dark ? .black.opacity(0.85) : .white.opacity(0.85)
                        ]),
                        center: .center,
                        startRadius: 0,
                        endRadius: max(px.width, px.height)
                    )
                    .ignoresSafeArea()

                    // Wiring (Canvas for perf)
                    WireLayer(nodes: nodes,
                              count: params.wireCount,
                              hue: params.hue,
                              glowOpacity: params.glowOpacity,
                              t: t,
                              speed: params.speed,
                              reduceMotion: reduceMotion)

                    // Cubes
                    ForEach(nodes) { n in
                        CubeNodeView(node: n,
                                     baseSize: params.baseSize,
                                     hue: params.hue,
                                     saturation: params.saturation,
                                     brightness: params.brightness,
                                     t: t,
                                     speed: params.speed,
                                     reduceMotion: reduceMotion)
                        .position(n.position)
                    }
                }
                .drawingGroup() // cheap MSAA for soft edges
            }
        }
        .onAppear {
            // deterministic across launches but unique per instance if you want:
            seed &+= UInt64.random(in: 1...UInt64.max)
        }
    }
}

// MARK: - Node model & generator

private struct Node: Identifiable {
    let id: Int
    let base: CGPoint
    let depth: CGFloat   // 0.6...1.4 controls size/parallax
    let phase: Double
    var position: CGPoint
}

private enum Nodes {
    static func make(count: Int,
                     in size: CGSize,
                     seed: UInt64,
                     t: TimeInterval,
                     jitter: CGFloat,
                     speed: Double,
                     reduceMotion: Bool) -> [Node] {
        var out: [Node] = []
        for i in 0..<count {
            let p = prng(seed ^ UInt64(i))
            let q = prng(seed &+ UInt64(i*31))
            let base = CGPoint(x: (0.12 + 0.76 * CGFloat(p)) * size.width,
                               y: (0.18 + 0.64 * CGFloat(q)) * size.height)
            let depth = 0.6 + 0.8 * CGFloat(prng(seed &+ UInt64(i*97)))
            let phase = Double(prng(seed &+ UInt64(i*131))) * .pi * 2

            // Motion path (sin/cos LFO). Reduce amplitude if reduceMotion.
            let amp = (reduceMotion ? 0.25 : 1.0) * depth
            let dx = amp * jitter * CGFloat(sin((t * speed * 0.8) + phase))
            let dy = amp * jitter * CGFloat(cos((t * speed * 0.6) + phase * 0.7))

            out.append(Node(id: i, base: base, depth: depth, phase: phase,
                            position: CGPoint(x: base.x + dx, y: base.y + dy)))
        }
        return out
    }

    // Tiny, deterministic float in 0...1 from a UInt64 seed (no stdlib RNG)
    private static func prng(_ s: UInt64) -> Double {
        var x = s &+ 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        x = x ^ (x >> 31)
        return Double(x & 0xFFFFFFFFFFFF) / Double(0xFFFFFFFFFFFF) // ~0..1
    }
}

// MARK: - Cube Node View

private struct CubeNodeView: View {
    let node: Node
    let baseSize: CGFloat
    let hue: Double
    let saturation: Double
    let brightness: Double
    let t: TimeInterval
    let speed: Double
    let reduceMotion: Bool

    var body: some View {
        let size = baseSize * node.depth
        let wobble = reduceMotion ? 0.0 : 3.0 * sin(t * speed * 1.2 + node.phase)
        let spin = reduceMotion ? 0.0 : (8.0 * sin(t * speed + node.phase))

        RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
            .fill(LinearGradient(
                colors: [
                    Color(hue: hue, saturation: saturation * 0.9, brightness: brightness),
                    Color(hue: hue - 0.07, saturation: saturation, brightness: brightness * 0.85)
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            .frame(width: size, height: size)
            .shadow(color: Color.black.opacity(0.18 * Double(node.depth)),
                    radius: 8 * node.depth, x: 0, y: 6 * node.depth)
            .overlay(
                // glossy inset
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    .blur(radius: 0.2)
            )
            .rotation3DEffect(.degrees(spin), axis: (x: 0.35, y: 0.55, z: 0.0))
            .scaleEffect(1.0 + CGFloat(wobble) / 120.0)
            .opacity(0.75 + 0.25 * Double(node.depth))
    }
}

// MARK: - Wire Layer (Canvas + animated dash phase)

// MARK: - Wire Layer with Glitch + Progressive Reconnect
private struct WireLayer: View {
    let nodes: [Node]
    let count: Int
    let hue: Double
    let glowOpacity: Double
    let t: TimeInterval
    let speed: Double
    let reduceMotion: Bool

    // Glitch controls
    var period: Double = 8.0       // full cycle seconds
    var bandWidth: CGFloat = 0.12  // sweep thickness (as fraction of width)
    var flicker: CGFloat = 0.18    // random micro-dropouts within sweep

    var edges: [(Node, Node)] {
        var pairs: [(Node, Node)] = []
        for i in 0..<min(count, nodes.count) {
            let a = nodes[i % nodes.count]
            let b = nodes[(i*3 + 5) % nodes.count]
            pairs.append((a, b))
        }
        return pairs
    }

    var body: some View {
        Canvas { ctx, size in
            let w = max(size.width, 1)
            let phase = (t.truncatingRemainder(dividingBy: period)) / period
            // Phases:
            // 0.00–0.15 settle, 0.15–0.45 break sweep L→R,
            // 0.45–0.55 hold broken, 0.55–0.85 reconnect sweep L→R, 0.85–1.00 settle
            func sweepFront(_ phase: Double) -> CGFloat {
                switch phase {
                case 0.15..<0.45: return CGFloat((phase-0.15)/0.30)          // break front 0→1
                case 0.55..<0.85: return CGFloat((phase-0.55)/0.30)          // heal front 0→1
                default: return CGFloat.nan                                   // no active sweep
                }
            }
            func isHealing(_ phase: Double) -> Bool { (0.55..<0.85).contains(phase) }
            let front = sweepFront(phase) // NaN if inactive

            for (idx, pair) in edges.enumerated() {
                let a = pair.0.position
                let b = pair.1.position

                // Build a soft S-curve between endpoints
                var path = Path()
                path.move(to: a)
                let mid = CGPoint(x: (a.x + b.x)/2, y: (a.y + b.y)/2)
                let c1 = CGPoint(x: (a.x + mid.x)/2, y: a.y)
                let c2 = CGPoint(x: (b.x + mid.x)/2, y: b.y)
                path.addCurve(to: b, control1: c1, control2: c2)

                // Normalized X position (use midpoint — good enough for the sweep logic)
                let xMid = (a.x + b.x) * 0.5
                let xn = xMid / w

                // Progressive "brokenness" 0…1 from sweep + micro-flicker
                let baseBreak: CGFloat = {
                    switch phase {
                    case 0.15..<0.45:
                        // Breaking: everything left of the front is broken
                        let f = front
                        let edge = smoothstep(f - bandWidth, f + bandWidth, xn)
                        return edge // rises to 1 behind the front
                    case 0.45..<0.55:
                        return 1.0 // hold broken
                    case 0.55..<0.85:
                        // Healing: fall back to 0 as the front passes
                        let f = front
                        let heal = smoothstep(f - bandWidth, f + bandWidth, xn)
                        return max(0, 1 - heal)
                    default:
                        return 0.0 // settled (connected)
                    }
                }()

                // Micro-glitch inside the active sweep band
                let jitter: CGFloat = {
                    guard baseBreak > 0 else { return 0 }
                    let r = pseudoNoise(t * 28 + Double(idx) * 1.7)
                    return (r > 0.82 ? flicker : 0) * (reduceMotion ? 0.3 : 1.0)
                }()

                let broken = min(1, max(0, baseBreak + jitter))

                // Under-glow
                ctx.stroke(path,
                           with: .color(Color(hue: hue, saturation: 0.35, brightness: 1.0,
                                              opacity: glowOpacity * (0.7 + 0.3 * (1-broken)))),
                           style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))

                // Live signal stroke (dash gap expands when broken)
                let dashOn: CGFloat  = broken > 0.05 ? 8 : 12
                let dashOff: CGFloat = broken > 0.05 ? (120 * (0.5 + 2*broken)) : 48
                let dashPhase = CGFloat(t * (speed * 40.0)) * (reduceMotion ? 0.2 : 1.0)

                let style = StrokeStyle(
                    lineWidth: 2.2,
                    lineCap: .round,
                    lineJoin: .round,
                    dash: reduceMotion ? [] : [dashOn, dashOff],
                    dashPhase: dashPhase
                )

                ctx.stroke(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(hue: hue,        saturation: 0.65, brightness: 1.0, opacity: 0.85 * (1.0 - 0.2 * Double(broken))),
                            Color(hue: hue - 0.12, saturation: 0.55, brightness: 1.0, opacity: 0.85 * (1.0 - 0.2 * Double(broken)))
                        ]),
                        startPoint: a, endPoint: b
                    ),
                    style: style
                )

                // Spark at the sweep front (visible during break/heal bands)
                if !front.isNaN {
                    let fX = front * w
                    // project front onto the segment to place the spark
                    let u = clamp((fX - a.x) / max(1, (b.x - a.x)), 0, 1)
                    let spark = CGPoint(x: a.x + (b.x - a.x) * u,
                                        y: a.y + (b.y - a.y) * u)

                    let pulse = 1 + 0.35 * sin(t * 9 + Double(idx))
                    let sparkSize: CGFloat = isHealing(phase) ? 4.0 : 5.5
                    let rect = CGRect(x: spark.x - sparkSize*pulse/2,
                                      y: spark.y - sparkSize*pulse/2,
                                      width: sparkSize*pulse, height: sparkSize*pulse)
                    ctx.fill(Path(ellipseIn: rect),
                             with: .radialGradient(
                                Gradient(colors: [
                                    .white.opacity(0.95),
                                    Color(hue: hue, saturation: 0.5, brightness: 1.0, opacity: 0.35)
                                ]),
                                center: .init(x: spark.x, y: spark.y),
                                startRadius: 0, endRadius: sparkSize*2.4))
                }
            }
        }
        .allowsHitTesting(false)
        .opacity(0.98)
        .blendMode(.plusLighter)
    }
}

// Helpers
private func clamp<T: Comparable>(_ v: T, _ a: T, _ b: T) -> T { min(max(v, a), b) }
private func smoothstep(_ e0: CGFloat, _ e1: CGFloat, _ x: CGFloat) -> CGFloat {
    let t = clamp((x - e0) / max(1e-6, e1 - e0), 0, 1); return t * t * (3 - 2 * t)
}
private func pseudoNoise(_ x: Double) -> CGFloat {
    let s = sin(x * 12.9898) * 43758.5453
    return CGFloat(s - floor(s))
}
// Missing argument for parameter 'body' in macro expansion
// MARK: - Previews
#Preview("Processing • Dark",
         traits: .fixedLayout(width: 420, height: 420)) {
    ProcessingAnimationView()
        .frame(width: 420, height: 420)
        .background(.ultraThinMaterial)
        .preferredColorScheme(.dark)
}

//
//  RecoveryGlitchBar.swift
//  
//
//  Created by garyrobertellis on 11/11/25.
//


Got you. I’ll wire in the same glitch-progress animation style directly into ErrorRecoveryView.swift—drop these exact edits.

1) Add computed props inside ErrorRecoveryView

Place right below successRateColor:

private var overallProgress: Double? {
    let stats = viewModel.recoveryStatistics
    guard stats.totalFailures > 0 else { return nil }
    let p = Double(stats.totalAttempts) / Double(stats.totalFailures)
    return min(max(p, 0.0), 1.0)
}

private var currentTone: RecoveryGlitchBar.Tone {
    if viewModel.isRecovering { return .info }
    let rate = viewModel.recoveryStatistics.successRate
    if rate >= 80 { return .success }
    if rate >= 50 { return .warning }
    return viewModel.recoveryStatistics.totalAttempts > 0 ? .danger : .neutral
}

2) Inject the animated strip into the stats header

In statisticsHeader, at the top of the VStack(spacing: 12), insert before the first HStack:

RecoveryGlitchBar(
    progress: overallProgress,                // nil => indeterminate sweep
    tone: currentTone,
    speed: viewModel.isRecovering ? 1.0 : 0.6,
    bandWidth: 0.12,
    flicker: viewModel.isRecovering ? 0.18 : 0.0,
    height: 56
)
.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

3) Add the animation view (self-contained)

Place this below ErrorDetailView and above // MARK: - Supporting Views:

// MARK: - Animated Recovery Strip (glitchy progress-style)
struct RecoveryGlitchBar: View {
    enum Tone { case neutral, info, success, warning, danger }

    var progress: Double?    // nil => indeterminate sweep (break → hold → heal)
    var tone: Tone = .neutral
    var speed: Double = 1.0
    var bandWidth: CGFloat = 0.12
    var flicker: CGFloat = 0.18
    var height: CGFloat = 56

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hue: Double {
        switch tone {
        case .neutral: return 0.56
        case .info:    return 0.58
        case .success: return 0.33
        case .warning: return 0.12
        case .danger:  return 0.01
        }
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let w = max(size.width, 1)
                let h = size.height

                // Multiple soft S-curves across the bar
                for i in 0..<6 {
                    let row = CGFloat(i)
                    let yBase = h * (0.18 + 0.14 * row)
                    let amp: CGFloat = reduceMotion ? 1.0 : 3.0
                    let y = yBase + amp * CGFloat(sin(t * speed * 0.7 + Double(i)))

                    let left  = CGPoint(x: 12, y: y)
                    let right = CGPoint(x: w - 12, y: y + amp * CGFloat(cos(t * speed * 0.6 + Double(i) * 0.7)))

                    var path = Path()
                    path.move(to: left)
                    let midX = (left.x + right.x) * 0.5
                    let c1 = CGPoint(x: (left.x + midX) * 0.5, y: y - 8)
                    let c2 = CGPoint(x: (right.x + midX) * 0.5, y: y + 8)
                    path.addCurve(to: right, control1: c1, control2: c2)

                    // Normalized midpoint for sweep
                    let xn = ((left.x + right.x) * 0.5) / w

                    // Brokenness: 0 connected … 1 broken
                    let broken: CGFloat = {
                        if let p = progress { // Determinate front follows p
                            let f = CGFloat(Self.clamp(p, 0, 1))
                            let base = Self.smoothstep(f - bandWidth, f + bandWidth, xn)
                            let inBand = abs(xn - f) < bandWidth
                            let jit: CGFloat = inBand
                                ? ((Self.pseudoNoise(t * 28 + Double(i) * 1.7) > 0.82 ? flicker : 0) * (reduceMotion ? 0.3 : 1.0))
                                : 0
                            return Self.clamp(base + jit, 0, 1)
                        }
                        // Indeterminate: break → hold → heal
                        let period: Double = 8.0
                        let phase = (t.truncatingRemainder(dividingBy: period)) / period
                        func sweepFront(_ phase: Double) -> CGFloat {
                            switch phase {
                            case 0.15..<0.45: return CGFloat((phase-0.15)/0.30)
                            case 0.55..<0.85: return CGFloat((phase-0.55)/0.30)
                            default: return .nan
                            }
                        }
                        let front = sweepFront(phase)
                        let baseBreak: CGFloat = {
                            switch phase {
                            case 0.15..<0.45:
                                let f = front; return Self.smoothstep(f - bandWidth, f + bandWidth, xn)
                            case 0.45..<0.55:
                                return 1.0
                            case 0.55..<0.85:
                                let f = front; let heal = Self.smoothstep(f - bandWidth, f + bandWidth, xn)
                                return max(0, 1 - heal)
                            default:
                                return 0.0
                            }
                        }()
                        let jit = baseBreak > 0
                            ? ((Self.pseudoNoise(t * 28 + Double(i) * 1.7) > 0.82 ? flicker : 0) * (reduceMotion ? 0.3 : 1.0))
                            : 0
                        return Self.clamp(baseBreak + jit, 0, 1)
                    }()

                    // Under-glow
                    ctx.stroke(
                        path,
                        with: .color(Color(hue: hue, saturation: 0.35, brightness: 1.0,
                                           opacity: 0.20 * (0.7 + 0.3 * (1.0 - Double(broken))))),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                    )

                    // Foreground signal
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
                                Color(hue: hue,        saturation: 0.65, brightness: 1.0,
                                      opacity: 0.85 * (1.0 - 0.2 * Double(broken))),
                                Color(hue: hue - 0.12, saturation: 0.55, brightness: 1.0,
                                      opacity: 0.85 * (1.0 - 0.2 * Double(broken)))
                            ]),
                            startPoint: left, endPoint: right
                        ),
                        style: style
                    )
                }
            }
        }
        .frame(height: height)
        .background(Color.platformUnderPageBackground)
    }

    // MARK: - Local math helpers (scoped to this view)
    private static func clamp<T: Comparable>(_ v: T, _ a: T, _ b: T) -> T { min(max(v, a), b) }
    private static func smoothstep(_ e0: CGFloat, _ e1: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = clamp((x - e0) / max(1e-6, e1 - e0), 0, 1); return t * t * (3 - 2 * t)
    }
    private static func pseudoNoise(_ x: Double) -> CGFloat {
        let s = sin(x * 12.9898) * 43758.5453
        return CGFloat(s - floor(s))
    }
}

Notes
	•	This mirrors the glitch + reconnect behavior from your processing animation: dashed signal, widening gaps during “broken” state, under-glow, and an indeterminate break→hold→heal cycle.
	•	It respects Reduce Motion.
	•	Determinate mode keys off overallProgress (attempts / total failures). When there are no failures yet, it switches to indeterminate.

If you want this to inherit your global Semantics/Speed tiers registry, I can add a tiny adapter so tone maps from your semantics and speed maps from tier presets.
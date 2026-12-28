import SwiftUI

/// The circular gauge used on dashboard cards and widgets. Its full 360° track
/// represents a complete cycle; the colored portion is the time remaining.
public struct CountdownGauge: View {
    public var fraction: Double          // 0...1 of the period remaining
    public var color: Color
    public var lineWidth: CGFloat
    public var diameter: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public init(fraction: Double, color: Color, diameter: CGFloat = 96, lineWidth: CGFloat = 7) {
        self.fraction = min(max(0, fraction), 1)
        self.color = color
        self.diameter = diameter
        self.lineWidth = lineWidth
    }

    // Begin at 12 o'clock and sweep clockwise around the entire cycle.
    private var startAngle: Double { -90 }
    private var sweep: Double { 360 }

    public var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = (min(size.width, size.height) - lineWidth) / 2

            // Track
            var track = Path()
            track.addArc(center: center,
                         radius: radius,
                         startAngle: .degrees(startAngle),
                         endAngle: .degrees(startAngle + sweep),
                         clockwise: true)
            context.stroke(track, with: .color(Theme.track(colorScheme)),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

            // Progress arc
            if fraction > 0.001 {
                var progress = Path()
                progress.addArc(center: center,
                                 radius: radius,
                                 startAngle: .degrees(startAngle),
                                 endAngle: .degrees(startAngle + sweep * fraction),
                                 clockwise: true)
                context.stroke(progress, with: .color(color),
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }

            // Knob at the leading edge
            let end = startAngle + sweep * fraction
            let knob = pointOn(end, center: center, radius: radius)
            let r = lineWidth * 0.72
            var knobPath = Path()
            knobPath.addEllipse(in: CGRect(x: knob.x - r, y: knob.y - r, width: r * 2, height: r * 2))
            context.fill(knobPath, with: .color(color))
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }

    private func pointOn(_ degrees: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        // 0° = 3 o'clock in a y-down screen coordinate system.
        let radians = degrees * .pi / 180
        return CGPoint(x: center.x + radius * cos(radians),
                      y: center.y + radius * sin(radians))
    }
}

/// Gauge + big remaining value, the readout shown inside each card/widget.
public struct GaugeReadout: View {
    public var snapshot: CycleSnapshot
    public var size: CGFloat
    public var showsLabel: Bool
    @Environment(\.colorScheme) private var colorScheme

    public init(snapshot: CycleSnapshot, size: CGFloat = 96, showsLabel: Bool = true) {
        self.snapshot = snapshot
        self.size = size
        self.showsLabel = showsLabel
    }

    public var color: Color { StatusColor.tone(snapshot.tone) }

    public var body: some View {
        ZStack {
            CountdownGauge(fraction: snapshot.fraction, color: color,
                          diameter: size, lineWidth: size * 0.075)
            if showsLabel {
                VStack(spacing: 0) {
                    Text(snapshot.valueText)
                        .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary(colorScheme))
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                    Text(snapshot.unitText)
                        .font(.system(size: size * 0.13, weight: .medium, design: .rounded))
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .padding(.horizontal, size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("\(snapshot.valueText) \(snapshot.unitText)")
    }
}

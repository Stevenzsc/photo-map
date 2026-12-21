import SwiftUI

// Original, generic vector drawings of camera bodies and lenses.
// They are not product photos: the shape follows the gear type,
// and the brand is printed as plain text.

private func circle(_ ctx: GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ shading: GraphicsContext.Shading) {
    ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)), with: shading)
}

private func glass(_ ctx: GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
    circle(ctx, cx, cy, r, .radialGradient(
        Gradient(colors: [Color(red: 0.40, green: 0.52, blue: 0.85), Color(red: 0.10, green: 0.12, blue: 0.28), Color(red: 0.03, green: 0.03, blue: 0.08)]),
        center: CGPoint(x: cx - r * 0.25, y: cy - r * 0.25), startRadius: 0, endRadius: r * 1.1))
    circle(ctx, cx - r * 0.35, cy - r * 0.35, r * 0.16, .color(.white.opacity(0.55)))
    circle(ctx, cx + r * 0.3, cy + r * 0.3, r * 0.07, .color(.white.opacity(0.25)))
}

private func label(_ ctx: GraphicsContext, _ text: String?, at p: CGPoint, size: CGFloat, color: Color = .white.opacity(0.88)) {
    guard let text, !text.isEmpty, size >= 5 else { return }
    ctx.draw(Text(text).font(.system(size: size, weight: .heavy, design: .rounded)).foregroundColor(color), at: p, anchor: .center)
}

struct CameraIcon: View {
    let kind: CameraKind
    let brand: String?

    var body: some View {
        Canvas { ctx, size in
            switch kind {
            case .phone: drawPhone(ctx, size)
            case .drone: drawDrone(ctx, size)
            case .action: drawAction(ctx, size)
            case .compact: drawBody(ctx, size, hump: 0, lensScale: 0.72, compact: true)
            case .dslr: drawBody(ctx, size, hump: 0.2, lensScale: 1.0, compact: false)
            case .mirrorless, .unknown: drawBody(ctx, size, hump: 0.11, lensScale: 0.95, compact: false)
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .accessibilityLabel(Text("\(brand ?? "") \(kind.label)"))
    }

    private func drawBody(_ ctx: GraphicsContext, _ s: CGSize, hump: CGFloat, lensScale: CGFloat, compact: Bool) {
        let w = s.width, h = s.height
        let top = h * (compact ? 0.30 : 0.30)
        let body = CGRect(x: w * 0.05, y: top, width: w * 0.9, height: h * (compact ? 0.52 : 0.62))

        // Top controls
        ctx.fill(Path(roundedRect: CGRect(x: w * 0.13, y: body.minY - h * 0.06, width: w * 0.11, height: h * 0.07), cornerRadius: h * 0.02),
                 with: .color(Color(white: 0.45)))
        ctx.fill(Path(roundedRect: CGRect(x: w * 0.74, y: body.minY - h * 0.05, width: w * 0.13, height: h * 0.06), cornerRadius: h * 0.02),
                 with: .color(Color(white: 0.30)))

        if hump > 0 {
            var p = Path()
            let peak = body.minY - h * hump
            p.move(to: CGPoint(x: w * 0.37, y: body.minY + 2))
            p.addLine(to: CGPoint(x: w * 0.43, y: peak))
            p.addLine(to: CGPoint(x: w * 0.67, y: peak))
            p.addLine(to: CGPoint(x: w * 0.73, y: body.minY + 2))
            p.closeSubpath()
            ctx.fill(p, with: .color(Color(white: 0.24)))
        }

        let bodyPath = Path(roundedRect: body, cornerRadius: h * 0.08)
        ctx.fill(bodyPath, with: .linearGradient(Gradient(colors: [Color(white: 0.34), Color(white: 0.14)]),
                                                 startPoint: CGPoint(x: 0, y: body.minY), endPoint: CGPoint(x: 0, y: body.maxY)))
        // Grip with leather texture
        let grip = CGRect(x: body.minX, y: body.minY, width: w * (compact ? 0.12 : 0.18), height: body.height)
        ctx.fill(Path(roundedRect: grip, cornerRadius: h * 0.08), with: .color(Color(white: 0.10)))
        ctx.stroke(bodyPath, with: .color(.white.opacity(0.12)), lineWidth: max(0.5, h * 0.01))

        if compact {
            // Flash and viewfinder windows
            ctx.fill(Path(roundedRect: CGRect(x: w * 0.72, y: body.minY + h * 0.06, width: w * 0.14, height: h * 0.08), cornerRadius: h * 0.015),
                     with: .color(Color(white: 0.85)))
        }

        let r = h * 0.27 * lensScale
        let cx = w * 0.55
        let cy = body.midY + (compact ? 0 : h * 0.03)
        circle(ctx, cx, cy, r, .color(Color(white: 0.75)))
        circle(ctx, cx, cy, r * 0.9, .color(Color(white: 0.12)))
        circle(ctx, cx, cy, r * 0.78, .color(Color(white: 0.22)))
        glass(ctx, cx, cy, r * 0.62)

        let textSize = h * 0.085
        if hump >= 0.15 {
            label(ctx, brand?.uppercased(), at: CGPoint(x: w * 0.55, y: body.minY - h * hump * 0.45), size: textSize * 0.9)
        } else {
            label(ctx, brand?.uppercased(), at: CGPoint(x: compact ? w * 0.4 : w * 0.55, y: body.minY + h * 0.055), size: textSize * 0.85)
        }
    }

    private func drawPhone(_ ctx: GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        let pw = h * 0.56, ph = h * 0.94
        let rect = CGRect(x: (w - pw) / 2, y: (h - ph) / 2, width: pw, height: ph)
        ctx.fill(Path(roundedRect: rect, cornerRadius: pw * 0.16),
                 with: .linearGradient(Gradient(colors: [Color(white: 0.38), Color(white: 0.18)]),
                                       startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: pw * 0.16), with: .color(.white.opacity(0.25)), lineWidth: max(0.5, h * 0.012))
        let m = pw * 0.48
        let module = CGRect(x: rect.minX + pw * 0.08, y: rect.minY + pw * 0.08, width: m, height: m)
        ctx.fill(Path(roundedRect: module, cornerRadius: m * 0.26), with: .color(Color(white: 0.28)))
        let lr = m * 0.19
        for (fx, fy) in [(0.3, 0.3), (0.3, 0.72), (0.72, 0.51)] {
            let cx = module.minX + m * fx, cy = module.minY + m * fy
            circle(ctx, cx, cy, lr, .color(Color(white: 0.08)))
            glass(ctx, cx, cy, lr * 0.72)
        }
        circle(ctx, module.minX + m * 0.74, module.minY + m * 0.18, m * 0.06, .color(Color(red: 1, green: 0.95, blue: 0.8)))
        label(ctx, brand, at: CGPoint(x: rect.midX, y: rect.minY + ph * 0.68), size: h * 0.075, color: .white.opacity(0.6))
    }

    private func drawDrone(_ ctx: GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        let props = [CGPoint(x: w * 0.18, y: h * 0.25), CGPoint(x: w * 0.82, y: h * 0.25),
                     CGPoint(x: w * 0.18, y: h * 0.70), CGPoint(x: w * 0.82, y: h * 0.70)]
        let center = CGPoint(x: w * 0.5, y: h * 0.47)
        for p in props {
            var arm = Path()
            arm.move(to: center)
            arm.addLine(to: p)
            ctx.stroke(arm, with: .color(Color(white: 0.3)), lineWidth: h * 0.05)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - w * 0.15, y: p.y - h * 0.035, width: w * 0.3, height: h * 0.07)),
                     with: .color(Color(white: 0.55).opacity(0.7)))
            circle(ctx, p.x, p.y, h * 0.04, .color(Color(white: 0.2)))
        }
        let body = CGRect(x: w * 0.36, y: h * 0.33, width: w * 0.28, height: h * 0.28)
        ctx.fill(Path(roundedRect: body, cornerRadius: h * 0.08),
                 with: .linearGradient(Gradient(colors: [Color(white: 0.45), Color(white: 0.2)]),
                                       startPoint: CGPoint(x: 0, y: body.minY), endPoint: CGPoint(x: 0, y: body.maxY)))
        circle(ctx, w * 0.5, h * 0.72, h * 0.09, .color(Color(white: 0.15)))
        glass(ctx, w * 0.5, h * 0.72, h * 0.06)
        label(ctx, brand, at: CGPoint(x: w * 0.5, y: h * 0.47), size: h * 0.08)
    }

    private func drawAction(_ ctx: GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        let side = h * 0.78
        let body = CGRect(x: (w - side * 1.15) / 2, y: (h - side) / 2, width: side * 1.15, height: side)
        ctx.fill(Path(roundedRect: body, cornerRadius: h * 0.12),
                 with: .linearGradient(Gradient(colors: [Color(white: 0.32), Color(white: 0.12)]),
                                       startPoint: CGPoint(x: 0, y: body.minY), endPoint: CGPoint(x: 0, y: body.maxY)))
        let r = side * 0.3
        let cx = body.minX + body.width * 0.36, cy = body.midY + side * 0.05
        ctx.fill(Path(roundedRect: CGRect(x: cx - r * 1.15, y: cy - r * 1.15, width: r * 2.3, height: r * 2.3), cornerRadius: r * 0.4),
                 with: .color(Color(white: 0.06)))
        glass(ctx, cx, cy, r * 0.8)
        ctx.fill(Path(roundedRect: CGRect(x: body.minX + body.width * 0.66, y: body.minY + side * 0.2, width: body.width * 0.24, height: side * 0.28), cornerRadius: h * 0.03),
                 with: .color(Color(red: 0.25, green: 0.35, blue: 0.45)))
        label(ctx, brand?.uppercased(), at: CGPoint(x: body.midX, y: body.minY + side * 0.1), size: h * 0.07)
    }
}

struct LensIcon: View {
    let kind: LensKind
    let brand: String?
    let focal: String?

    var body: some View {
        Canvas { ctx, size in
            if kind == .phone {
                drawPhoneModule(ctx, size)
            } else {
                drawBarrel(ctx, size)
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .accessibilityLabel(Text("\(brand ?? "") \(kind.label)"))
    }

    private func drawBarrel(_ ctx: GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        let length: CGFloat
        switch kind {
        case .wide: length = 0.50
        case .standard: length = 0.46
        case .tele: length = 0.90
        case .zoom: length = 0.80
        default: length = 0.60
        }
        let barrelH = h * (kind == .tele ? 0.50 : 0.56)
        let midY = h * 0.5
        let x0 = w * 0.05 + (0.92 - length) * w / 2
        let mountW = w * 0.05
        let x1 = x0 + mountW
        let x2 = x0 + length * w

        // Mount
        ctx.fill(Path(roundedRect: CGRect(x: x0, y: midY - barrelH * 0.40, width: mountW + 2, height: barrelH * 0.80), cornerRadius: 2),
                 with: .linearGradient(Gradient(colors: [Color(white: 0.85), Color(white: 0.55)]),
                                       startPoint: CGPoint(x: 0, y: midY - barrelH * 0.4), endPoint: CGPoint(x: 0, y: midY + barrelH * 0.4)))

        // Barrel (tele lenses widen towards the front)
        var barrel = Path()
        let frontH = kind == .tele ? barrelH * 1.32 : (kind == .wide ? barrelH * 1.12 : barrelH)
        let flareStart = x1 + (x2 - x1) * (kind == .tele ? 0.45 : 0.72)
        barrel.move(to: CGPoint(x: x1, y: midY - barrelH / 2))
        barrel.addLine(to: CGPoint(x: flareStart, y: midY - barrelH / 2))
        barrel.addLine(to: CGPoint(x: flareStart + (x2 - flareStart) * 0.3, y: midY - frontH / 2))
        barrel.addLine(to: CGPoint(x: x2, y: midY - frontH / 2))
        barrel.addLine(to: CGPoint(x: x2, y: midY + frontH / 2))
        barrel.addLine(to: CGPoint(x: flareStart + (x2 - flareStart) * 0.3, y: midY + frontH / 2))
        barrel.addLine(to: CGPoint(x: flareStart, y: midY + barrelH / 2))
        barrel.addLine(to: CGPoint(x: x1, y: midY + barrelH / 2))
        barrel.closeSubpath()
        let lightBarrel = kind == .tele
        ctx.fill(barrel, with: .linearGradient(
            Gradient(colors: lightBarrel ? [Color(white: 0.92), Color(white: 0.70)] : [Color(white: 0.34), Color(white: 0.12)]),
            startPoint: CGPoint(x: 0, y: midY - frontH / 2), endPoint: CGPoint(x: 0, y: midY + frontH / 2)))
        ctx.stroke(barrel, with: .color(.white.opacity(0.15)), lineWidth: max(0.5, h * 0.008))

        // Rings with grip ridges
        func ring(_ a: CGFloat, _ b: CGFloat) {
            let rx = x1 + (x2 - x1) * a, rw = (x2 - x1) * (b - a)
            let rect = CGRect(x: rx, y: midY - barrelH * 0.52, width: rw, height: barrelH * 1.04)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(Color(white: 0.07)))
            var ridges = Path()
            var x = rect.minX + 2
            let step = max(2, w * 0.014)
            while x < rect.maxX - 1 {
                ridges.move(to: CGPoint(x: x, y: rect.minY + 1))
                ridges.addLine(to: CGPoint(x: x, y: rect.maxY - 1))
                x += step
            }
            ctx.stroke(ridges, with: .color(Color(white: 0.28)), lineWidth: max(0.5, w * 0.004))
        }
        if kind == .zoom {
            ring(0.12, 0.34)
            ring(0.50, 0.64)
        } else if kind == .tele {
            ring(0.20, 0.34)
        } else {
            ring(0.42, 0.66)
        }

        // Accent line and front glass
        let accentX = x1 + (x2 - x1) * 0.9
        var accent = Path()
        accent.move(to: CGPoint(x: accentX, y: midY - frontH / 2 + 1))
        accent.addLine(to: CGPoint(x: accentX, y: midY + frontH / 2 - 1))
        ctx.stroke(accent, with: .color(Color(red: 0.95, green: 0.72, blue: 0.25)), lineWidth: max(1, w * 0.008))
        ctx.fill(Path(ellipseIn: CGRect(x: x2 - w * 0.015, y: midY - frontH * 0.46, width: w * 0.03, height: frontH * 0.92)),
                 with: .linearGradient(Gradient(colors: [Color(red: 0.45, green: 0.55, blue: 0.9), Color(red: 0.08, green: 0.1, blue: 0.25)]),
                                       startPoint: CGPoint(x: 0, y: midY - frontH / 2), endPoint: CGPoint(x: 0, y: midY + frontH / 2)))

        let textColor: Color = lightBarrel ? Color(white: 0.15) : .white.opacity(0.85)
        let textSize = h * 0.075
        if kind == .zoom {
            label(ctx, brand?.uppercased(), at: CGPoint(x: x1 + (x2 - x1) * 0.42, y: midY), size: textSize * 0.8, color: textColor)
            label(ctx, focal, at: CGPoint(x: x1 + (x2 - x1) * 0.78, y: midY), size: textSize * 0.75, color: textColor)
        } else if kind == .tele {
            label(ctx, brand?.uppercased(), at: CGPoint(x: x1 + (x2 - x1) * 0.6, y: midY - barrelH * 0.18), size: textSize * 0.8, color: textColor)
            label(ctx, focal, at: CGPoint(x: x1 + (x2 - x1) * 0.6, y: midY + barrelH * 0.2), size: textSize * 0.75, color: textColor)
        } else {
            label(ctx, brand?.uppercased(), at: CGPoint(x: x1 + (x2 - x1) * 0.2, y: midY - barrelH * 0.15), size: textSize * 0.7, color: textColor)
            label(ctx, focal, at: CGPoint(x: x1 + (x2 - x1) * 0.2, y: midY + barrelH * 0.2), size: textSize * 0.65, color: textColor)
        }
    }

    private func drawPhoneModule(_ ctx: GraphicsContext, _ s: CGSize) {
        let w = s.width, h = s.height
        let m = h * 0.8
        let module = CGRect(x: (w - m) / 2, y: (h - m) / 2, width: m, height: m)
        ctx.fill(Path(roundedRect: module, cornerRadius: m * 0.24),
                 with: .linearGradient(Gradient(colors: [Color(white: 0.4), Color(white: 0.2)]),
                                       startPoint: CGPoint(x: module.minX, y: module.minY), endPoint: CGPoint(x: module.maxX, y: module.maxY)))
        let lr = m * 0.19
        for (fx, fy) in [(0.3, 0.3), (0.3, 0.72), (0.72, 0.51)] {
            let cx = module.minX + m * fx, cy = module.minY + m * fy
            circle(ctx, cx, cy, lr, .color(Color(white: 0.06)))
            circle(ctx, cx, cy, lr * 0.85, .color(Color(white: 0.4)))
            glass(ctx, cx, cy, lr * 0.68)
        }
        circle(ctx, module.minX + m * 0.74, module.minY + m * 0.18, m * 0.06, .color(Color(red: 1, green: 0.95, blue: 0.8)))
        label(ctx, focal, at: CGPoint(x: module.minX + m * 0.74, y: module.minY + m * 0.84), size: h * 0.06, color: .white.opacity(0.7))
    }
}

extension GearStat {
    @ViewBuilder
    var icon: some View {
        switch kind {
        case .camera: CameraIcon(kind: cameraKind, brand: brand)
        case .lens: LensIcon(kind: lensKind, brand: brand, focal: focalLabel)
        }
    }
}

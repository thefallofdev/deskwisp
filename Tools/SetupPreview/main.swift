import AppKit
import SwiftUI

// Renders the setup screens without opening a window or asking for access.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let icon = NSImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))!
NSApplication.shared.setActivationPolicy(.prohibited)
NSApp.appearance = NSAppearance(named: .darkAqua)

@MainActor func export(_ name: String, _ size: CGSize, _ view: some View) throws {
    let host = NSHostingView(rootView: view.environment(\.colorScheme, .dark).environment(\.controlActiveState, .key))
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("deskwisp-\(name)@2x.png"))
}

@MainActor func card(_ stage: PermissionCardStage, _ side: PermissionGuideGeometry.Side = .below) -> PermissionCard {
    PermissionCard(icon: icon, appURL: Bundle.main.bundleURL, stage: stage, side: side, onDrag: { _, _ in }, onReveal: {}, onRestart: {}, onCancel: {})
}

/// System Settings is drawn as an outline: this only shows where the card goes.
struct Scene: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(white: 0.09)
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.15)).frame(width: 720, height: 430).offset(x: 40, y: 30)
            RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.19)).frame(width: 205, height: 414).offset(x: 48, y: 38)
            VStack(alignment: .leading, spacing: 12) {
                Text("Device Control and Data Access").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.19)).frame(width: 455, height: 250)
            }.offset(x: 278, y: 56)
            card(.drag).offset(x: 310, y: 470)
            ForEach([0.18, 0.36, 0.5], id: \.self) { phase in
                DragDemonstration(icon: icon, start: CGPoint(x: 362, y: 522), end: CGPoint(x: 505, y: 225), fixedPhase: phase).opacity(phase == 0.5 ? 1 : 0.35)
            }
        }
    }
}

try MainActor.assumeIsolated {
    try export("setup-1-welcome", SetupStyle.window, SetupView(icon: icon, primary: {}, secondary: {}))
    try export("setup-2-drag", CGSize(width: 800, height: 600), Scene())
    try export("setup-3-turn-on", SetupStyle.card, card(.dropped))
    try export("setup-4-allowed", SetupStyle.card, card(.allowed))
    try export("setup-5-ready", SetupStyle.window, SetupView(icon: icon, finished: true, primary: {}, secondary: {}))
    try export("setup-6-conflict", SetupStyle.window, SetupView(icon: icon, finished: true, problem: "Turn off Mac Mouse Fix before starting.", primary: {}, secondary: {}))
}

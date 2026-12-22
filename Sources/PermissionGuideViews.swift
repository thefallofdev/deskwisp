import AppKit
import SwiftUI

enum SetupStyle {
    static let text = Color(red: 0.93, green: 0.93, blue: 0.945)
    static let muted = Color(red: 0.647, green: 0.647, blue: 0.682)
    static let accent = Color(red: 0.87, green: 0.87, blue: 0.894)
    static let onAccent = Color(red: 0.067, green: 0.082, blue: 0.11)
    static let raised = Color(red: 0.067, green: 0.067, blue: 0.075)
    static let line = Color.white.opacity(0.16)
    static let good = Color(red: 0.255, green: 0.714, blue: 0.573)
    static let warning = Color(red: 0.937, green: 0.745, blue: 0.475)
    static let card = CGSize(width: 404, height: 104)
    static let window = CGSize(width: 440, height: 316)
}

struct SetupButtonStyle: ButtonStyle {
    var filled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: filled ? .semibold : .medium))
            .foregroundStyle(filled ? SetupStyle.onAccent : SetupStyle.muted)
            .padding(.horizontal, 14).frame(height: 32)
            .background(filled ? SetupStyle.accent : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The first and last step of setup. Everything between happens in System Settings.
struct SetupView: View {
    let icon: NSImage
    var finished = false
    var problem: String?
    var primary: () -> Void
    var secondary: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: icon).resizable().frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .bottomTrailing) {
                    if finished {
                        Image(systemName: problem == nil ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 19)).foregroundStyle(.black, problem == nil ? SetupStyle.good : SetupStyle.warning)
                            .background(Circle().fill(.black).padding(-2)).offset(x: 5, y: 4)
                    }
                }
            Text(title).font(.system(size: 19, weight: .semibold)).tracking(-0.3)
                .foregroundStyle(SetupStyle.text).padding(.top, 18)
            Text(detail).font(.system(size: 13)).foregroundStyle(SetupStyle.muted).lineSpacing(3)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 340).padding(.top, 8)
            Spacer(minLength: 20)
            HStack(spacing: 6) {
                Button(finished ? "Open settings" : "Not now", action: secondary).buttonStyle(SetupButtonStyle())
                Button(primaryTitle, action: primary).buttonStyle(SetupButtonStyle(filled: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.top, 44).padding(.bottom, 26)
        .frame(width: SetupStyle.window.width, height: SetupStyle.window.height)
        .background(.black)
    }

    private var title: String {
        if !finished { return "Allow DeskWisp to control this Mac" }
        return problem == nil ? "DeskWisp is ready" : "Almost ready"
    }
    private var detail: String {
        if !finished { return "It needs this to handle your mouse, switch Spaces and arrange windows. System Settings will open, and you drag DeskWisp into the list." }
        return problem ?? "Your tools are on. Find DeskWisp in the menu bar at the top of the screen."
    }
    private var primaryTitle: String {
        if !finished { return "Open System Settings" }
        return problem == nil ? "Done" : "Start tools"
    }
}

enum PermissionCardStage: Equatable { case drag, dropped, allowed }

/// The card that stays beside System Settings.
struct PermissionCard: View {
    let icon: NSImage
    let appURL: URL
    var stage: PermissionCardStage
    var side: PermissionGuideGeometry.Side
    var onDrag: (Bool, Bool) -> Void
    var onReveal: () -> Void
    var onRestart: () -> Void
    var onCancel: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: icon).resizable().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12))
                .frame(width: 76, height: 76)
                .background(SetupStyle.raised, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(SetupStyle.line, style: StrokeStyle(lineWidth: 1, dash: stage == .drag ? [4, 3] : [])))
                .overlay { if stage != .allowed { AppDragSource(url: appURL, icon: icon, onDrag: onDrag) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("DeskWisp app. Drag it into the list in System Settings.")
                .accessibilityAction(named: "Show in Finder", onReveal)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(stage == .allowed ? SetupStyle.good : SetupStyle.muted)
                    Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(SetupStyle.text)
                }
                Text(detail).font(.system(size: 12)).foregroundStyle(SetupStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if stage != .allowed {
                Menu {
                    Button("Show DeskWisp in Finder", action: onReveal)
                    Button("Restart DeskWisp", action: onRestart)
                    Divider()
                    Button("Cancel setup", action: onCancel)
                } label: { Image(systemName: "ellipsis").foregroundStyle(SetupStyle.muted) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 22)
                    .accessibilityLabel("More setup options")
            }
        }
        .padding(14)
        .frame(width: SetupStyle.card.width, height: SetupStyle.card.height)
        .background(.black, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.25)))
    }

    private var symbol: String {
        if stage == .allowed { return "checkmark.circle.fill" }
        if stage == .dropped { return "switch.2" }
        return switch side { case .below, .inside: "arrow.up"; case .right: "arrow.left"; case .left: "arrow.right" }
    }
    private var title: String {
        switch stage { case .drag: "Drag DeskWisp into the list"; case .dropped: "Turn DeskWisp on"; case .allowed: "Allowed" }
    }
    private var detail: String {
        switch stage {
        case .drag: "macOS may ask for your password."
        case .dropped: "If its switch in the list is off, click it. If it isn’t listed, drag it again."
        case .allowed: "Turning your tools on…"
        }
    }
}

/// Hands System Settings the app itself, exactly as a drag from Finder does.
struct AppDragSource: NSViewRepresentable {
    let url: URL
    let icon: NSImage
    let onDrag: (Bool, Bool) -> Void
    func makeNSView(context: Context) -> AppDragView { AppDragView() }
    func updateNSView(_ view: AppDragView, context: Context) { view.url = url; view.icon = icon; view.onDrag = onDrag }
}

final class AppDragView: NSView, NSDraggingSource {
    var url: URL?
    var icon: NSImage?
    var onDrag: ((Bool, Bool) -> Void)?
    private var dragging = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {
        guard !dragging, let url, let icon else { return }
        dragging = true
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let point = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(CGRect(x: point.x - 26, y: point.y - 26, width: 52, height: 52), contents: icon)
        beginDraggingSession(with: [item], event: event, source: self)
        onDrag?(true, false)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { [.copy, .link] }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragging = false
        onDrag?(false, !operation.isEmpty)
    }
}

/// A looping demonstration of the drag. Its window ignores the mouse.
struct DragDemonstration: View {
    let icon: NSImage
    var start: CGPoint
    var end: CGPoint
    var fixedPhase: Double?
    static let cycle = 2.8

    var body: some View {
        TimelineView(.animation(paused: fixedPhase != nil)) { context in
            let phase = fixedPhase ?? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.cycle) / Self.cycle
            let travel = Self.ease(Self.part(phase, 0.14, 0.6))
            let drop = Self.part(phase, 0.64, 0.76)
            ZStack(alignment: .topLeading) {
                Image(nsImage: icon).resizable().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12)).scaleEffect(1 - 0.08 * drop)
                Image(nsImage: NSCursor.arrow.image).offset(x: 30, y: 30)
            }
            .frame(width: 52, height: 52)
            .opacity(0.9 * Self.part(phase, 0, 0.1) * (1 - drop))
            .position(x: start.x + (end.x - start.x) * travel, y: start.y + (end.y - start.y) * travel)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    static func part(_ value: Double, _ low: Double, _ high: Double) -> Double { max(0, min(1, (value - low) / (high - low))) }
    static func ease(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
}

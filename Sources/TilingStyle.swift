import AppKit
import SwiftUI

// Black surfaces, hairlines and one near-white accent. Colour means status.
enum Design {
    private static func hex(_ value: UInt32) -> Color {
        Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
    static let canvas = Color.black
    static let field = hex(0x0C0C0E), raised = hex(0x111113), hover = hex(0x17171A), selected = hex(0x26262B)
    static let text = hex(0xEEEEF1), muted = hex(0xA5A5AE), dim = hex(0x7E7E88)
    static let accent = hex(0xDEDEE4), onAccent = hex(0x11151C)
    static let edge = hex(0x1C1C1F), line = Color.white.opacity(0.25)
    static let good = hex(0x41B692), warning = hex(0xEFBE79), working = hex(0x6AA6FF)
}

// MARK: Mark

/// The window and wisp on a 24-point grid, shared by the app and menu-bar icons.
enum WispMark {
    static func draw(in context: CGContext, rect: CGRect, color: CGColor, dots: Bool) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: rect.width / 24, y: -rect.height / 24)
        context.setStrokeColor(color); context.setFillColor(color)
        context.setLineWidth(1.9); context.setLineCap(.round)
        let frame = CGMutablePath(), r = 4.3
        frame.move(to: CGPoint(x: 19.6, y: 7.2))
        frame.addArc(tangent1End: CGPoint(x: 19.6, y: 2.7), tangent2End: CGPoint(x: 15.3, y: 2.7), radius: r)
        frame.addArc(tangent1End: CGPoint(x: 2, y: 2.7), tangent2End: CGPoint(x: 2, y: 7), radius: r)
        frame.addArc(tangent1End: CGPoint(x: 2, y: 21.3), tangent2End: CGPoint(x: 6.3, y: 21.3), radius: r)
        frame.addArc(tangent1End: CGPoint(x: 19.6, y: 21.3), tangent2End: CGPoint(x: 19.6, y: 17), radius: r)
        frame.addLine(to: CGPoint(x: 19.6, y: 15.9))
        context.addPath(frame); context.strokePath()
        let wisp = CGMutablePath()
        wisp.move(to: CGPoint(x: 4.8, y: 16.2))
        for (end, a, b) in [((13.6, 12.7), (9.1, 17.1), (11.7, 15.0)), ((20.0, 9.4), (15.5, 10.4), (17.6, 9.2)), ((20.2, 12.8), (22.7, 9.6), (22.7, 12.9)),
                            ((15.7, 15.3), (18.5, 12.8), (17.2, 13.8)), ((4.8, 16.2), (12.7, 18.3), (8.0, 19.2))] {
            wisp.addCurve(to: CGPoint(x: end.0, y: end.1), control1: CGPoint(x: a.0, y: a.1), control2: CGPoint(x: b.0, y: b.1))
        }
        context.addPath(wisp); context.fillPath()
        if dots { for x in [6.3, 9.1, 11.9] { context.fillEllipse(in: CGRect(x: x - 0.95, y: 5.65, width: 1.9, height: 1.9)) } }
        context.restoreGState()
    }

    /// Template images take the menu bar's own colour. The dot asks for attention.
    static func menuBarImage(attention: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: rect.insetBy(dx: 0.5, dy: 0.5), color: .black, dots: false)
            if attention {
                context.setBlendMode(.clear); context.fillEllipse(in: CGRect(x: 10.5, y: 10.5, width: 8, height: 8))
                context.setBlendMode(.normal); context.fillEllipse(in: CGRect(x: 12, y: 12, width: 5.5, height: 5.5))
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct WispIcon: View {
    var size: CGFloat = 17
    var body: some View {
        Image(nsImage: WispMark.menuBarImage()).resizable().renderingMode(.template).frame(width: size, height: size).accessibilityHidden(true)
    }
}

// MARK: Buttons

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12.5, weight: .medium)).lineLimit(1).fixedSize()
            .foregroundStyle(Design.text).padding(.horizontal, 12).frame(height: 28)
            .background(configuration.isPressed ? Design.selected : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.17)))
            .contentShape(Rectangle()).opacity(enabled ? 1 : 0.4)
    }
}

/// At most one of these belongs on a screen.
struct FilledButtonStyle: ButtonStyle {
    var wide = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold)).lineLimit(1)
            .foregroundStyle(Design.onAccent).padding(.horizontal, 14).frame(maxWidth: wide ? .infinity : nil).frame(height: 30)
            .background(Design.accent.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle()).opacity(enabled ? 1 : 0.4)
    }
}

/// A plain row that lights up under the pointer.
struct RowButtonStyle: ButtonStyle {
    var selected = false
    var height: CGFloat = 29
    @Environment(\.isEnabled) private var enabled
    @SwiftUI.State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 9).frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
            .background(selected ? Design.hover : (configuration.isPressed ? Design.selected : (hovering && enabled ? Design.hover : .clear)), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle()).opacity(enabled ? 1 : 0.4)
            .onHover { hovering = $0 }
    }
}

// MARK: Controls

struct WispToggleStyle: ToggleStyle {
    var showsLabel = true
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                if showsLabel { configuration.label }
                Capsule().fill(configuration.isOn ? Design.accent : Color.white.opacity(0.18)).frame(width: 30, height: 18)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(configuration.isOn ? Color.black : Design.muted).frame(width: 14, height: 14).padding(2)
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isOn)
            }.contentShape(Rectangle()).opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct Switch: View {
    let title: String
    @Binding var isOn: Bool
    init(_ title: String, isOn: Binding<Bool>) { self.title = title; _isOn = isOn }
    var body: some View { Toggle(title, isOn: $isOn).toggleStyle(WispToggleStyle(showsLabel: false)) }
}

/// A small set of choices that are all worth seeing.
struct Segments<Value: Hashable, Label: View>: View {
    let title: String
    let options: [(value: Value, name: String)]
    @Binding var selection: Value
    @ViewBuilder var label: (Value, Bool) -> Label
    var body: some View {
        HStack(spacing: 1) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button { selection = option.value } label: {
                    label(option.value, on).font(.system(size: 12.5, weight: on ? .medium : .regular)).foregroundStyle(on ? Design.text : Design.muted)
                        .padding(.horizontal, 10).frame(minWidth: 32).frame(height: 24)
                        .background(on ? Design.selected : .clear, in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(option.name).accessibilityAddTraits(on ? .isSelected : [])
            }
        }.fixedSize().padding(2).background(Design.field, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}
extension Segments where Label == Text {
    init(_ title: String, options: [(value: Value, name: String)], selection: Binding<Value>) {
        self.init(title: title, options: options, selection: selection) { value, _ in Text(options.first { $0.value == value }?.name ?? "") }
    }
}

struct SelectMenu<Value: Hashable>: View {
    struct Option { var value: Value; var name: String; var symbol: String? = nil }
    let title: String
    let options: [Option]
    @Binding var selection: Value
    var width: CGFloat?
    var body: some View {
        let current = options.first { $0.value == selection }
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { option in
                    if let symbol = option.symbol { SwiftUI.Label(option.name, systemImage: symbol).tag(option.value) } else { Text(option.name).tag(option.value) }
                }
            }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 7) {
                if let symbol = current?.symbol { Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Design.dim).frame(width: 14) }
                Text(current?.name ?? "Choose").font(.system(size: 12.5)).foregroundStyle(Design.text).lineLimit(1)
                if width != nil { Spacer(minLength: 0) }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Design.dim)
            }.padding(.leading, 11).padding(.trailing, 9).frame(width: width).frame(height: 28)
                .background(Design.raised, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.1))).contentShape(Rectangle())
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(title).accessibilityValue(current?.name ?? "")
    }
}

struct ActionsMenu<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        Menu { content } label: {
            Image(systemName: "ellipsis").font(.system(size: 12)).foregroundStyle(Design.muted).frame(width: 26, height: 26).contentShape(Rectangle())
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel(title)
    }
}

// MARK: Lists

struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Rectangle().fill(Design.edge).frame(height: 1) }
                    row
                }
            }
        }.overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Design.edge))
    }
}

struct SettingRow<Trailing: View>: View {
    let title: String
    var note = ""
    var symbol: String?
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 12) {
            if let symbol { Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(Design.muted).frame(width: 16) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Design.text)
                if !note.isEmpty { Text(note).font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            trailing
        }.padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 43)
    }
}

/// A row that opens more rows beneath it.
struct ExpandingRow<Content: View>: View {
    let title: String
    var value = ""
    @Binding var isExpanded: Bool
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            Button { isExpanded.toggle() } label: {
                SettingRow(title: title) {
                    HStack(spacing: 9) {
                        Text(value).font(.system(size: 12.5)).foregroundStyle(Design.muted)
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Design.muted).frame(width: 10)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue("\(value), \(isExpanded ? "expanded" : "collapsed")")
            if isExpanded { Rectangle().fill(Design.edge).frame(height: 1); content }
        }
    }
}

struct GroupTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 12.5)).foregroundStyle(Design.muted).padding(.leading, 2).accessibilityAddTraits(.isHeader) }
}

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View { VStack(alignment: .leading, spacing: 8) { GroupTitle(title); content } }
}

struct FootNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 12)).foregroundStyle(Design.dim).fixedSize(horizontal: false, vertical: true).padding(.leading, 2) }
}

struct StatusLabel: View {
    enum Kind { case good, warning, neutral }
    let text: String
    let kind: Kind
    init(_ text: String, _ kind: Kind) { self.text = text; self.kind = kind }
    var body: some View {
        HStack(spacing: 6) {
            if kind != .neutral { Image(systemName: kind == .good ? "checkmark" : "exclamationmark.triangle").font(.system(size: 11, weight: .semibold)) }
            Text(text).font(.system(size: 12.5))
        }.foregroundStyle(kind == .good ? Design.good : (kind == .warning ? Design.warning : Design.muted))
    }
}

struct AppIcon: View {
    let path: String
    var size: CGFloat = 20
    var body: some View { Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: size, height: size).accessibilityHidden(true) }
}

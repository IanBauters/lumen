import SwiftUI
import AppKit

enum Theme {
    static let window = Color(red: 0.08, green: 0.08, blue: 0.08)
    static let bar = Color(red: 0.10, green: 0.10, blue: 0.10)
    static let panel = Color(red: 0.12, green: 0.12, blue: 0.12)
    static let field = Color(red: 0.14, green: 0.14, blue: 0.14)
    static let line = Color(red: 0.17, green: 0.17, blue: 0.17)
    static let muted = Color(red: 0.63, green: 0.63, blue: 0.63)
    static let text = Color(red: 0.90, green: 0.90, blue: 0.90)
    static let accent = Color(red: 0.04, green: 0.52, blue: 1.0)
    static let green = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let red = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let orange = Color(red: 1.0, green: 0.62, blue: 0.04)
}

extension RGB {
    var color: Color { Color(nsColor: nsColor) }
}

struct StatusDot: View {
    let on: Bool
    let label: String
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(on ? Theme.green : Theme.red).frame(width: 8, height: 8)
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
    }
}

struct PillButtonStyle: ButtonStyle {
    var prominent = false
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: prominent || danger ? .semibold : .regular))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(danger ? Theme.red : (prominent ? Theme.accent : Theme.field))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(prominent || danger ? Color.clear : Color.white.opacity(0.12), lineWidth: 1)
            )
            .foregroundStyle(Color.white)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

/// Opens Apple's colour picker for one column.
final class ColourPanelHelper: NSObject {
    static let shared = ColourPanelHelper()
    private var column = 0

    func open(column: Int, colour: RGB) {
        self.column = column
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = colour.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(changed(_:)))
        panel.title = T("Colour for column \(column + 1)", "Kleur voor kolom \(column + 1)")
        panel.makeKeyAndOrderFront(nil)
    }

    /// Closes the panel only if it is editing this column.
    func close(column c: Int) {
        if column == c && NSColorPanel.shared.isVisible { close() }
    }

    func close() {
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
        NSColorPanel.shared.orderOut(nil)
    }

    @objc private func changed(_ sender: NSColorPanel) {
        AppModel.shared.setColour(column, RGB(sender.color))
    }
}

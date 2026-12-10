import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

/// Монохромная матовая палитра; цветом выделяются только состояния.
enum AppTheme {
    static func brand(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xFAFAFA) : Color(hex: 0x18181B)
    }

    static func brandForeground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x09090B) : Color(hex: 0xFAFAFA)
    }

    static let green = Color(hex: 0x34C77B)
    static let amber = Color(hex: 0xE5A033)
    static let red = Color(hex: 0xE5535B)

    static func windowBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x151619) : Color(hex: 0xE7E9ED)
    }

    static func sidebarActive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x24252A) : Color(hex: 0xD9DCE2)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1C1D21) : Color(hex: 0xF1F2F5)
    }

    static func cardBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x212227) : Color(hex: 0xF4F5F7)
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2E2F36) : Color(hex: 0xE2E4E9)
    }

    static func cardBorder(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.08)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AppTheme.brand(scheme).opacity(configuration.isPressed ? 0.82 : (isEnabled ? 1.0 : 0.45)))
            )
            .foregroundStyle(AppTheme.brandForeground(scheme))
    }
}

struct DashboardCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 16
    let content: Content

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.cardBackground(scheme), in: shape)
            .overlay(shape.strokeBorder(AppTheme.cardBorder(scheme), lineWidth: 1))
    }
}

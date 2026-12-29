import SwiftUI
import UIKit

// MARK: - App Appearance Mode

enum WASILAppearance: String, CaseIterable, Identifiable {
    case dark
    case light
    case system

    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .system: return "System"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

// MARK: - 4/8pt Spacing, Radii, Icon & Motion Tokens (UI/UX Pro Max)

enum WASILSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
}

enum WASILIconSize {
    static let sm: CGFloat = 16
    static let md: CGFloat = 20
    static let lg: CGFloat = 24
    static let touchTarget: CGFloat = 44
}

enum WASILMotion {
    static func press(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.10) : .spring(response: 0.22, dampingFraction: 0.80)
    }

    static func snappy(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.30, dampingFraction: 0.78)
    }

    static func scrub(reduceMotion: Bool) -> Animation {
        reduceMotion ? .linear(duration: 0.05) : .interactiveSpring(response: 0.16, dampingFraction: 0.78)
    }

    /// Exit transitions are intentionally faster (~65%) than enter transitions.
    static func exit(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.08) : .easeOut(duration: 0.18)
    }
}

// MARK: - Adaptive Brand Design System (WCAG AA >= 4.5:1 Verified in Both Modes)

enum WASILTheme {
    // Core Surfaces (Obsidian & Burnished Copper)
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x0E1013)
            : UIColor(hex: 0xF5F3EE)
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x171A1F)
            : UIColor(hex: 0xFFFFFF)
    })

    static let surfaceElevated = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x21252C)
            : UIColor(hex: 0xEFECE4)
    })

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x2D333E)
            : UIColor(hex: 0xDFDAD0)
    })

    static let cardTopSheen = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.09)
            : UIColor(white: 1.0, alpha: 0.90)
    })

    // Brand Copper Accent (AA >= 5.2:1 with white text in light mode & on dark surfaces)
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xDE8A52)
            : UIColor(hex: 0xA85524)
    })

    static let accentDeep = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xAE5B29)
            : UIColor(hex: 0x864018)
    })

    static let accentGradient = LinearGradient(
        colors: [
            Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xD8844E) : UIColor(hex: 0xB85E29) }),
            Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xA85524) : UIColor(hex: 0x8C4319) })
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // Ink Hierarchy (all normal text tones >= 4.5:1 against surface)
    static let inkPrimary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xF5F4F0)
            : UIColor(hex: 0x14171C)
    })

    static let inkSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xA6AEBC)
            : UIColor(hex: 0x4E5563)
    })

    static let inkTertiary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x848D9C)
            : UIColor(hex: 0x626A78)
    })

    // Semantic Status Palette (tuned for high contrast in Light & Dark)
    static let success = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x3EC283)
            : UIColor(hex: 0x157A4B)
    })

    static let warning = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xEEA23E)
            : UIColor(hex: 0xA86209)
    })

    static let danger = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xF06868)
            : UIColor(hex: 0xC42F2F)
    })

    static let info = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x40B0C2)
            : UIColor(hex: 0x146E7D)
    })

    static let indigo = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0x998BF5)
            : UIColor(hex: 0x5544BD)
    })

    static let plum = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xCB7CEB)
            : UIColor(hex: 0x8D3BA8)
    })

    // Radii
    static let cardRadius: CGFloat = 18
    static let innerRadius: CGFloat = 12
    static let chipRadius: CGFloat = 100

    // Stage & Status Colors
    static func stageColor(_ stage: String) -> Color {
        switch stage {
        case "New": return info
        case "Contacted": return indigo
        case "Qualified": return warning
        case "Quotation": return accent
        case "Negotiation": return plum
        case "Won": return success
        case "Lost": return danger
        default: return inkSecondary
        }
    }

    static func quoteStatusColor(_ status: String) -> Color {
        switch status {
        case "Draft": return inkSecondary
        case "Sent": return info
        case "Accepted": return success
        case "Rejected": return danger
        case "Expired": return warning
        default: return inkSecondary
        }
    }

    static func visitTypeIcon(_ type: String) -> String {
        switch type {
        case "Customer Meeting": return "person.2.fill"
        case "Product Presentation": return "sparkles.tv.fill"
        case "Follow-up": return "arrow.clockwise.circle.fill"
        case "Sales Discussion": return "briefcase.fill"
        case "Negotiation": return "bubble.left.and.bubble.right.fill"
        case "Order Discussion": return "cart.fill"
        case "Technical Support": return "wrench.and.screwdriver.fill"
        case "Introduction Visit": return "hand.wave.fill"
        default: return "calendar"
        }
    }

    static func orgTypeIcon(_ type: String) -> String {
        switch type {
        case "Government Hospital", "Private Hospital": return "cross.case.fill"
        case "Dental Center", "Dental Clinic": return "mouth.fill"
        case "Medical Center": return "stethoscope"
        case "University": return "graduationcap.fill"
        case "Government Entity": return "building.columns.fill"
        default: return "building.2.fill"
        }
    }

    static func interestColor(_ level: String) -> Color {
        switch level {
        case "Ordered": return success
        case "Requested Quote": return accent
        case "High": return warning
        case "Interested": return info
        case "Low": return inkSecondary
        default: return inkTertiary
        }
    }
}

typealias FieldTrackTheme = WASILTheme

// MARK: - Color & UIColor Hex Helpers

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

// MARK: - Tactile Press Button Style (Stable Bounds + Reduced Motion Aware)

struct WASILPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.975
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(WASILMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Readable Measure Container (Adaptive Phone + iPad/Landscape Gutters)

struct WASILReadableContainerModifier: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: sizeClass == .regular ? 740 : .infinity)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    func wasilReadableWidth() -> some View {
        modifier(WASILReadableContainerModifier())
    }
}

// MARK: - Action Confirmation Toast System

struct WASILToastItem: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let icon: String
    let tint: Color

    static func == (lhs: WASILToastItem, rhs: WASILToastItem) -> Bool {
        lhs.id == rhs.id
    }
}

@Observable
final class WASILToastCenter {
    var current: WASILToastItem?
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String, icon: String = "checkmark.circle.fill", tint: Color = WASILTheme.success) {
        dismissTask?.cancel()
        current = WASILToastItem(message: message, icon: icon, tint: tint)
        UIAccessibility.post(notification: .announcement, argument: message)
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }
}

struct WASILToastBanner: View {
    let item: WASILToastItem
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: WASILSpacing.sm) {
            Image(systemName: item.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(item.tint)
                .accessibilityHidden(true)

            Text(item.message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(WASILTheme.inkPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, WASILSpacing.lg)
        .padding(.vertical, 11)
        .background(.ultraThinMaterial)
        .background(
            Capsule(style: .continuous)
                .fill(colorScheme == .dark ? Color(hex: "171A1F").opacity(0.65) : Color.white.opacity(0.75))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(item.tint.opacity(0.35), lineWidth: 1)
        )
        .clipShape(Capsule(style: .continuous))
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.38 : 0.12), radius: 14, x: 0, y: 6)
        .padding(.horizontal, WASILSpacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: - Reusable Executive Components

struct WASILCard<Content: View>: View {
    var padding: CGFloat = WASILSpacing.lg
    var cornerRadius: CGFloat = WASILTheme.cardRadius
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WASILTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                WASILTheme.cardTopSheen,
                                WASILTheme.border.opacity(0.9),
                                WASILTheme.border.opacity(0.65)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: colorScheme == .dark ? .clear : Color.black.opacity(0.045),
                radius: 10,
                x: 0,
                y: 3
            )
    }
}

struct WASILSectionHeader: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var actionTitle: LocalizedStringKey? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: WASILSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(WASILTheme.inkPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(WASILTheme.inkSecondary)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: WASILSpacing.xs) {
                        Text(actionTitle)
                        Image(systemName: "chevron.forward")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(WASILTheme.accent)
                    .frame(minHeight: WASILIconSize.touchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(WASILPressButtonStyle())
            }
        }
    }
}

struct WASILPillBadge: View {
    let text: LocalizedStringKey
    var icon: String? = nil
    var color: Color = WASILTheme.accent

    var body: some View {
        HStack(spacing: WASILSpacing.xs) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.14))
        .clipShape(Capsule())
    }
}

struct WASILFilterChip: View {
    let title: LocalizedStringKey
    var count: Int? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.footnote.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isSelected ? Color.white.opacity(0.24) : WASILTheme.surfaceElevated)
                        .clipShape(Capsule())
                }
            }
            .foregroundStyle(isSelected ? .white : WASILTheme.inkSecondary)
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background(isSelected ? WASILTheme.accent : WASILTheme.surface)
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : WASILTheme.border, lineWidth: 1)
            )
            .clipShape(Capsule())
            .padding(.vertical, 3) // Expands vertical touch target to >= 44pt
            .contentShape(Rectangle())
        }
        .buttonStyle(WASILPressButtonStyle())
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

struct WASILIconTile: View {
    let systemImage: String
    var color: Color = WASILTheme.accent
    var size: CGFloat = 42

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Accessible 44x44pt minimum hit-target circular icon button with sleek visual badge.
struct WASILCircleActionButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let color: Color
    var background: Color? = nil
    var visualSize: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: visualSize, height: visualSize)
                .background(background ?? color.opacity(0.14))
                .clipShape(Circle())
                .frame(minWidth: WASILIconSize.touchTarget, minHeight: WASILIconSize.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(WASILPressButtonStyle(pressedScale: 0.92))
        .accessibilityLabel(label)
    }
}

struct WASILMonogramAvatar: View {
    let name: String
    var color: Color = WASILTheme.accent
    var size: CGFloat = 44

    private var initials: String {
        let parts = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
            .prefix(2)
        let chars = parts.compactMap(\.first)
        return chars.isEmpty ? "?" : String(chars).uppercased()
    }

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14))
            .overlay(
                Circle().strokeBorder(color.opacity(0.28), lineWidth: 1)
            )
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

struct WASILStatTile: View {
    let title: LocalizedStringKey
    let value: String
    let subtitle: LocalizedStringKey
    let icon: String
    let color: Color
    var badgeCount: Int = 0
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            action?()
        } label: {
            WASILCard(padding: 14) {
                VStack(alignment: .leading, spacing: WASILSpacing.md) {
                    HStack(alignment: .top) {
                        WASILIconTile(systemImage: icon, color: color, size: 36)
                        Spacer()
                        if badgeCount > 0 {
                            Text("\(badgeCount)")
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(WASILTheme.danger)
                                .clipShape(Capsule())
                        } else if action != nil {
                            Image(systemName: "arrow.up.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(WASILTheme.inkTertiary)
                                .accessibilityHidden(true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(value)
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)

                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .lineLimit(1)

                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .buttonStyle(WASILPressButtonStyle())
        .disabled(action == nil)
        .accessibilityElement(children: .combine)
    }
}

struct WASILEmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var actionTitle: LocalizedStringKey? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        WASILCard(padding: WASILSpacing.xl) {
            VStack(spacing: WASILSpacing.md) {
                WASILIconTile(systemImage: icon, color: WASILTheme.accent, size: 54)

                Text(title)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(WASILTheme.inkPrimary)
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(WASILTheme.inkSecondary)
                    .multilineTextAlignment(.center)

                if let actionTitle, let action {
                    Button(action: action) {
                        Text(actionTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, WASILSpacing.xl)
                            .frame(minHeight: WASILIconSize.touchTarget)
                            .background(WASILTheme.accentGradient)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(WASILPressButtonStyle())
                    .padding(.top, WASILSpacing.xs)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, WASILSpacing.md)
        }
    }
}

struct WASILSegmentedBar<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> LocalizedStringKey
    let icon: (T) -> String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: WASILSpacing.xs) {
            ForEach(items) { item in
                let active = selection == item
                Button {
                    withAnimation(WASILMotion.snappy(reduceMotion: reduceMotion)) {
                        selection = item
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: icon(item))
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(title(item))
                            .font(.footnote.weight(active ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(active ? .white : WASILTheme.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .padding(.horizontal, WASILSpacing.sm)
                    .background(active ? WASILTheme.accent : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(WASILPressButtonStyle(pressedScale: 0.98))
                .accessibilityAddTraits(active ? [.isSelected] : [])
            }
        }
        .padding(WASILSpacing.xs)
        .background(WASILTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WASILTheme.border.opacity(0.9), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct WASILSearchField: View {
    @Binding var text: String
    let prompt: LocalizedStringKey

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(WASILTheme.inkTertiary)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .font(.body)
                .foregroundStyle(WASILTheme.inkPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(WASILTheme.inkTertiary)
                        .frame(minWidth: 36, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: WASILIconSize.touchTarget)
        .background(WASILTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(WASILTheme.border.opacity(0.9), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

struct WASILDetailRow: View {
    let icon: String
    let label: LocalizedStringKey
    let value: String
    var valueColor: Color = WASILTheme.inkPrimary

    var body: some View {
        HStack(spacing: WASILSpacing.md) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(WASILTheme.accent)
                .frame(width: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(WASILTheme.inkSecondary)
                Text(value)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(valueColor)
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Formatting Helpers

enum WASILFormatters {
    static func compactSAR(_ amount: Double, currencyCode: String = "SAR") -> String {
        if abs(amount) >= 1_000_000 {
            return "\((amount / 1_000_000).formatted(.number.precision(.fractionLength(0...1))))M \(currencyCode)"
        }
        if abs(amount) >= 10_000 {
            return "\((amount / 1_000).formatted(.number.precision(.fractionLength(0...1))))K \(currencyCode)"
        }
        return amount.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))
    }

    static func fileSize(_ byteCount: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    static func greetingKey(for date: Date = Date()) -> LocalizedStringKey {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }
}

// MARK: - Field Pulse Custom Vector Tab Icons

enum WASILTab: Int, CaseIterable, Identifiable, Hashable {
    case home = 0
    case visits = 1
    case clients = 2
    case sales = 3
    case tasks = 4

    var id: Int { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .home: return "Home"
        case .visits: return "Visits"
        case .clients: return "Clients"
        case .sales: return "Sales"
        case .tasks: return "Tasks"
        }
    }
}

struct WASILFieldPulseIcon: View {
    let tab: WASILTab
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            switch tab {
            case .home:
                FieldPulseSparkShape()
                    .fill(isActive ? WASILTheme.accent.opacity(0.24) : Color.clear)
                FieldPulseSparkShape()
                    .stroke(
                        style: StrokeStyle(lineWidth: isActive ? 2.0 : 1.75, lineCap: .round, lineJoin: .round)
                    )

            case .visits:
                FieldPulseRouteNodesShape()
                    .fill(isActive ? WASILTheme.accent.opacity(0.28) : Color.clear)
                FieldPulseRouteShape()
                    .stroke(
                        style: StrokeStyle(lineWidth: isActive ? 2.0 : 1.75, lineCap: .round, lineJoin: .round)
                    )

            case .clients:
                FieldPulseClientsBoxShape()
                    .fill(isActive ? WASILTheme.accent.opacity(0.20) : Color.clear)
                FieldPulseClientsShape()
                    .stroke(
                        style: StrokeStyle(lineWidth: isActive ? 2.0 : 1.75, lineCap: .round, lineJoin: .round)
                    )

            case .sales:
                FieldPulseSalesBarsShape()
                    .stroke(
                        style: StrokeStyle(lineWidth: isActive ? 2.5 : 2.1, lineCap: .round, lineJoin: .round)
                    )

            case .tasks:
                FieldPulseBoltShape()
                    .fill(isActive ? WASILTheme.accent.opacity(0.26) : Color.clear)
                FieldPulseBoltShape()
                    .stroke(
                        style: StrokeStyle(lineWidth: isActive ? 2.0 : 1.75, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .frame(width: 22, height: 22)
        .scaleEffect(isActive && !reduceMotion ? 1.07 : 1.0)
        .animation(WASILMotion.snappy(reduceMotion: reduceMotion), value: isActive)
        .accessibilityHidden(true)
    }
}

private struct FieldPulseSparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        var p = Path()
        p.move(to: CGPoint(x: 12 * sx, y: 2.8 * sy))
        p.addLine(to: CGPoint(x: 14.5 * sx, y: 9.0 * sy))
        p.addLine(to: CGPoint(x: 20.8 * sx, y: 11.5 * sy))
        p.addLine(to: CGPoint(x: 14.5 * sx, y: 14.0 * sy))
        p.addLine(to: CGPoint(x: 12 * sx, y: 20.2 * sy))
        p.addLine(to: CGPoint(x: 9.5 * sx, y: 14.0 * sy))
        p.addLine(to: CGPoint(x: 3.2 * sx, y: 11.5 * sy))
        p.addLine(to: CGPoint(x: 9.5 * sx, y: 9.0 * sy))
        p.closeSubpath()
        return p
    }
}

private struct FieldPulseRouteNodesShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        var p = Path()
        p.addEllipse(in: CGRect(x: 3.4 * sx, y: 15.4 * sy, width: 5.2 * sx, height: 5.2 * sy))
        p.addEllipse(in: CGRect(x: 15.4 * sx, y: 3.4 * sy, width: 5.2 * sx, height: 5.2 * sy))
        return p
    }
}

private struct FieldPulseRouteShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        var p = Path()
        p.addEllipse(in: CGRect(x: 3.4 * sx, y: 15.4 * sy, width: 5.2 * sx, height: 5.2 * sy))
        p.addEllipse(in: CGRect(x: 15.4 * sx, y: 3.4 * sy, width: 5.2 * sx, height: 5.2 * sy))
        p.move(to: CGPoint(x: 8.6 * sx, y: 18.0 * sy))
        p.addLine(to: CGPoint(x: 13.5 * sx, y: 18.0 * sy))
        p.addQuadCurve(
            to: CGPoint(x: 16.5 * sx, y: 15.0 * sy),
            control: CGPoint(x: 16.5 * sx, y: 18.0 * sy)
        )
        p.addLine(to: CGPoint(x: 16.5 * sx, y: 12.2 * sy))
        p.addQuadCurve(
            to: CGPoint(x: 18.0 * sx, y: 8.6 * sy),
            control: CGPoint(x: 16.5 * sx, y: 9.6 * sy)
        )
        return p
    }
}

private struct FieldPulseClientsBoxShape: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = rect.insetBy(dx: rect.width * (3.8 / 24), dy: rect.height * (3.8 / 24))
        return Path(roundedRect: inset, cornerRadius: rect.width * (4.4 / 24), style: .continuous)
    }
}

private struct FieldPulseClientsShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        var p = FieldPulseClientsBoxShape().path(in: rect)
        p.move(to: CGPoint(x: 12 * sx, y: 8.2 * sy))
        p.addLine(to: CGPoint(x: 12 * sx, y: 15.8 * sy))
        p.move(to: CGPoint(x: 8.2 * sx, y: 12 * sy))
        p.addLine(to: CGPoint(x: 15.8 * sx, y: 12 * sy))
        return p
    }
}

private struct FieldPulseSalesBarsShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        var p = Path()
        p.move(to: CGPoint(x: 5.5 * sx, y: 19.2 * sy))
        p.addLine(to: CGPoint(x: 5.5 * sx, y: 11.4 * sy))
        p.move(to: CGPoint(x: 12.0 * sx, y: 19.2 * sy))
        p.addLine(to: CGPoint(x: 12.0 * sx, y: 4.8 * sy))
        p.move(to: CGPoint(x: 18.5 * sx, y: 19.2 * sy))
        p.addLine(to: CGPoint(x: 18.5 * sx, y: 8.8 * sy))
        return p
    }
}

private struct FieldPulseBoltShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        var p = Path()
        p.move(to: CGPoint(x: 13.2 * sx, y: 2.8 * sy))
        p.addLine(to: CGPoint(x: 5.2 * sx, y: 13.6 * sy))
        p.addLine(to: CGPoint(x: 11.2 * sx, y: 13.6 * sy))
        p.addLine(to: CGPoint(x: 10.2 * sx, y: 21.2 * sy))
        p.addLine(to: CGPoint(x: 18.8 * sx, y: 10.4 * sy))
        p.addLine(to: CGPoint(x: 12.8 * sx, y: 10.4 * sy))
        p.closeSubpath()
        return p
    }
}

// MARK: - Interactive Liquid-Glass Floating Tab Bar (Tap + Scrub-Drag + Full VoiceOver & Reduced Motion)

private struct WASILTabFrameKey: PreferenceKey {
    static var defaultValue: [WASILTab: CGRect] = [:]
    static func reduce(value: inout [WASILTab: CGRect], nextValue: () -> [WASILTab: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct WASILFloatingTabBar: View {
    @Binding var selectedTab: WASILTab
    var overdueCount: Int = 0

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var tabFrames: [WASILTab: CGRect] = [:]
    @State private var isScrubbing = false
    @State private var dragX: CGFloat? = nil

    private let barSpaceName = "WASILFloatingTabBarSpace"

    private var activeFrame: CGRect? {
        tabFrames[selectedTab]
    }

    private var minMidX: CGFloat {
        tabFrames.values.map(\.midX).min() ?? 0
    }

    private var maxMidX: CGFloat {
        tabFrames.values.map(\.midX).max() ?? 0
    }

    private var pillCenterX: CGFloat {
        if isScrubbing, let dragX, !tabFrames.isEmpty {
            return min(max(dragX, minMidX), maxMidX)
        }
        return activeFrame?.midX ?? 0
    }

    private var pillWidth: CGFloat {
        let base = activeFrame?.width ?? 64
        return isScrubbing && !reduceMotion ? base * 1.07 : base
    }

    var body: some View {
        ZStack {
            // Frosted Liquid-Glass Capsule Shell
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule(style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color(hex: "14171D").opacity(0.48)
                                : Color.white.opacity(0.62)
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.28), Color.white.opacity(0.06), WASILTheme.accent.opacity(0.22)]
                                    : [Color.white.opacity(0.95), Color.black.opacity(0.10), WASILTheme.accent.opacity(0.28)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.1
                        )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.14),
                    radius: 22,
                    x: 0,
                    y: 10
                )

            // Sliding Interactive Glass Lens Pill (LTR coordinate layer to match physical GeometryReader & DragGesture)
            ZStack {
                if let frame = activeFrame, frame.width > 0 {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    WASILTheme.accent.opacity(isScrubbing ? 0.34 : 0.22),
                                    WASILTheme.accentDeep.opacity(isScrubbing ? 0.24 : 0.13)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(isScrubbing ? 0.50 : 0.32),
                                            WASILTheme.accent.opacity(isScrubbing ? 0.65 : 0.40)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: isScrubbing ? 1.4 : 1.0
                                )
                        )
                        .shadow(
                            color: WASILTheme.accent.opacity(isScrubbing ? 0.35 : 0.15),
                            radius: isScrubbing ? 12 : 6,
                            x: 0,
                            y: 2
                        )
                        .frame(width: max(48, pillWidth - 4), height: isScrubbing && !reduceMotion ? 56 : 52)
                        .position(x: pillCenterX, y: 33)
                        .animation(
                            isScrubbing
                                ? WASILMotion.scrub(reduceMotion: reduceMotion)
                                : WASILMotion.snappy(reduceMotion: reduceMotion),
                            value: pillCenterX
                        )
                        .animation(WASILMotion.press(reduceMotion: reduceMotion), value: isScrubbing)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false)

            // Tab Items (Accessible single-tap + VoiceOver support alongside Drag Scrubbing)
            HStack(spacing: 0) {
                ForEach(WASILTab.allCases) { tab in
                    let isActive = selectedTab == tab
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            WASILFieldPulseIcon(tab: tab, isActive: isActive)
                                .foregroundStyle(isActive ? WASILTheme.accent : WASILTheme.inkSecondary)

                            if tab == .tasks && overdueCount > 0 {
                                Circle()
                                    .fill(WASILTheme.danger)
                                    .frame(width: 7, height: 7)
                                    .offset(x: 4, y: -2)
                                    .accessibilityHidden(true)
                            }
                        }

                        Text(tab.titleKey)
                            .font(.system(.caption2, design: .rounded, weight: isActive ? .bold : .medium))
                            .foregroundStyle(isActive ? WASILTheme.accent : WASILTheme.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(tab.titleKey)
                    .accessibilityValue(tab == .tasks && overdueCount > 0 ? "\(overdueCount) \(String(localized: "Overdue"))" : "")
                    .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : [.isButton])
                    .accessibilityAction {
                        withAnimation(WASILMotion.snappy(reduceMotion: reduceMotion)) {
                            selectedTab = tab
                        }
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: WASILTabFrameKey.self,
                                value: [tab: geo.frame(in: .named(barSpaceName))]
                            )
                        }
                    )
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(maxWidth: sizeClass == .regular ? 520 : .infinity)
        .frame(height: 66)
        .coordinateSpace(name: barSpaceName)
        .onPreferenceChange(WASILTabFrameKey.self) { frames in
            tabFrames = frames
        }
        .contentShape(Capsule(style: .continuous))
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(barSpaceName))
                .onChanged { value in
                    let locationX = value.location.x
                    let moved = abs(value.translation.width) > 6 || abs(value.translation.height) > 6
                    if moved && !isScrubbing {
                        isScrubbing = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    if isScrubbing {
                        dragX = locationX
                    }
                    if let targetTab = nearestTab(to: locationX), targetTab != selectedTab {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(WASILMotion.snappy(reduceMotion: reduceMotion)) {
                            selectedTab = targetTab
                        }
                    }
                }
                .onEnded { value in
                    if let targetTab = nearestTab(to: value.location.x) {
                        if targetTab != selectedTab {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        withAnimation(WASILMotion.snappy(reduceMotion: reduceMotion)) {
                            selectedTab = targetTab
                        }
                    }
                    withAnimation(WASILMotion.exit(reduceMotion: reduceMotion)) {
                        isScrubbing = false
                        dragX = nil
                    }
                }
        )
        .padding(.horizontal, WASILSpacing.lg)
        .padding(.bottom, 6)
    }

    private func nearestTab(to x: CGFloat) -> WASILTab? {
        tabFrames.min(by: { abs($0.value.midX - x) < abs($1.value.midX - x) })?.key
    }
}

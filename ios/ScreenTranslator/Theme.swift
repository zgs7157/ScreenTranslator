import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: opacity)
    }

    static let stBg = Color(hex: 0x08101f)
    static let stBg2 = Color(hex: 0x0b1a33)
    static let stCard = Color(hex: 0x0e1a2e)
    static let stCard2 = Color(hex: 0x12233d)
    static let stBorder = Color(hex: 0x1e3a5f)
    static let stCyan = Color(hex: 0x5ad1ff)
    static let stBlue = Color(hex: 0x1f8fd6)
    static let stText = Color(hex: 0xe6f1ff)
    static let stSub = Color(hex: 0x8aa0bd)
    static let stDanger = Color(hex: 0xff5d6c)
    static let stOk = Color(hex: 0x35d49a)
}

struct STBackground: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x08101f), Color(hex: 0x0a1a33), Color(hex: 0x071226)],
                       startPoint: .topLeading,
                       endPoint: .bottomTrailing)
            .ignoresSafeArea()
    }
}

struct STCardModifier: ViewModifier {
    var padding: CGFloat = 14
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.stCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.stBorder, lineWidth: 1)
            )
    }
}

extension View {
    func stCard(padding: CGFloat = 14) -> some View {
        modifier(STCardModifier(padding: padding))
    }
}

struct STPrimaryButtonStyle: ButtonStyle {
    var tint: Color = .stBlue
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(Color(hex: 0x04121f))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color.stCyan, tint],
                                         startPoint: .leading,
                                         endPoint: .trailing))
            )
            .opacity(configuration.isPressed ? 0.72 : 1.0)
    }
}

struct STGhostButtonStyle: ButtonStyle {
    var tint: Color = .stCyan
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.22 : 0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(tint.opacity(0.45), lineWidth: 1)
            )
    }
}

struct STSectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(Color.stSub)
            .textCase(.uppercase)
            .kerning(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct STFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 15))
            .foregroundColor(Color.stText)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0x0a1628))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.stBorder, lineWidth: 1)
            )
    }
}

extension View {
    func stField() -> some View { modifier(STFieldStyle()) }
}
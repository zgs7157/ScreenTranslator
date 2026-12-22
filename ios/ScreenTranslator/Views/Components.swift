import SwiftUI
import UIKit

struct LangMenu: View {
    let title: String
    let options: [LangOption]
    @Binding var selected: String
    @AppStorage("uiLang") private var uiLang = "auto"

    var body: some View {
        Menu {
            ForEach(options) { o in
                Button {
                    selected = o.code
                } label: {
                    if o.code == selected {
                        Label(Langs.name(o.code, ui: uiLang), systemImage: "checkmark")
                    } else {
                        Text(Langs.name(o.code, ui: uiLang))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.stText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color.stSub)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x0a1628)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.stBorder, lineWidth: 1))
        }
    }
}

struct CopyButton: View {
    let text: String
    let uiLang: String
    @State private var done = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            done = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { done = false }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: done ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 12, weight: .semibold))
                Text(done ? L.t("已复制", "Copied", uiLang) : L.t("复制", "Copy", uiLang))
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(done ? Color.stOk : Color.stCyan)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.stCyan.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var valueColor: Color = .stText

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Color.stSub)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(valueColor)
                .lineLimit(1)
        }
    }
}
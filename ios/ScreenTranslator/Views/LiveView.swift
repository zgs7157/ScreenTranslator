import SwiftUI
import UIKit

struct LiveView: View {
    @StateObject private var pipeline = LivePipeline.shared
    @StateObject private var pip = LivePipeline.shared.pip
    @AppStorage("uiLang") private var uiLang = "auto"
    @AppStorage("targetLang") private var targetLang = "zh-Hans"
    @AppStorage("engine") private var engine = "bing"
    @State private var copiedUrl = false

    var body: some View {
        ZStack {
            STBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    statusCard
                    controlCard
                    previewCard
                    triggerCard
                    guideCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color.stCyan)
                Text(L.t("实时屏幕翻译", "Live Screen Translation", uiLang))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color.stText)
            }
            Text(L.t("屏幕广播抓画面 → 离线 OCR → 翻译 → 画中画浮窗显示译文",
                     "Screen broadcast → offline OCR → translate → floating PiP subtitle",
                     uiLang))
                .font(.system(size: 13))
                .foregroundColor(Color.stSub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 状态

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("运行状态", "Status", uiLang))
            InfoRow(label: L.t("广播接收端", "Broadcast receiver", uiLang),
                    value: pipeline.receiverRunning ? L.t("已监听", "Listening", uiLang) : L.t("未启动", "Stopped", uiLang),
                    valueColor: pipeline.receiverRunning ? Color.stOk : Color.stSub)
            InfoRow(label: L.t("已接收画面帧", "Frames received", uiLang),
                    value: "\(pipeline.frameCount)",
                    valueColor: pipeline.frameCount > 0 ? Color.stOk : Color.stSub)
            InfoRow(label: L.t("画中画浮窗", "Picture in Picture", uiLang),
                    value: pip.isActive ? L.t("显示中", "Showing", uiLang) : L.t("未开启", "Off", uiLang),
                    valueColor: pip.isActive ? Color.stOk : Color.stSub)
            InfoRow(label: L.t("翻译引擎", "Engine", uiLang),
                    value: (EngineKind(rawValue: engine) ?? .bing).title(uiLang))
            InfoRow(label: L.t("目标语言", "Target language", uiLang),
                    value: Langs.name(targetLang, ui: uiLang))
            if !pipeline.status.isEmpty {
                Text(pipeline.status)
                    .font(.system(size: 13))
                    .foregroundColor(Color.stSub)
            }
            if !pipeline.lastError.isEmpty {
                Text(pipeline.lastError)
                    .font(.system(size: 13))
                    .foregroundColor(Color.stDanger)
            }
            if !pip.lastError.isEmpty {
                Text(pip.lastError)
                    .font(.system(size: 13))
                    .foregroundColor(Color.stDanger)
            }
        }
        .stCard()
    }

    // MARK: - 控制按钮

    private var controlCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            STSectionTitle(text: L.t("开始使用", "Get started", uiLang))

            Button {
                startLive()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "record.circle")
                    Text(L.t("一键开始（画中画 + 屏幕广播）", "Start all (PiP + broadcast)", uiLang))
                }
            }
            .buttonStyle(STPrimaryButtonStyle())

            Button {
                if pip.isActive { pip.stop() } else { pip.start() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: pip.isActive ? "pip.exit" : "pip.enter")
                    Text(pip.isActive ? L.t("关闭画中画浮窗", "Stop PiP window", uiLang)
                                      : L.t("只开启画中画浮窗", "Open PiP window only", uiLang))
                }
            }
            .buttonStyle(STGhostButtonStyle())

            Text(L.t("首次会弹出系统广播确认框，选「ScreenTranslator 广播」并点「开始直播」；之后每次点「一键开始」会自动拉起它。",
                     "The first time iOS asks for confirmation — pick “ScreenTranslator Broadcast” and tap Start Broadcast. After that “Start all” brings it up automatically.",
                     uiLang))
                .font(.system(size: 12))
                .foregroundColor(Color.stSub)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                BroadcastPicker()
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L.t("系统广播按钮", "System broadcast button", uiLang))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.stText)
                    Text(L.t("「一键开始」没弹出广播框时，点左边的圆形按钮手动选择 ScreenTranslator 广播。",
                             "If “Start all” doesn’t bring up the sheet, tap the round button on the left and pick ScreenTranslator Broadcast.",
                             uiLang))
                        .font(.system(size: 11.5))
                        .foregroundColor(Color.stSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                Text(L.t("快捷触发：", "Quick trigger:", uiLang))
                    .font(.system(size: 13))
                    .foregroundColor(Color.stSub)
                Spacer()
                Button {
                    UIPasteboard.general.string = "screentranslator://start"
                    copiedUrl = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copiedUrl = false }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copiedUrl ? "checkmark" : "link")
                        Text(copiedUrl ? L.t("已复制", "Copied", uiLang) : "screentranslator://start")
                    }
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(copiedUrl ? Color.stOk : Color.stCyan)
                }
                .buttonStyle(.plain)
            }
        }
        .stCard()
    }

    // MARK: - 当前译文预览

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                STSectionTitle(text: L.t("当前译文", "Live translation", uiLang))
                Spacer()
                if !pipeline.translated.isEmpty {
                    CopyButton(text: pipeline.translated, uiLang: uiLang)
                }
            }
            if pipeline.translated.isEmpty {
                Text(L.t("开始广播后，译文会实时出现在这里和画中画浮窗里。",
                         "Once broadcasting starts, translated text appears here and in the PiP window.",
                         uiLang))
                    .font(.system(size: 14))
                    .foregroundColor(Color.stSub)
            } else {
                if !pipeline.original.isEmpty {
                    Text(pipeline.original)
                        .font(.system(size: 12))
                        .foregroundColor(Color.stSub)
                        .lineLimit(3)
                }
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.stCyan)
                        .frame(width: 4)
                    Text(pipeline.translated)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color.stText)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x0a1628)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.stBorder, lineWidth: 1))
            }
        }
        .stCard()
    }

    // MARK: - 便捷触发

    private var triggerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("轻点背面 / 控制中心快速触发", "Back Tap / Control Center", uiLang))
            guideLine("1", L.t("打开「快捷指令」App → 新建快捷指令 → 添加操作「打开 URL」→ 填入 screentranslator://start",
                               "Open Shortcuts → new shortcut → add “Open URL” → enter screentranslator://start",
                               uiLang))
            guideLine("2", L.t("「设置 → 辅助功能 → 触控 → 轻点背面 → 轻点两下」选择这个快捷指令",
                               "Settings → Accessibility → Touch → Back Tap → Double Tap → choose that shortcut",
                               uiLang))
            guideLine("3", L.t("也可以把该快捷指令添加到「控制中心」里点开；「一键开始」没弹出广播框时，点上方圆形系统广播按钮手动开始",
                               "You can also add that shortcut to Control Center. If “Start all” doesn’t show the broadcast sheet, tap the round system broadcast button above",
                               uiLang))
            guideLine("4", L.t("快捷指令打开本 App 后会自动开启画中画并拉起广播选择器；如果没弹出，点上方「一键开始」即可",
                               "The link auto-opens PiP and shows the broadcast picker; if nothing pops up, tap “Start all” above",
                               uiLang))
        }
        .stCard()
    }

    private func guideLine(_ idx: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(idx)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(hex: 0x04121f))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.stCyan))
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(Color.stText.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 说明

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            STSectionTitle(text: L.t("说明", "Notes", uiLang))
            Text(L.t("• 抓屏由系统「屏幕广播」完成，App 只能看到你主动开启广播后的画面。\n• OCR 在本机离线完成（Vision / ML Kit 同级），只有识别出的文字会发给所选翻译引擎。\n• 设备端翻译（Apple 离线）需 iOS 18+，首次使用按提示下载语言包。\n• 带 FLAG_SECURE 类保护的界面（银行、DRM 视频）系统会禁止抓取，属于正常现象。",
                     "• Screen capture uses the system Broadcast feature; the app only sees frames after you start broadcasting.\n• OCR runs offline on-device; only recognized text is sent to the chosen translation engine.\n• On-device Apple translation needs iOS 18+ and a one-time language pack download.\n• Protected screens (banking, DRM video) cannot be captured by the system — expected behaviour.",
                     uiLang))
                .font(.system(size: 13))
                .foregroundColor(Color.stSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .stCard()
    }

    // MARK: - 动作

    private func startLive() {
        pipeline.startReceiver()
        pip.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            BroadcastPickerController.shared.trigger()
        }
    }
}
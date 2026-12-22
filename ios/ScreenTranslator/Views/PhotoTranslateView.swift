import SwiftUI
import PhotosUI
import UIKit

struct PhotoTranslateView: View {
    @AppStorage("uiLang") private var uiLang = "auto"
    @AppStorage("targetLang") private var targetLang = "zh-Hans"

    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var original = ""
    @State private var translated = ""
    @State private var busy = false
    @State private var stage = ""
    @State private var error = ""
    @State private var showCamera = false

    var body: some View {
        ZStack {
            STBackground()
            ScrollView {
                VStack(spacing: 14) {
                    actionCard
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 280)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.stBorder, lineWidth: 1))
                    }
                    if busy {
                        HStack(spacing: 10) {
                            ProgressView().tint(Color.stCyan)
                            Text(stage.isEmpty ? L.t("处理中…", "Working…", uiLang) : stage)
                                .font(.system(size: 14))
                                .foregroundColor(Color.stSub)
                            Spacer()
                        }
                        .stCard()
                    }
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: 13))
                            .foregroundColor(Color.stDanger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .stCard()
                    }
                    if !original.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                STSectionTitle(text: L.t("识别到的原文", "Recognized text", uiLang))
                                Spacer()
                                CopyButton(text: original, uiLang: uiLang)
                            }
                            Text(original)
                                .font(.system(size: 14))
                                .foregroundColor(Color.stSub)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .stCard()
                    }
                    if !translated.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                STSectionTitle(text: L.t("译文", "Translation", uiLang))
                                Spacer()
                                CopyButton(text: translated, uiLang: uiLang)
                            }
                            Text(translated)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(Color.stText)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .stCard()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in
                run(img)
            }
            .ignoresSafeArea()
        }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    await MainActor.run {
                        self.run(img)
                    }
                }
            }
        }
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            STSectionTitle(text: L.t("拍照 / 选图翻译", "Photo translation", uiLang))
            Text(L.t("拍一张或从相册选一张带文字的照片，自动离线识别文字并翻译成\(Langs.name(targetLang, ui: uiLang))。",
                     "Take or pick a photo with text; it is recognized offline and translated into \(Langs.name(targetLang, ui: uiLang)).",
                     uiLang))
                .font(.system(size: 13))
                .foregroundColor(Color.stSub)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    showCamera = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.fill")
                        Text(L.t("拍照", "Camera", uiLang))
                    }
                }
                .buttonStyle(STPrimaryButtonStyle())

                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle")
                        Text(L.t("从相册选择", "Photo library", uiLang))
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color.stCyan)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.stCyan.opacity(0.10)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.stCyan.opacity(0.45), lineWidth: 1))
                }
            }
            Text(L.t("目标语言可在「设置」或「文本」页切换。", "Change the target language in Settings or the Text tab.", uiLang))
                .font(.system(size: 12))
                .foregroundColor(Color.stSub.opacity(0.85))
        }
        .stCard()
    }

    private func run(_ img: UIImage) {
        image = img
        original = ""
        translated = ""
        error = ""
        busy = true
        stage = L.t("正在识别文字…", "Recognizing text…", uiLang)
        Task {
            let lines = await OCRService.recognize(in: img)
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty {
                await MainActor.run {
                    busy = false
                    stage = ""
                    error = L.t("没有识别到文字，换一张更清晰的照片试试", "No text found — try a clearer photo.", uiLang)
                }
                return
            }
            await MainActor.run {
                original = text
                stage = L.t("正在翻译…", "Translating…", uiLang)
            }
            do {
                let out = try await LivePipeline.shared.translateOnce(text)
                let to = targetLang
                await MainActor.run {
                    translated = out
                    busy = false
                    stage = ""
                    HistoryStore.add(original: text, translated: out, from: "auto", to: to)
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    self.busy = false
                    self.stage = ""
                }
            }
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onImage(img)
            }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}
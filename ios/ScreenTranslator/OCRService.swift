import Foundation
import UIKit
import Vision

enum OCRService {
    /// 把图片烘焙方向并缩放到合适尺寸（OCR 没必要用原始大图）
    static func prepare(_ image: UIImage, maxSide: CGFloat = 1800) -> UIImage {
        let w = image.size.width
        let h = image.size.height
        guard w > 0, h > 0 else { return image }
        let scale = min(1.0, maxSide / max(w, h))
        let target = CGSize(width: floor(w * scale), height: floor(h * scale))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: target, format: fmt).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// 离线文字识别（Vision），返回从上到下的文本行
    static func recognize(in image: UIImage) async -> [String] {
        let prepared = prepare(image)
        return await withCheckedContinuation { (cont: CheckedContinuation<[String], Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: recognizeSync(prepared))
            }
        }
    }

    private static func recognizeSync(_ image: UIImage) -> [String] {
        guard let cg = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if #available(iOS 16.0, *) {
            request.revision = VNRecognizeTextRequestRevision3
            request.automaticallyDetectsLanguage = true
        }
        request.recognitionLanguages = ["zh-Hans", "en-US"]

        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        let observations = request.results ?? []
        let sorted = observations.sorted { a, b in
            let ay = a.boundingBox.midY
            let by = b.boundingBox.midY
            if abs(ay - by) > 0.012 {
                return ay > by
            }
            return a.boundingBox.minX < b.boundingBox.minX
        }
        var lines: [String] = []
        for obs in sorted {
            if let top = obs.topCandidates(1).first {
                let s = top.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { lines.append(s) }
            }
        }
        return lines
    }
}
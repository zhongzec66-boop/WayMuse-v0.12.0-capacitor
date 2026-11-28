import SwiftUI
import PhotosUI
import Vision

struct PhotoInput: UIViewControllerRepresentable {
    let receive: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(receive) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let receive: (UIImage?) -> Void
        init(_ receive: @escaping (UIImage?) -> Void) { self.receive = receive }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else { receive(nil); return }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                DispatchQueue.main.async { self.receive(object as? UIImage) }
            }
        }
    }
}

struct CompanionAvatar: View {
    let size: CGFloat
    @AppStorage("companionAvatar") private var data = Data()
    var body: some View {
        Group {
            if let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
            else { ZStack { Color(red: 0.012, green: 0.435, blue: 0.23); Text("●  ●").font(.system(size: size * 0.32, weight: .heavy)).foregroundStyle(.white) } }
        }.frame(width: size, height: size).clipShape(Circle()).accessibilityLabel("助理头像")
    }
    static func crop(_ image: UIImage) -> Data? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let side: CGFloat = 256
        let scale = side / min(image.size.width, image.size.height)
        let w = image.size.width * scale, h = image.size.height * scale
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side-w)/2, y: (side-h)/2, width: w, height: h))
        }.jpegData(compressionQuality: 0.85)
    }
}

enum ScheduleOCR {
    static func recognize(_ image: UIImage) async throws -> String {
        // Drawing normalizes EXIF orientation before Vision receives the pixels.
        let rendered = UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }
        guard let pixels = rendered.cgImage else { throw ChatFailure.invalidResponse }
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans","en-US"]
            try VNImageRequestHandler(cgImage: pixels).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }
}

/// 压到长边 1600、JPEG 0.75：服务端视觉按 token 计费，太大没必要。
enum ImagePress {
    static func jpeg(_ image: UIImage, maxEdge: CGFloat = 1600) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxEdge / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.75)
    }
}

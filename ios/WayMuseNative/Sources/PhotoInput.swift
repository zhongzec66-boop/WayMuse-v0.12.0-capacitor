import SwiftUI
import PhotosUI

/// 相册选图（PHPicker，不需要相册权限），并压到长边 1600 再发。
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
            guard let provider = results.first?.itemProvider else {
                receive(nil)
                return
            }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                DispatchQueue.main.async { self.receive(object as? UIImage) }
            }
        }
    }
}

enum ImagePress {
    /// 长边压到 1600、JPEG 0.75：服务端视觉按 token 计费，太大没必要。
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

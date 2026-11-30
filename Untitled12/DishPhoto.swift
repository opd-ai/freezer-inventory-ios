//
//  DishPhoto.swift
//  Untitled12
//
//  A dish's photo: picked from the library or taken with the camera, copied
//  into the app's own folder and shown wherever the dish is.
//

import SwiftUI
import UIKit
import ImageIO
import PhotosUI

// MARK: - Storage

/// Where a dish's photo lives on this device. One file per photo in the app's
/// own Application Support folder, written the moment it is picked, so it
/// survives restocks, takes and app updates — and goes when the dish goes.
enum DishPhotoStore {
    /// The longest edge a stored photo keeps, in pixels — plenty for the
    /// detail screen and much kinder to memory than the camera's original.
    static let maxStoredPixel: CGFloat = 1600

    private static let folderName = "DishPhotos"

    /// The photos' folder, made the first time it is needed.
    private static func directory() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = base.appendingPathComponent(folderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                return nil
            }
        }
        return folder
    }

    static func url(for fileName: String) -> URL? {
        guard !fileName.isEmpty, let directory = directory() else { return nil }
        return directory.appendingPathComponent(fileName)
    }

    /// Writes the image into the app's folder and returns the file name to
    /// keep on the dish.
    static func save(_ image: UIImage) -> String? {
        guard let directory = directory() else { return nil }
        guard let data = image.uprightJpeg(maxPixel: maxStoredPixel) else { return nil }

        let fileName = "\(UUID().uuidString).jpg"
        do {
            try data.write(to: directory.appendingPathComponent(fileName), options: .atomic)
        } catch {
            return nil
        }
        return fileName
    }

    /// Reads a stored photo back, downsampled on the way in so a list of rows
    /// never decodes a whole picture just to draw a thumbnail.
    static func image(named fileName: String?, maxPixel: CGFloat) -> UIImage? {
        guard let fileName, !fileName.isEmpty, let url = url(for: fileName),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixel)
        ]

        guard let downsampled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: downsampled)
    }

    static func delete(_ fileName: String?) {
        guard let fileName, !fileName.isEmpty, let url = url(for: fileName) else { return }
        DishPhotoCache.shared.clear()
        try? FileManager.default.removeItem(at: url)
    }
}

extension UIImage {
    /// Bakes the photo's orientation into its pixels and shrinks it to fit
    /// `maxPixel` on the longest edge, ready to be written as a JPEG.
    func uprightJpeg(maxPixel: CGFloat) -> Data? {
        let pixelWidth = size.width * scale
        let pixelHeight = size.height * scale
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }

        let longest = max(pixelWidth, pixelHeight)
        let ratio = longest > maxPixel ? maxPixel / longest : 1
        let target = CGSize(
            width: max(1, (pixelWidth * ratio).rounded()),
            height: max(1, (pixelHeight * ratio).rounded())
        )

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        let prepared = UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            draw(in: CGRect(origin: .zero, size: target))
        }
        return prepared.jpegData(compressionQuality: 0.85)
    }
}

// MARK: - Loading

/// Keeps recently drawn photos in memory, so scrolling the list and redrawing
/// the detail screen don't go back to disk every time.
final class DishPhotoCache {
    static let shared = DishPhotoCache()

    private let cache = NSCache<NSString, UIImage>()

    func image(for fileName: String, maxPixel: CGFloat) -> UIImage? {
        cache.object(forKey: Self.key(fileName, maxPixel))
    }

    func store(_ image: UIImage, for fileName: String, maxPixel: CGFloat) {
        cache.setObject(image, forKey: Self.key(fileName, maxPixel))
    }

    /// A photo removed from storage must not come back from memory under its
    /// old name, so the whole cache goes with it.
    func clear() {
        cache.removeAllObjects()
    }

    private static func key(_ fileName: String, _ maxPixel: CGFloat) -> NSString {
        "\(fileName)@\(Int(maxPixel))" as NSString
    }
}

/// Loads a photo for a view: memory cache first, then the app's folder.
enum DishPhotoLoader {
    static func image(named fileName: String?, maxPixel: CGFloat) -> UIImage? {
        guard let fileName, !fileName.isEmpty else { return nil }
        if let cached = DishPhotoCache.shared.image(for: fileName, maxPixel: maxPixel) {
            return cached
        }
        guard let loaded = DishPhotoStore.image(named: fileName, maxPixel: maxPixel) else { return nil }
        DishPhotoCache.shared.store(loaded, for: fileName, maxPixel: maxPixel)
        return loaded
    }
}

// MARK: - Thumbnail

/// The small rounded picture at the front of a dish's row.
struct DishPhotoThumbnail: View {
    let fileName: String?

    var size: CGFloat = 44

    var body: some View {
        Group {
            if let image = DishPhotoLoader.image(named: fileName, maxPixel: size * 3) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.teal.opacity(0.10)
                    Image(systemName: "fork.knife")
                        .font(.system(size: size * 0.34, weight: .light))
                        .foregroundStyle(.teal)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Camera

/// The system camera, so a meal can be photographed as it goes into the freezer.
struct DishCameraPicker: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void
    let onFinish: () -> Void

    static var isCameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: DishCameraPicker

        init(_ parent: DishCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage) {
                parent.onCapture(image)
            }
            parent.onFinish()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onFinish()
        }
    }
}

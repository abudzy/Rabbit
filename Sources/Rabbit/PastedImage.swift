import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Turns an image on the clipboard (or dropped on a terminal) into a file a terminal program can be given by path.
///
/// The image is decoded and written again as a plain PNG, so metadata it carried (camera, GPS
/// location, editing history) isn't copied. Files go in a folder only you can open
/// (`$TMPDIR/rabbit-pastes`, mode 700, files 600), and the folder is emptied when Rabbit starts
/// and when it quits: a screenshot can hold anything that was on the screen.
@MainActor
enum PastedImage {
    /// Bitmap types Rabbit pastes. PDF and other vector types are left alone: they're usually a
    /// rendering of text that's also on the clipboard as text.
    static let types: [NSPasteboard.PasteboardType] = [
        .png, .tiff,
        NSPasteboard.PasteboardType(UTType.jpeg.identifier),
        NSPasteboard.PasteboardType(UTType.heic.identifier),
        NSPasteboard.PasteboardType(UTType.gif.identifier),
        NSPasteboard.PasteboardType(UTType.webP.identifier),
        NSPasteboard.PasteboardType(UTType.bmp.identifier),
    ]

    /// Encoded images larger than this aren't pasted.
    static let maximumBytes = 64 * 1024 * 1024
    /// Nor images with more pixels than this (a small file can decode to gigabytes).
    static let maximumPixels = 100_000_000

    static var directory: URL {
        URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("rabbit-pastes", isDirectory: true)
    }

    static func isAvailable(on pasteboard: NSPasteboard) -> Bool {
        pasteboard.availableType(from: types) != nil
    }

    /// Saves the clipboard's image as a new PNG and returns its path, or nil if there's no
    /// image, it's too big, or it can't be written.
    static func save(from pasteboard: NSPasteboard) -> String? {
        guard let type = pasteboard.availableType(from: types),
              let data = pasteboard.data(forType: type),
              data.count <= maximumBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width.multipliedReportingOverflow(by: height).partialValue <= maximumPixels,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }

        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination), let folder = privateDirectory() else { return nil }

        let stamp = Self.stampFormatter.string(from: Date())
        let random = String(UInt32.random(in: 0...UInt32.max), radix: 16)
        let url = folder.appendingPathComponent("paste-\(stamp)-\(random).png")
        // O_EXCL | O_NOFOLLOW: never write through a link or over a file that's already there.
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: png as Data)
            try handle.close()
        } catch {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return url.path
    }

    /// Deletes every pasted image. Called at launch and at quit.
    static func removeAll() {
        var info = stat()
        // Only ever a real folder: a link in its place is removed, not followed.
        guard lstat(directory.path, &info) == 0 else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    /// The folder, created mode 700 if needed; nil unless it's a real folder owned by this user
    /// that only they can open.
    private static func privateDirectory() -> URL? {
        let url = directory
        if mkdir(url.path, 0o700) != 0 && errno != EEXIST { return nil }
        var info = stat()
        guard lstat(url.path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFDIR,
              info.st_uid == getuid(),
              (info.st_mode & 0o077) == 0
        else { return nil }
        return url
    }

    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}

import AppKit
import ImageIO
import OSLog
import PDFKit
import UniformTypeIdentifiers

// Reads the whole file with what macOS offers. Nothing it reads is logged; a failure logs only its domain and code.
nonisolated struct GivenFileReader: Sendable {
    // #108 measured up to 100 pages as no slower than today; a document without pages gets the characters those held.
    private static let pageLimit = 100
    private static let characterLimit = 200_000
    // A size limit of its own, checked before reading, so a huge text file is never read into memory.
    private static let textFileByteLimit = 1_000_000
    private static let pictureLongestSide = 2048
    private static let pictureQuality = 0.8

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")

    @concurrent
    func read(fileAt place: URL) async -> GivenFileReading {
        let name = place.lastPathComponent
        let kind = GivenFileKind(fileAt: place)
        guard FileManager.default.fileExists(atPath: place.path) else {
            return .cannotRead(name: name, kind: kind, problem: .notFound)
        }
        let content: Result<GivenFile.Content, GivenFileReading.Problem>
        switch kind {
        case .pdf: content = pdfPages(at: place)
        case .plainText, .markdown, .csv: content = plainText(at: place)
        case .rtf: content = attributedText(at: place, type: .rtf)
        case .word: content = attributedText(at: place, type: .officeOpenXML)
        case .png, .jpeg, .heic: content = picture(from: CGImageSourceCreateWithURL(place as CFURL, nil))
        case .pastedPicture, .other: content = .failure(.kind)
        }
        switch content {
        case .success(let content): return .read(GivenFile(name: name, kind: kind, content: content))
        case .failure(let problem): return .cannotRead(name: name, kind: kind, problem: problem)
        }
    }

    @concurrent
    func read(pastedPicture data: Data, named name: String) async -> GivenFileReading {
        switch picture(from: CGImageSourceCreateWithData(data as CFData, nil)) {
        case .success(let content): return .read(GivenFile(name: name, kind: .pastedPicture, content: content))
        case .failure(let problem): return .cannotRead(name: name, kind: .pastedPicture, problem: problem)
        }
    }

    // A pasted picture kept in its chat's folder is read by its content, whatever its file is named.
    @concurrent
    func read(keptPicture place: URL, named name: String) async -> GivenFileReading {
        guard FileManager.default.fileExists(atPath: place.path) else {
            return .cannotRead(name: name, kind: .pastedPicture, problem: .notFound)
        }
        switch picture(from: CGImageSourceCreateWithURL(place as CFURL, nil)) {
        case .success(let content): return .read(GivenFile(name: name, kind: .pastedPicture, content: content))
        case .failure(let problem): return .cannotRead(name: name, kind: .pastedPicture, problem: problem)
        }
    }

    private func pdfPages(at place: URL) -> Result<GivenFile.Content, GivenFileReading.Problem> {
        guard let document = PDFDocument(url: place), !document.isLocked else {
            logger.error("A given PDF could not be opened, or it is locked")
            return .failure(.cannotOpen)
        }
        guard document.pageCount <= Self.pageLimit else { return .failure(.tooManyPages) }
        let pages = (0..<document.pageCount).map { index in
            (document.page(at: index)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return checked(pages.joined(separator: "\n")).map { _ in .pages(pages) }
    }

    private func plainText(at place: URL) -> Result<GivenFile.Content, GivenFileReading.Problem> {
        do {
            let size = try place.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= Self.textFileByteLimit else { return .failure(.tooMuchText) }
            var encoding = String.Encoding.utf8
            let text = try (try? String(contentsOf: place, encoding: .utf8))
                ?? String(contentsOf: place, usedEncoding: &encoding)
            return checked(text).map(GivenFile.Content.text)
        } catch {
            logFailure(error)
            return .failure(.cannotOpen)
        }
    }

    private func attributedText(
        at place: URL,
        type: NSAttributedString.DocumentType
    ) -> Result<GivenFile.Content, GivenFileReading.Problem> {
        do {
            let text = try NSAttributedString(url: place, options: [.documentType: type], documentAttributes: nil)
            return checked(text.string).map(GivenFile.Content.text)
        } catch {
            logFailure(error)
            return .failure(.cannotOpen)
        }
    }

    private func checked(_ text: String) -> Result<String, GivenFileReading.Problem> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.noText) }
        guard trimmed.count <= Self.characterLimit else { return .failure(.tooMuchText) }
        return .success(trimmed)
    }

    // Every picture is made a JPEG of a bounded size, on white, so each brain takes it whatever it was.
    private func picture(from source: CGImageSource?) -> Result<GivenFile.Content, GivenFileReading.Problem> {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.pictureLongestSide
        ] as CFDictionary
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let flat = onWhite(image), let data = jpeg(flat) else {
            logger.error("A given picture could not be read")
            return .failure(.cannotOpen)
        }
        return .success(.pictureJPEG(data))
    }

    private func onWhite(_ image: CGImage) -> CGImage? {
        let bitmap = CGImageAlphaInfo.noneSkipLast.rawValue
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap
        ) else { return nil }
        let frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(frame)
        context.draw(image, in: frame)
        return context.makeImage()
    }

    private func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        let options = [kCGImageDestinationLossyCompressionQuality: Self.pictureQuality] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    private func logFailure(_ error: any Error) {
        let error = error as NSError
        let code = "\(error.domain) \(error.code)"
        logger.error("A given file could not be read: \(code, privacy: .public)")
    }
}

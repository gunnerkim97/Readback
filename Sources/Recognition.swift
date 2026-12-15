import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

// Decode and recognize one source at a time on an actor off the main queue.
// Releasing a PDF page before starting the next bounds working memory.
actor Recognition {
    func discover(_ selection: [URL]) throws -> Intake { try SafeFiles.collect(selection) }

    func read(_ source: ImportSource, capacity: Int, byteLimit: Int,
              progress: @Sendable (Int, Int) -> Void) throws -> [LibraryPage] {
        try Task.checkCancellation()
        guard capacity > 0 else { throw ReadIssue.limit }
        let bytes = try source.load()
        guard bytes.count <= SafeFiles.byteLimit else { throw ReadIssue.oversized }
        var result = [LibraryPage]()
        if source.pdf {
            guard let document = PDFDocument(data: bytes) else { throw ReadIssue.invalid }
            guard !document.isLocked, document.allowsCopying else { throw ReadIssue.locked }
            let count = document.pageCount
            guard count > 0 else { throw ReadIssue.invalid }
            guard count <= min(capacity, 20) else { throw ReadIssue.limit }
            var remaining = byteLimit
            for index in 0..<count {
                try Task.checkCancellation()
                progress(index + 1, count)
                let page = try autoreleasepool {
                    guard let page = document.page(at: index), let ref = page.pageRef else {
                        throw ReadIssue.invalid
                    }
                    let image = try Self.draw(ref)
                    return try Self.scan(image, source: source, number: index + 1, total: count)
                }
                remaining -= page.cost
                guard remaining >= 0 else { throw ReadIssue.limit }
                result.append(page)
            }
        } else {
            guard !bytes.starts(with: "%PDF-".utf8) else { throw ReadIssue.invalid }
            let page = try autoreleasepool {
                try Self.scan(Self.raster(bytes), source: source, number: 1, total: 1)
            }
            guard page.cost <= byteLimit else { throw ReadIssue.limit }
            result = [page]
        }
        try Task.checkCancellation()
        try source.verify()
        return result
    }

    private static func checkDimensions(_ width: Int, _ height: Int) throws {
        guard (1...16_384).contains(width), (1...16_384).contains(height),
              width * height <= 80_000_000 else { throw ReadIssue.oversized }
    }

    private static func raster(_ data: Data) throws -> CGImage {
        let decode = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, decode),
              let kind = CGImageSourceGetType(source),
              let type = UTType(kind as String),
              [UTType.png,.jpeg,.tiff,.heic,.heif,.webP,.gif,.bmp].contains(where:{ type.conforms(to:$0) }),
              CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, decode) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int else { throw ReadIssue.invalid }
        try checkDimensions(width, height)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(4096, max(width, height)),
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ReadIssue.oversized
        }
        return try scaled(image)
    }

    private static func canvas(_ width: Int, _ height: Int, background: CGFloat = 1) -> CGContext? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(gray: background, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context
    }

    // A pasted PNG can be light lettering on clear glass. Flattening that
    // onto white would erase it. Sample premultiplied pixels, weighting each
    // channel by coverage. Fully transparent pixels contribute nothing.
    private static func matte(_ image: CGImage) -> CGFloat {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) else { return 1 }
        let side = 64
        guard let sample = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                     bytesPerRow: 4 * side, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue |
                                                 CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = sample.data?.assumingMemoryBound(to: UInt8.self) else { return 1 }
        sample.setBlendMode(.copy)
        sample.interpolationQuality = .high
        sample.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        defer { withExtendedLifetime(sample) {} }
        var opacity = 0, luminance = 0
        for index in stride(from: 0, to: side * side * 4, by: 4) {
            luminance += Int(data[index]) * 54 + Int(data[index + 1]) * 183 + Int(data[index + 2]) * 19
            opacity += Int(data[index + 3])
        }
        return opacity < 250 * side * side && luminance > opacity * 144 ? 0 : 1
    }

    private static func scaled(_ image: CGImage) throws -> CGImage {
        try checkDimensions(image.width, image.height)
        let scale = min(1.0, 4096.0 / Double(max(image.width, image.height)))
        if scale == 1, [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) { return image }
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = canvas(width, height, background: matte(image)) else { throw ReadIssue.oversized }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let output = context.makeImage() else { throw ReadIssue.oversized }
        return output
    }

    private static func draw(_ ref: CGPDFPage) throws -> CGImage {
        let crop = ref.getBoxRect(.cropBox)
        guard crop.minX.isFinite, crop.minY.isFinite, (1...200_000).contains(crop.width),
              (1...200_000).contains(crop.height) else { throw ReadIssue.invalid }
        let rotate = ref.rotationAngle % 180 != 0
        let scale = 2700.0 / max(crop.width, crop.height)
        let frame = CGRect(x: 0, y: 0, width: rotate ? crop.height : crop.width,
                           height: rotate ? crop.width : crop.height)
        let width = max(1, Int((frame.width * scale).rounded()))
        let height = max(1, Int((frame.height * scale).rounded()))
        guard let ctx = canvas(width, height) else { throw ReadIssue.invalid }
        ctx.scaleBy(x: scale, y: scale)
        ctx.concatenate(ref.getDrawingTransform(.cropBox, rect: frame, rotate: 0, preserveAspectRatio: true))
        ctx.drawPDFPage(ref)
        guard let image = ctx.makeImage() else { throw ReadIssue.invalid }
        return image
    }

    private static func jpeg(_ image: CGImage, maxEdge: Int) throws -> Data {
        let ratio = min(1, Double(maxEdge) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * ratio).rounded()))
        let height = max(1, Int((Double(image.height) * ratio).rounded()))
        guard let ctx = canvas(width, height) else { throw ReadIssue.invalid }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        guard let scaled = ctx.makeImage(), let out = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil) else { throw ReadIssue.invalid }
        CGImageDestinationAddImage(out, scaled, [kCGImageDestinationLossyCompressionQuality: 0.87] as CFDictionary)
        guard CGImageDestinationFinalize(out) else { throw ReadIssue.invalid }
        return data as Data
    }

    private static func scan(_ image: CGImage, source: ImportSource, number: Int, total: Int) throws -> LibraryPage {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        let supported = try request.supportedRecognitionLanguages()
        request.recognitionLanguages = ["ko-KR", "en-US"].filter(supported.contains)
        guard !request.recognitionLanguages.isEmpty else { throw ReadIssue.invalid }
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()
        let observations = request.results ?? []
        guard observations.count <= 4096 else { throw ReadIssue.limit }
        var rows = [Observation]()
        for object in observations {
            guard let best = object.topCandidates(1).first else { continue }
            let value = best.string.trimmingCharacters(in: .whitespacesAndNewlines)
            let box = object.boundingBox
            let normalized = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
                .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !normalized.isEmpty, !value.isEmpty else { continue }
            rows.append(Observation(value, normalized, best.confidence))
        }
        rows.sort {
            let a = $0.bounds, b = $1.bounds
            return a.midY == b.midY ? a.minX < b.minX : a.midY < b.midY
        }
        var start = 0
        while start < rows.count {
            let box = rows[start].bounds
            var end = start + 1
            while end < rows.count, abs(rows[end].bounds.midY - box.midY) < 0.45 * box.height { end += 1 }
            rows[start..<end].sort { $0.bounds.minX < $1.bounds.minX }
            start = end
        }
        return try LibraryPage(source: source, number: number, total: total, lines: rows,
                               preview: jpeg(image, maxEdge: 1440), thumbnail: jpeg(image, maxEdge: 168))
    }
}

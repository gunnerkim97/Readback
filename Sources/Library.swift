import Foundation
import Darwin
import UniformTypeIdentifiers

enum ReadIssue: String, Error, Hashable, Sendable {
    case excluded, oversized, unavailable, invalid, noText, locked, changed, limit
    func label(_ ko: Bool) -> String {
        switch self {
        case .excluded: return ko ? "숨김, 링크 또는 지원하지 않는 항목" : "Hidden, linked or unsupported"
        case .oversized: return ko ? "파일 또는 이미지 크기 초과" : "File or image too large"
        case .unavailable: return ko ? "로컬에서 읽을 수 없음" : "Unavailable locally"
        case .invalid: return ko ? "열거나 인식할 수 없음" : "Could not decode or recognize"
        case .noText: return ko ? "읽을 수 있는 글자 없음" : "No readable text"
        case .locked: return ko ? "잠금 또는 복사 제한" : "Locked or copy-restricted"
        case .changed: return ko ? "처리 중 원본 변경됨" : "Changed during indexing"
        case .limit: return ko ? "색인 한도에 도달함" : "Index limit reached"
        }
    }
}

struct FileStamp: Equatable, Sendable {
    let device: dev_t
    let inode: ino_t
    let size: Int64
    let modified: Int
    let fraction: Int
    let changed: Int
    let revision: Int
    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
        size = info.st_size
        modified = info.st_mtimespec.tv_sec
        fraction = info.st_mtimespec.tv_nsec
        changed = info.st_ctimespec.tv_sec
        revision = info.st_ctimespec.tv_nsec
    }
}

struct ImportSource: Sendable {
    let name: String
    let url: URL?
    let stamp: FileStamp?
    let sample: Data?
    var pdf: Bool { name.lowercased().hasSuffix(".pdf") }
    var bytes: Int { sample?.count ?? Int(stamp?.size ?? 0) }

    static func demo(_ name: String, _ data: Data) -> Self {
        Self(name: name, url: nil, stamp: nil, sample: data)
    }

    func verify() throws {
        guard let url else { return }
        let fd = try SafeFiles.open(url, directory: false)
        defer { close(fd) }
        var status = stat()
        guard fstat(fd, &status) == 0, FileStamp(status) == stamp else { throw ReadIssue.changed }
    }

    // Check the descriptor before and after reading and never follow a path
    // substitution to a symlink. The same bytes feed both Vision and the preview.
    func load() throws -> Data {
        if let sample { return sample }
        guard let url, let stamp else { throw ReadIssue.unavailable }
        let fd = try SafeFiles.open(url, directory: false)
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var status = stat()
        guard fstat(fd, &status) == 0, FileStamp(status) == stamp else { throw ReadIssue.changed }
        guard bytes > 0, bytes <= SafeFiles.byteLimit else { throw ReadIssue.oversized }
        var result = Data()
        result.reserveCapacity(bytes)
        while result.count < bytes {
            try Task.checkCancellation()
            guard let block = try handle.read(upToCount: min(1 << 20, bytes - result.count)), !block.isEmpty
            else { throw ReadIssue.changed }
            result.append(block)
        }
        guard fstat(fd, &status) == 0, FileStamp(status) == stamp else { throw ReadIssue.changed }
        return result
    }
}

struct Intake: Sendable {
    var files: [ImportSource] = []
    var issues: [ReadIssue: Int] = [:]
    var stopped = false
    mutating func skipped(_ reason: ReadIssue) { issues[reason, default: 0] += 1 }
}

enum SafeFiles {
    static let byteLimit = 32 * 1_048_576
    static let fileLimit = 300
    static let pageLimit = 400
    static let totalLimit = 512 * 1_048_576
    static let memoryLimit = 96 * 1_048_576
    static let extensions: Set<String> = ["png","jpg","jpeg","tiff","tif","heic","heif","webp","gif","bmp","pdf"]

    private static func info(_ url: URL) throws -> stat {
        let path = url.path
        guard url.isFileURL, (url.host ?? "").isEmpty, path.hasPrefix("/"), path != "/",
              !path.contains("\0"), !url.pathComponents.contains(".."),
              !url.lastPathComponent.hasPrefix(".") else { throw ReadIssue.excluded }
        var raw = stat()
        guard lstat(path, &raw) == 0 else { throw ReadIssue.unavailable }
        guard raw.st_flags & UInt32(SF_DATALESS) == 0 else { throw ReadIssue.unavailable }
        guard raw.st_flags & UInt32(UF_HIDDEN) == 0, raw.st_mode & S_IFMT != S_IFLNK else {
            throw ReadIssue.excluded
        }
        return raw
    }

    static func open(_ url: URL, directory: Bool) throws -> Int32 {
        let initial = try info(url)
        let kind = directory ? S_IFDIR : S_IFREG
        guard initial.st_mode & S_IFMT == kind else { throw ReadIssue.excluded }
        let fd = Darwin.open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW_ANY | O_NONBLOCK | (directory ? O_DIRECTORY : 0))
        guard fd >= 0 else { throw ReadIssue.unavailable }
        var status = stat(), volume = statfs()
        guard fstat(fd, &status) == 0, status.st_mode & S_IFMT == kind,
              status.st_dev == initial.st_dev, status.st_ino == initial.st_ino,
              status.st_flags & UInt32(SF_DATALESS | UF_HIDDEN) == 0,
              fstatfs(fd, &volume) == 0, volume.f_flags & UInt32(MNT_LOCAL) != 0 else {
            close(fd)
            throw ReadIssue.unavailable
        }
        return fd
    }

    // Enumerate through held directory descriptors. Limit both visible inputs
    // and traversal work, including unsupported and hidden names.
    static func collect(_ roots: [URL]) throws -> Intake {
        var output = Intake()
        var visited = Set<String>()
        var count = 0, allowed = totalLimit
        func take(_ url: URL, _ depth: Int) throws {
            try Task.checkCancellation()
            guard !output.stopped else { return }
            count += 1
            guard count <= 25_000, output.files.count < fileLimit else {
                output.stopped = true
                return
            }
            guard depth <= 12 else { output.skipped(.limit); return }
            do {
                let status = try info(url)
                let directory = status.st_mode & S_IFMT == S_IFDIR
                guard directory || extensions.contains(url.pathExtension.lowercased()) else {
                    throw ReadIssue.excluded
                }
                let key = "\(status.st_dev)-\(status.st_ino)"
                guard visited.insert(key).inserted else { return }
                guard !["app","bundle","framework","photoslibrary","photolibrary","xcodeproj","rtfd","pkg"]
                    .contains(url.pathExtension.lowercased()) else { throw ReadIssue.excluded }
                let values = try url.resourceValues(forKeys: [.isPackageKey, .isAliasFileKey, .isHiddenKey,
                                                              .volumeIsLocalKey, .ubiquitousItemDownloadingStatusKey])
                guard values.isHidden != true, values.isAliasFile != true,
                      !(directory && values.isPackage == true) else { throw ReadIssue.excluded }
                guard values.volumeIsLocal != false, values.ubiquitousItemDownloadingStatus != .notDownloaded
                else { throw ReadIssue.unavailable }
                if directory {
                    let fd = try open(url, directory: true)
                    guard let directoryStream = fdopendir(fd) else {
                        close(fd)
                        throw ReadIssue.unavailable
                    }
                    defer { closedir(directoryStream) }
                    while !output.stopped, let entry = readdir(directoryStream) {
                        let name = withUnsafePointer(to: &entry.pointee.d_name) {
                            $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen)+1) {
                                String(validatingUTF8: $0)
                            }
                        }
                        guard let name, name != ".", name != ".." else { continue }
                        try take(url.appendingPathComponent(name, isDirectory: false), depth + 1)
                    }
                } else {
                    guard status.st_mode & S_IFMT == S_IFREG else { throw ReadIssue.excluded }
                    guard status.st_size > 0, status.st_size <= byteLimit else { throw ReadIssue.oversized }
                    guard status.st_size <= allowed else { throw ReadIssue.limit }
                    // Reject aliases of a parent directory before counting the
                    // item against the batch. Verify again when it is read.
                    let fd = try open(url, directory: false)
                    close(fd)
                    allowed -= Int(status.st_size)
                    output.files.append(ImportSource(name: url.lastPathComponent, url: url, stamp: FileStamp(status), sample: nil))
                }
            } catch let issue as ReadIssue { output.skipped(issue) }
            catch is CancellationError { throw CancellationError() }
            catch { output.skipped(.unavailable) }
        }
        guard roots.count <= fileLimit else { throw ReadIssue.limit }
        for url in roots where !output.stopped { try take(url, 0) }
        output.files.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return output
    }
}

struct Observation: Sendable {
    let text: String
    let bounds: CGRect
    let confidence: Float
    let folded: String
    init(_ text: String, _ bounds: CGRect, _ confidence: Float) {
        self.text = text
        self.bounds = bounds
        self.confidence = confidence
        folded = Lookup.fold(text)
    }
}

struct LibraryPage: Identifiable, Sendable {
    let id = UUID()
    let name: String
    let url: URL?
    let stamp: FileStamp?
    let number: Int
    let total: Int
    let lines: [Observation]
    let preview: Data
    let thumbnail: Data
    let text: String
    let folded: String
    let filename: String
    var pdf: Bool { name.lowercased().hasSuffix(".pdf") }
    var cost: Int { preview.count + thumbnail.count + text.utf8.count * 6 + lines.count * 144 }
    var locator: String { pdf ? "\(name)  [\(number)/\(total)]" : name }

    init(source: ImportSource, number: Int, total: Int, lines: [Observation], preview: Data, thumbnail: Data) {
        name = source.name
        url = source.url
        stamp = source.stamp
        self.number = number
        self.total = total
        self.lines = lines
        self.preview = preview
        self.thumbnail = thumbnail
        text = lines.map(\.text).joined(separator: "\n")
        folded = lines.map(\.folded).joined(separator: "\n")
        filename = Lookup.fold(name)
    }

    func verify() throws {
        try ImportSource(name: name, url: url, stamp: stamp, sample: nil).verify()
    }
}

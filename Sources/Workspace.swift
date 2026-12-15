import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class Workspace: ObservableObject {
    let isolated: Bool
    @Published var korean: Bool
    @Published var query = "" {
        didSet { if oldValue != query { refresh(reset: true) } }
    }
    @Published var filter = SourceFilter.all {
        didSet { if oldValue != filter { refresh(reset: true) } }
    }
    @Published private(set) var pages: [LibraryPage] = []
    @Published private(set) var matches: [Match] = []
    @Published private(set) var active: UUID?
    @Published private(set) var line = 0
    @Published private(set) var loading = false
    @Published private(set) var searching = false
    @Published private(set) var processed = 0
    @Published private(set) var planned = 0
    @Published private(set) var reading = ""
    @Published private(set) var issues: [ReadIssue:Int] = [:]
    @Published var notice = ""
    @Published var over = false
    @Published var showText = false
    @Published var magnified = false
    @Published var searchTicket = UUID()
    @Published var askClear = false
    private(set) var testCopy: String?
    var menuChanged: (() -> Void)?
    private let engine = Recognition()
    private var job: Task<Void,Never>?
    private var lookup: Task<Void,Never>?
    private var token = UUID()
    private var revision = UUID()
    private var appliedQuery = ""
    private var appliedFilter = SourceFilter.all
    @Published private(set) var stale = Set<URL>()

    init(isolated: Bool = false) {
        self.isolated = isolated
        korean = !isolated && Locale.preferredLanguages.first?.hasPrefix("ko") == true
    }

    func t(_ en: String, _ ko: String) -> String { korean ? ko : en }
    var current: Match? { matches.first { $0.id == active } }
    var isDemo: Bool { pages.first.map { $0.url == nil } ?? false }
    var files: Int { Set(pages.map { $0.url?.path ?? $0.name }).count }
    var problemCount: Int { issues.values.reduce(0,+) }
    var canCopy: Bool { current.map { $0.page.lines.indices.contains(line) } ?? false }
    var canExport: Bool { !matches.isEmpty && !loading && !searching }
    func resultsText(matchingLinesOnly: Bool = false) -> String {
        let sections = matches.compactMap { match -> String? in
            let page = match.page
            if matchingLinesOnly && match.rows.isEmpty { return nil }
            let text = matchingLinesOnly ? match.rows.map { page.lines[$0].text }.joined(separator:"\n") : page.text
            return "## " + page.locator + "\n\n" + text
        }
        return sections.isEmpty ? "" : sections.joined(separator:"\n\n") + "\n"
    }
    var access: String {
        t("Text recognition runs on this Mac. The index closes with this window.",
          "이 Mac에서만 처리하며 창을 닫으면 색인이 사라집니다.")
    }

    func language() {
        korean.toggle()
        notice = ""
        menuChanged?()
    }
    func choose() {
        guard !isolated, !loading else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.resolvesAliases = false
        panel.allowedContentTypes = [.image, .pdf, .folder]
        panel.prompt = t("Index selection","선택 항목 색인")
        panel.message = t("Read images and PDFs in these files and subfolders. Up to 300 local files. The index stays in memory.",
                          "선택한 파일과 하위 폴더에서 이미지와 PDF를 읽습니다. 로컬 파일 최대 300개를 메모리에서만 처리합니다.")
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func select(_ match: Match, index: Int? = nil) {
        if active != match.id { magnified = false }
        active = match.id
        line = index ?? match.selected
        notice = ""
    }

    func step(_ direction: Int) {
        guard let index = matches.firstIndex(where: { $0.id == active }) else { return }
        select(matches[(index + matches.count + direction) % matches.count])
    }

    func moveLine(_ direction: Int) {
        guard let match = current else { return }
        let targets = match.rows.isEmpty ? Array(match.page.lines.indices) : match.rows
        guard !targets.isEmpty else { return }
        let currentIndex = targets.firstIndex(of: line) ?? (direction == 1 ? -1 : 0)
        select(match, index: targets[(currentIndex + direction + targets.count) % targets.count])
    }

    func refresh(reset: Bool) {
        lookup?.cancel()
        revision = UUID()
        let expected = revision
        let data = pages, query = self.query, filter = self.filter
        let reselect = reset || appliedQuery != query || appliedFilter != filter
        if data.isEmpty {
            searching = false
            matches = []
            active = nil
            return
        }
        if reset { notice = "" }
        searching = true
        let search = Task.detached(priority: .userInitiated) {
            if reset && data.count > 30 { try await Task.sleep(nanoseconds: 50_000_000) }
            return try Lookup(query).search(data, filter: filter)
        }
        lookup = Task { [weak self] in
            let items = await withTaskCancellationHandler {
                try? await search.value
            } onCancel: { search.cancel() }
            guard let self, self.revision == expected, let items else { return }
            self.searching = false
            self.matches = items
            self.appliedQuery = query
            self.appliedFilter = filter
            if reselect || self.current == nil {
                if let first = items.first { self.select(first) }
                else { self.active = nil; self.line = 0 }
            }
            self.lookup = nil
        }
    }

    func clear() {
        stop()
        lookup?.cancel()
        lookup = nil
        revision = UUID()
        pages = []
        stale.removeAll()
        appliedQuery = ""
        appliedFilter = .all
        matches = []
        query = ""
        filter = .all
        notice = ""
        issues = [:]
        active = nil
        searching = false
        magnified = false
        showText = false
        testCopy = nil
        reading = ""
        processed = 0
        planned = 0
    }

    func stop() {
        token = UUID()
        job?.cancel()
        job = nil
        reading = ""
        if loading {
            loading = false
            notice = t("Stopped. Completed files are still available.", "중지했습니다. 완료된 파일은 계속 볼 수 있습니다.")
        }
    }

    func sample() {
        guard !loading, pages.isEmpty else { return }
        do {
            query = "Orbit"
            begin([], demo: try Examples.make())
        } catch { notice = t("Could not create the example.", "예제를 만들 수 없습니다.") }
    }

    func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard !loading else {
            notice = t("Wait for indexing to finish, or stop it before adding more files.", "색인이 끝날 때까지 기다리거나 중지한 다음 추가하세요.")
            return
        }
        guard urls.count <= SafeFiles.fileLimit else {
            notice = t("Select up to 300 items at once.", "한 번에 최대 300개까지 선택하세요.")
            return
        }
        if isDemo { clear() }
        begin(urls, demo: nil)
    }

    private func begin(_ urls: [URL], demo: [ImportSource]?) {
        let id = UUID()
        token = id
        processed = 0
        planned = 0
        issues = [:]
        notice = ""
        loading = true
        reading = t("Finding local images and PDFs…","로컬 이미지와 PDF 찾는 중…")
        job = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.token == id {
                    self.loading = false
                    self.reading = ""
                    self.job = nil
                }
            }
            do {
                let intake: Intake
                if let demo { intake = Intake(files: demo) }
                else { intake = try await self.engine.discover(urls) }
                guard self.token == id else { return }
                self.issues = intake.issues
                if intake.stopped { self.issues[.limit, default: 0] += 1 }
                self.planned = intake.files.count
                var updated = 0
                for source in intake.files {
                    try Task.checkCancellation()
                    guard self.token == id else { return }
                    self.reading = source.name
                    let previous = self.pages.filter { source.url != nil && $0.url == source.url }
                    if previous.first?.stamp != nil && previous.first?.stamp == source.stamp {
                        self.processed += 1
                        continue
                    }
                    guard !previous.isEmpty || self.files < SafeFiles.fileLimit else {
                        self.issues[.limit, default: 0] += 1
                        break
                    }
                    let retained = self.pages.filter { source.url == nil || $0.url != source.url }
                    let cost = retained.reduce(0) { $0 + $1.cost }
                    let step = self.processed
                    do {
                        let batch = try await self.engine.read(source, capacity: SafeFiles.pageLimit - retained.count,
                                                              byteLimit: SafeFiles.memoryLimit - cost) { [weak self] p, total in
                            guard total > 1 else { return }
                            Task { @MainActor in
                                guard let self, self.loading, self.token == id, self.processed == step else { return }
                                self.reading = "\(source.name)  (\(p)/\(total))"
                            }
                        }
                        guard self.token == id else { return }
                        if batch.allSatisfy({ $0.lines.isEmpty }) { self.issues[.noText, default: 0] += 1 }
                        if let url = source.url { self.stale.remove(url) }
                        self.pages = retained + batch
                        updated += 1
                        self.refresh(reset: false)
                    } catch is CancellationError { return }
                    catch {
                        guard self.token == id else { return }
                        if !previous.isEmpty, let url = source.url { self.stale.insert(url) }
                        self.issues[error as? ReadIssue ?? .invalid, default: 0] += 1
                    }
                    self.processed += 1
                }
                guard self.token == id else { return }
                if intake.files.isEmpty {
                    self.notice = self.t("No supported local files found.", "지원하는 로컬 파일이 없습니다.")
                } else if updated == 0 && self.issues.isEmpty {
                    self.notice = self.t("These files are already indexed.", "이미 색인한 파일입니다.")
                }
            } catch {
                guard self.token == id else { return }
                self.notice = self.t("Could not read that selection.", "선택한 항목을 읽지 못했습니다.")
            }
        }
    }

    func copy(page: Bool = false) {
        guard let match = current, !searching, canCopy else { return }
        let value = page ? match.page.text : match.page.lines[line].text
        if isolated {
            testCopy = value
        } else {
            let board = NSPasteboard.general
            board.clearContents()
            guard board.setString(value, forType: .string) else {
                notice = t("Could not copy the text.", "복사할 수 없습니다.")
                return
            }
        }
        notice = page ? t("Page text copied", "페이지 텍스트 복사 완료") : t("Line copied", "한 줄 복사 완료")
    }

    func reveal() {
        guard !isolated, let page = current?.page, let url = page.url else { return }
        do {
            try page.verify()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            stale.insert(url)
            notice = t("The original moved or changed. Add it again to refresh.", "원본이 바뀌었습니다. 파일을 다시 추가하세요.")
        }
    }

    func export() {
        guard !isolated, canExport else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Readback.txt"
        panel.message = t("This unencrypted text file includes filenames and all recognized text on every matching page, including lines outside your search. Choose a new filename.",
                          "암호화되지 않은 텍스트 파일에 검색 결과의 파일 이름과 일치한 페이지의 전체 텍스트가 저장됩니다. 새 파일 이름을 선택하세요.")
        if matches.contains(where: { $0.page.url.map(stale.contains) ?? false }) {
            panel.message = t("Some originals changed. This unencrypted file includes the older snapshots, filenames and all text on matching pages. Choose a new filename.",
                              "변경되기 전의 내용이 포함됩니다. 일치한 페이지의 전체 텍스트와 파일 이름이 암호화 없이 저장됩니다. 새 파일 이름을 선택하세요.")
        }
        let limit = NSButton(checkboxWithTitle:t("Only matching lines, excluding filename-only hits",
                                                "일치한 줄만 저장 (파일 이름만 일치한 결과 제외)"),target:nil,action:nil)
        if matches.contains(where:{ !$0.rows.isEmpty }) {
            limit.state = .on
            limit.sizeToFit()
            panel.accessoryView = limit
            let older = matches.contains { $0.page.url.map(stale.contains) ?? false }
            panel.message = t("This unencrypted file includes filenames and matching lines. Deselect the option to include all text on matching pages. Choose a new filename.",
                              "파일 이름과 일치한 줄이 암호화 없이 저장됩니다. 선택을 해제하면 해당 페이지의 전체 텍스트가 포함됩니다. 새 파일 이름을 선택하세요.")
            if older { panel.message += t(" Includes earlier copies.", " 변경 전 내용이 포함됩니다.") }
        } else { limit.state = .off }
        let expected = revision
        if panel.runModal() == .OK, let url = panel.url {
            guard expected == revision && canExport else {
                notice = t("Results changed. Try exporting again.", "결과가 바뀌었습니다. 다시 내보내세요.")
                return
            }
            let text = resultsText(matchingLinesOnly:limit.state == .on)
            do {
                try Data(text.utf8).write(to:url, options:.withoutOverwriting)
                notice = t("Text file saved", "텍스트 저장 완료")
            } catch {
                notice = t("Could not write a new file. Try a different name.", "새 파일을 저장하지 못했습니다. 다른 이름으로 시도하세요.")
            }
        }
    }
}

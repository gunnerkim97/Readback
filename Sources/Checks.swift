import AppKit
import SwiftUI

/// Exercises the production view, real Vision results and synthetic local files.
@MainActor enum ReadbackChecks {
    private final class OffscreenWindow: NSWindow {
        override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?) -> NSRect { frameRect }
    }

    // Stress the actual in-memory search without doing 400 Vision requests.
    // Keep this separate from the six real OCR pages and state which is which.
    private static func stress() async throws -> Bool {
        try await Task.detached(priority:.utility) {
            let rows = (0..<40).map { i in
                Observation("Gallery no. \(i) invites you to the 전시 관람 at the Café.", CGRect(x:0,y:0,width:1,height:1), 1)
            }
            let pages = (1...400).map { n in
                LibraryPage(source:.demo("Gallery \(n).jpg",Data()),number:1,total:1,
                            lines:rows,preview:Data(),thumbnail:Data())
            }
            let begin = Date()
            let all = try Lookup("전시 CAFE").search(pages,filter:.images)
            let elapsed = Int(-begin.timeIntervalSinceNow * 1000)
            print("400 synthetic text pages, 16,000 lines, two-term search \(elapsed) ms")
            guard all.count == 400, all.first?.rows.count == 40, all.last?.page.name == "Gallery 400.jpg" else { return false }
            guard try Lookup("“전시 Café”").search(pages,filter:.all).isEmpty else { return false }
            guard try Lookup("\"전시 관람\"").search(pages,filter:.all).count == 400 else { return false }
            guard try Lookup("400.jpg").search(pages,filter:.all).count == 1 else { return false }
            guard try Lookup("ＣＡＦＥ").search(pages,filter:.pdf).isEmpty else { return false }
            guard try Lookup(String(repeating:"z",count:1100)).search(pages,filter:.all).isEmpty else { return false }
            guard try Lookup("“”").search(pages,filter:.all).isEmpty else { return false }
            return Lookup.fold("ＣＡＦＥ") == Lookup.fold("Café")
        }.value
    }

    static func run(_ folder:URL) async throws {
        func check(_ ok:Bool,_ name:String) throws {
            if !ok { throw NSError(domain:"Readback.Checks",code:1,userInfo:[NSLocalizedDescriptionKey:name]) }
        }
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let m = Workspace(isolated:true)
        let frame = NSRect(x:-20000,y:-20000,width:1140,height:760)
        let window = OffscreenWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.appearance = NSAppearance(named:.aqua)
        let host = ReadbackHost(rootView:ReadbackView(m:m))
        host.frame = NSRect(origin:.zero,size:frame.size)
        window.contentView = host
        window.setContentSize(frame.size)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        func snap(_ file:String) async throws {
            try await Task.sleep(nanoseconds:280_000_000)
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let bounds = host.bounds
            try check(bounds.size == window.frame.size, "Unexpected view bounds")
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in:bounds) else {
                try check(false,"Missing bitmap")
                return
            }
            host.cacheDisplay(in:bounds,to:bitmap)
            guard let data = bitmap.representation(using:.png,properties:[:]),data.count > 8000 else {
                try check(false,"Empty snapshot")
                return
            }
            try data.write(to:folder.appendingPathComponent(file + ".png"),options:.atomic)
        }
        func idle() async throws {
            let deadline = Date().addingTimeInterval(90)
            while (m.loading || m.searching) && Date() < deadline { try await Task.sleep(nanoseconds:25_000_000) }
            try check(!m.loading && !m.searching,"Timed out")
        }
        try await snap("empty")
        m.sample()
        try await idle()
        try await snap("preview")
        try check(m.pages.count == 6 && m.files == 5 && m.issues.isEmpty,"Synthetic image and PDF indexing")
        try check(m.matches.count >= 4 && m.current?.rows.count == 2,"Bilingual Vision rank")
        let excerpt = m.resultsText(matchingLinesOnly:true)
        try check(excerpt.lowercased().contains("orbit") && !excerpt.lowercased().contains("saturday"),"Matching-only export")
        try check(m.current?.contains(m.line) == true && m.current?.contains(-1) == false,"Matching line membership")
        m.copy()
        try check(m.testCopy?.lowercased().contains("orbit") == true,"Line copy")
        let row = m.line, active = m.active
        m.moveLine(1)
        try check(m.line != row,"Next match")
        m.step(-1)
        try check(m.active != active,"Result wrap")
        m.step(1)
        try check(m.active == active,"Previous result")
        window.appearance = NSAppearance(named:.darkAqua)
        try await snap("dark")
        window.appearance = NSAppearance(named:.aqua)
        window.setContentSize(NSSize(width:820,height:585))
        try await snap("compact")
        m.magnified = true
        m.moveLine(1)
        try await snap("zoom")
        m.magnified = false
        m.language()
        m.query = "전시"
        try await idle()
        try check(!m.matches.isEmpty,"Korean search")
        try await snap("ko")
        window.setContentSize(frame.size)
        m.filter = .pdf
        m.query = ""
        try await idle()
        try check(m.matches.count == 2 && m.resultsText().contains("Visitor guide.pdf"),"Export selection")
        m.showText = true
        try await snap("text")
        m.copy(page:true)
        try check(m.testCopy == m.current?.page.text,"Copy full page")
        m.query = "Orbit"
        m.query = "관람"
        m.query = "99999x-not-a-hit"
        try await idle()
        try check(m.matches.isEmpty && !m.canCopy && !m.canExport,"No matches")
        m.clear()
        try check(m.pages.isEmpty && m.matches.isEmpty && m.testCopy == nil,"Clear")
        let fm = FileManager.default
        let temp = folder.resolvingSymlinksInPath().appendingPathComponent("Intake-" + UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:temp) }
        let nested = temp.appendingPathComponent("Nested",isDirectory:true)
        try fm.createDirectory(at:nested,withIntermediateDirectories:true)
        let file = nested.appendingPathComponent("test.png")
        let bytes = try Examples.make()[0].load()
        try bytes.write(to:file)
        try bytes.write(to:temp.appendingPathComponent(".hidden.png"))
        try fm.createSymbolicLink(at:temp.appendingPathComponent("link.png"),withDestinationURL:file)
        try fm.createSymbolicLink(at:temp.appendingPathComponent("loop"),withDestinationURL:temp)
        m.add([temp])
        try await idle()
        try check(m.pages.count == 1 && m.pages.first?.name == "test.png","Hidden files and symlink exclusion \(m.issues)")
        try m.pages[0].verify()
        m.query = "ORBIT"
        try await idle()
        try check(m.matches.count == 1 && !m.current!.rows.isEmpty, "File-backed Vision result")
        let previousID = m.active
        m.add([file,temp,file])
        try await idle()
        try check(m.pages.count == 1 && m.active == previousID,"Re-add unchanged source")
        try await snap("folder")
        try Data("changed".utf8).write(to:file)
        var stale = false
        do { try m.pages[0].verify() } catch { stale = true }
        try check(stale,"Stale file detection")
        m.add([file])
        try await idle()
        try check(!m.issues.isEmpty && m.pages.count == 1,"Invalid replacement preserves snapshot")
        try check(m.stale.contains(file),"Warn when earlier snapshot is retained")
        m.clear()
        m.add([temp])
        m.stop()
        try await Task.sleep(nanoseconds:200_000_000)
        try check(!m.loading && m.pages.isEmpty,"Cancelled import")
        let oversized = temp.appendingPathComponent("Large.jpg")
        try Data([1]).write(to:oversized)
        let handle = try FileHandle(forWritingTo:oversized)
        try handle.truncate(atOffset:UInt64(SafeFiles.byteLimit+1))
        try handle.close()
        let junk = temp.appendingPathComponent("dummy.app",isDirectory:true)
        try fm.createDirectory(at:junk,withIntermediateDirectories:false)
        try bytes.write(to:junk.appendingPathComponent("not-visible.png"))
        let excluded = try SafeFiles.collect([junk,oversized,temp.appendingPathComponent("loop/Nested/test.png")])
        try check(excluded.files.isEmpty && excluded.issues[.oversized] == 1,"Package, oversized and symlink rejection")
        let many = temp.appendingPathComponent("Many",isDirectory:true)
        try fm.createDirectory(at:many,withIntermediateDirectories:false)
        for n in 0...300 {
            try Data([1]).write(to:many.appendingPathComponent("item-\(n).jpg"))
        }
        let bounded = try SafeFiles.collect([many])
        try check(bounded.files.count == 300 && bounded.stopped,"Folder discovery budget")
        m.add(Array(repeating:file,count:301))
        try check(!m.loading && m.pages.isEmpty,"Oversized selection")
        try check(try await stress(),"400-page mixed-script and exact phrase checks")
        print("PASS Readback Vision EN/KO, 4 images + 2 PDF pages, search, copy, export scope, cancellation, nested folder safety, 8 previews")
    }
}

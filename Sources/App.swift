import AppKit
import SwiftUI

@main @MainActor
struct ReadbackApplication {
    static func main() {
        let app = NSApplication.shared
        let args = CommandLine.arguments
        if args.contains("--self-test") {
            guard args.count >= 3, args[1] == "--self-test" else { exit(2) }
            app.setActivationPolicy(.prohibited)
            Task { @MainActor in
                do {
                    try await ReadbackChecks.run(URL(fileURLWithPath:args[2],isDirectory:true))
                    exit(0)
                } catch {
                    print("FAIL \(error.localizedDescription)")
                    exit(1)
                }
            }
            app.run()
            return
        }
        let delegate = Delegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class ReadbackHost: NSHostingView<ReadbackView> {
    override func draggingEntered(_ sender:NSDraggingInfo) -> NSDragOperation {
        let m = rootView.m
        guard !m.loading, sender.draggingPasteboard.types?.contains(.fileURL) == true else { return [] }
        m.over = true
        return .copy
    }
    override func draggingUpdated(_ sender:NSDraggingInfo) -> NSDragOperation { rootView.m.over ? .copy : [] }
    override func draggingExited(_ sender:NSDraggingInfo?) { rootView.m.over = false }
    override func prepareForDragOperation(_ sender:NSDraggingInfo) -> Bool {
        rootView.m.over && !rootView.m.loading
    }
    override func performDragOperation(_ sender:NSDraggingInfo) -> Bool {
        let m = rootView.m
        m.over = false
        do {
            m.add(try SystemFileService.files(on:sender.draggingPasteboard,limit:SafeFiles.fileLimit))
            return true
        } catch {
            m.notice = m.t("Drop up to 300 local items.", "로컬 항목을 최대 300개까지 놓으세요.")
            return false
        }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let m = Workspace()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menus()
        m.menuChanged = { [weak self] in self?.menus() }
        let frame = NSRect(x:0,y:0,width:1140,height:760)
        let window = NSWindow(contentRect:frame,styleMask:[.titled,.closable,.resizable,.miniaturizable],
                              backing:.buffered,defer:false)
        self.window = window
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.title = "Readback"
        let view = ReadbackHost(rootView:ReadbackView(m:m))
        view.frame = frame
        view.registerForDraggedTypes([.fileURL])
        window.contentView = view
        window.contentMinSize = NSSize(width:820,height:585)
        window.setContentSize(frame.size)
        window.center()
        SystemFileService.install(limit:SafeFiles.fileLimit) { [weak self] files in self?.accept(files) }
        show()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
    func application(_ sender:NSApplication,open urls:[URL]) { accept(urls) }
    private func accept(_ files:[URL]) { show(); m.add(files) }
    private func show() { NSApp.activate(ignoringOtherApps:true); window?.makeKeyAndOrderFront(nil) }

    private func menus() {
        let bar = NSMenu()
        let t = m.t
        func menu(_ title:String) -> NSMenu {
            let menu = NSMenu(title:title)
            let item = NSMenuItem()
            bar.addItem(item)
            item.submenu = menu
            return menu
        }
        func action(_ menu:NSMenu,_ name:String,_ key:String,_ tag:Int,_ shift:Bool = false) {
            let item = menu.addItem(withTitle:name,action:#selector(run(_:)),keyEquivalent:key)
            item.target = self
            item.tag = tag
            if shift { item.keyEquivalentModifierMask = [.command,.shift] }
        }
        let app = menu("Readback")
        action(app,t("한국어","English"),"",10)
        app.addItem(.separator())
        app.addItem(withTitle:t("Hide Readback","Readback 가리기"),action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:t("Quit Readback","Readback 종료"),action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let file = menu(t("File","파일"))
        action(file,t("Add Files or Folders…","파일 또는 폴더 추가…"),"o",1)
        action(file,t("Export Text…","텍스트 내보내기…"),"e",2)
        action(file,t("Show in Finder","Finder에서 보기"),"r",3,true)
        action(file,t("Clear Index…","색인 비우기…"),"k",4,true)
        file.addItem(.separator())
        file.addItem(withTitle:t("Close","닫기"),action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let edit = menu(t("Edit","편집"))
        for (name,sel,key) in [(t("Undo","실행 취소"),"undo:","z"),(t("Redo","다시 실행"),"redo:","Z"),
                               (t("Cut","잘라내기"),"cut:","x"),(t("Copy","복사"),"copy:","c"),
                               (t("Paste","붙여넣기"),"paste:","v"),(t("Select All","모두 선택"),"selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(sel),keyEquivalent:key)
        }
        edit.addItem(.separator())
        action(edit,t("Copy Line","한 줄 복사"),"\r",5)
        action(edit,t("Copy Page Text","페이지 텍스트 복사"),"\r",6,true)
        let find = menu(t("Search","검색"))
        action(find,t("Find","찾기"),"f",7)
        action(find,t("Next Result","다음 결과"),"g",8)
        action(find,t("Previous Result","이전 결과"),"g",9,true)
        action(find,t("Next Line","다음 줄"),"]",11)
        action(find,t("Previous Line","이전 줄"),"[",12)
        NSApp.mainMenu = bar
    }

    @objc func run(_ item:NSMenuItem) {
        switch item.tag {
        case 1: m.choose()
        case 2: m.export()
        case 3: m.reveal()
        case 4: m.askClear = true
        case 5: m.copy()
        case 6: m.copy(page:true)
        case 7: m.searchTicket = UUID()
        case 8: m.step(1)
        case 9: m.step(-1)
        case 10: m.language()
        case 11: m.moveLine(1)
        case 12: m.moveLine(-1)
        default: break
        }
    }
    func validateMenuItem(_ item:NSMenuItem) -> Bool {
        switch item.tag {
        case 1: return !m.loading
        case 2: return m.canExport
        case 3: return m.current?.page.url != nil
        case 4,7: return !m.pages.isEmpty
        case 5,6,11,12: return m.canCopy && !m.searching
        case 8,9: return m.matches.count > 1 && !m.searching
        default: return true
        }
    }
}

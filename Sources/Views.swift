import SwiftUI
import AppKit

private let iris = Color(red:0.31,green:0.29,blue:0.79)
private let lilac = Color(red:0.68,green:0.68,blue:1)

private struct ActionStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.colorScheme) var scheme
    @Environment(\.isEnabled) var enabled
    @State private var hover = false
    init(_ primary: Bool = false) { self.primary = primary }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.medium))
            .lineLimit(1).padding(.horizontal,12).frame(height:34)
            .foregroundStyle(primary ? .white : Color.primary)
            .background(primary ? iris : Color.primary.opacity(scheme == .dark ? 0.09 : 0.055),
                        in:RoundedRectangle(cornerRadius:9))
            .overlay(RoundedRectangle(cornerRadius:9).fill(Color.primary.opacity(configuration.isPressed ? 0.16 : hover ? 0.075 : 0)))
            .opacity(enabled ? 1 : 0.45).onHover { hover = $0 }
    }
}

private struct Panel: ViewModifier {
    @Environment(\.colorScheme) var scheme
    func body(content: Content) -> some View {
        let base = scheme == .dark ? Color(red:0.125,green:0.13,blue:0.17) : .white
        content.background(base).clipShape(RoundedRectangle(cornerRadius:16,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:16,style:.continuous).strokeBorder(.primary.opacity(0.105)))
    }
}

private struct Glyph: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:11).fill(LinearGradient(colors:[iris,Color.indigo], startPoint:.bottomLeading,endPoint:.topTrailing))
            Image(systemName:"text.viewfinder").font(.system(size:23,weight:.medium)).foregroundStyle(.white)
        }.frame(width:40,height:40).accessibilityHidden(true)
    }
}

private struct QuietIcon: View {
    let icon: String
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action:action) { Image(systemName:icon).frame(width:27,height:27).contentShape(Rectangle()) }
            .buttonStyle(.borderless).help(help).accessibilityLabel(help)
    }
}

struct ReadbackView: View {
    @ObservedObject var m: Workspace
    @Environment(\.colorScheme) private var scheme
    @FocusState private var typing: Bool
    @State private var details = false
    private func t(_ a:String,_ b:String) -> String { m.t(a,b) }
    private var accent: Color { scheme == .dark ? lilac : iris }

    var body: some View {
        VStack(spacing:16) {
            header
            if m.pages.isEmpty && !m.loading { start }
            else {
                queryBar
                GeometryReader { geo in
                    HStack(spacing:16) {
                        results.frame(width:max(262,min(365,geo.size.width * 0.315)))
                        inspector
                    }
                }
            }
            bottom
        }
        .padding(.horizontal,20).padding(.top,18).padding(.bottom,12)
        .frame(minWidth:820,minHeight:585)
        .background(scheme == .dark ? Color(red:0.075,green:0.08,blue:0.109) : Color(red:0.951,green:0.956,blue:0.975))
        .tint(accent)
        .onChange(of:m.searchTicket) { _,_ in typing = true }
        .onChange(of:m.pages.isEmpty) { _,empty in if !empty { typing = true } }
        .overlay {
            if m.over {
                RoundedRectangle(cornerRadius:20).fill(accent.opacity(0.09)).padding(6)
                    .overlay(RoundedRectangle(cornerRadius:20).stroke(accent,style:StrokeStyle(lineWidth:3,dash:[10,7])).padding(6))
                    .overlay(Label(t("Drop to index files and subfolders","파일과 하위 폴더를 놓아 색인하기"),systemImage:"plus.circle.fill")
                        .font(.title3.weight(.semibold)).padding().background(.regularMaterial,in:Capsule()))
                    .allowsHitTesting(false)
            }
        }
        .alert(t("Clear the in-memory index?", "메모리 색인을 비울까요?"),isPresented:$m.askClear) {
            Button(t("Cancel","취소"),role:.cancel) {}
            Button(t("Clear","비우기"),role:.destructive) { m.clear() }
        } message: { Text(t("Your original files and any text you saved stay where they are.",
                           "원본 파일과 따로 저장한 텍스트는 그대로 유지됩니다.")) }
    }

    private var header: some View {
        HStack(spacing:12) {
            Glyph()
            Text("Readback").font(.system(size:24,weight:.bold,design:.rounded))
            if m.isDemo {
                Text(t("Example","예제")).font(.caption.weight(.semibold)).foregroundStyle(accent)
                    .padding(.horizontal,8).padding(.vertical,4).background(accent.opacity(0.1),in:Capsule())
            }
            Spacer(minLength:8)
            Button(m.korean ? "English" : "한국어",action:m.language).buttonStyle(.plain)
                .foregroundStyle(.secondary).help(t("Change language","언어 변경"))
            if !m.pages.isEmpty {
                Button(t("Clear","비우기")) { m.askClear = true }.buttonStyle(ActionStyle())
                Button(action:m.export) { Label(t("Export text…","텍스트 내보내기…"),systemImage:"square.and.arrow.up") }
                    .buttonStyle(ActionStyle()).disabled(!m.canExport)
                    .help(t("Save matching lines or complete pages","일치한 줄 또는 페이지 전체 저장"))
            }
            if m.loading {
                Button(action:m.stop) { Label(t("Stop","중지"),systemImage:"stop.fill") }.buttonStyle(ActionStyle(true))
            } else {
                Button(action:m.choose) { Label(t("Add files…","파일 추가…"),systemImage:"plus") }.buttonStyle(ActionStyle(true))
                    .help(t("Choose images, PDFs or folders (⌘O)","이미지, PDF 또는 폴더 선택 (⌘O)"))
            }
        }
    }

    private var start: some View {
        VStack(spacing:17) {
            Spacer()
            ZStack {
                ForEach(0..<3) { i in
                    let colors = [Color.orange, Color.teal, iris]
                    RoundedRectangle(cornerRadius:17)
                        .fill(colors[i].gradient)
                        .overlay(Image(systemName:["photo","doc.text","text.magnifyingglass"][i])
                            .font(.system(size:36,weight:.medium)).foregroundStyle(.white))
                        .frame(width:92,height:103)
                        .shadow(color:.black.opacity(0.11),radius:7,y:5)
                        .rotationEffect(.degrees([-15,14,0][i]))
                        .offset(x:[-65,65,0][i],y:i==2 ? 5:0)
                }
            }.padding(.bottom,12).accessibilityHidden(true)
            Text(t("Find a screenshot by its words","기억나는 단어로 화면 찾기"))
                .font(.system(size:29,weight:.bold,design:.rounded)).multilineTextAlignment(.center)
            Text(t("Drop local images, PDFs or a folder here. Readback looks for English and Korean text in your selection, including subfolders.",
                   "로컬 이미지, PDF 또는 폴더를 여기에 놓으세요. 선택한 파일과 하위 폴더에서 한글과 영어를 인식합니다."))
                .font(.system(size:15)).lineSpacing(3).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth:485)
            HStack(spacing:10) {
                Button(action:m.choose) { Label(t("Choose files or folders…","파일 또는 폴더 선택…"),systemImage:"folder") }
                    .buttonStyle(ActionStyle(true))
                Button(t("Try an example","예제 체험하기"),action:m.sample).buttonStyle(ActionStyle())
            }.padding(.vertical,6)
            Text(t("Up to 300 files and 400 pages per session.","세션당 최대 300개 파일, 400페이지까지 지원합니다."))
                .font(.callout).foregroundStyle(.secondary)
            Spacer()
        }.frame(maxWidth:.infinity,maxHeight:.infinity).modifier(Panel())
    }

    private var queryBar: some View {
        HStack(spacing:14) {
            HStack(spacing:10) {
                Image(systemName:"magnifyingglass").font(.system(size:17,weight:.medium)).foregroundStyle(accent)
                TextField(t("Search text or filenames","텍스트 또는 파일 이름 검색"),text:$m.query)
                    .textFieldStyle(.plain).autocorrectionDisabled().font(.system(size:17)).focused($typing).onSubmit { if !m.searching { m.step(1) } }
                    .help(t("Search all words on a page. Use quotes for one phrase.","페이지에서 모든 단어를 찾습니다. 큰따옴표 안의 구절은 그대로 검색합니다."))
                if !m.query.isEmpty {
                    QuietIcon(icon:"xmark.circle.fill",help:t("Clear search","검색 지우기")) { m.query = ""; typing = true }
                } else {
                    Text("⌘F").font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal,14).frame(height:46)
            .background(scheme == .dark ? Color.white.opacity(0.07) : .white,in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(typing ? accent.opacity(0.68) : Color.primary.opacity(0.13), lineWidth:typing ? 1.5 : 1))
            Picker(t("Source","자료"),selection:$m.filter) {
                Text(t("All","전체")).tag(SourceFilter.all)
                Text(t("Images","이미지")).tag(SourceFilter.images)
                Text("PDF").tag(SourceFilter.pdf)
            }.labelsHidden().pickerStyle(.segmented).frame(width:222)
        }
    }

    private var results: some View {
        VStack(spacing:0) {
            HStack {
                Text(t("Results","검색 결과")).font(.system(size:16,weight:.semibold))
                Text("\(m.matches.count)").monospacedDigit().font(.callout.weight(.semibold))
                    .padding(.horizontal,8).padding(.vertical,3).foregroundStyle(accent)
                    .background(accent.opacity(0.10),in:Capsule())
                Spacer()
                Text(m.query.isEmpty ? t("By name","이름순") : t("Best match","관련도순"))
                    .font(.callout).foregroundStyle(.secondary)
            }.padding(.horizontal,16).frame(height:52)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing:5) {
                        ForEach(m.matches) { item in
                            ResultRow(m:m,match:item).id(item.id)
                        }
                    }.padding(9)
                }
                .onChange(of:m.active) { _,id in if let id { proxy.scrollTo(id) } }
            }
        }.modifier(Panel())
    }

    @ViewBuilder private var inspector: some View {
        if let hit = m.current {
            Inspector(m:m,match:hit).frame(maxWidth:.infinity,maxHeight:.infinity)
        } else {
            VStack(spacing:10) {
                if m.loading || m.searching {
                    ProgressView().controlSize(.small)
                    Text(t("Looking for text…","글자를 찾는 중…")).foregroundStyle(.secondary)
                } else {
                    Image(systemName:"magnifyingglass").font(.system(size:32)).foregroundStyle(accent)
                    switch Lookup(m.query).problem {
                    case .tooLong:
                        Text(t("Shorten your search","검색어를 줄여 주세요")).font(.title3.bold())
                        Text(t("Use up to 32 words and 1,024 UTF-8 bytes.","최대 32단어, UTF-8 1,024바이트까지 검색할 수 있습니다.")).foregroundStyle(.secondary)
                    case .emptyQuote:
                        Text(t("Add a phrase inside the quotes","따옴표 안에 검색할 구절을 넣으세요")).font(.title3.bold())
                    case nil:
                        Text(t("No matching pages","일치하는 페이지 없음")).font(.title3.bold())
                        Text(t("Try a shorter phrase or check your file filter.","검색어를 줄이거나 파일 필터를 확인하세요.")).foregroundStyle(.secondary)
                    }
                    Button(t("Show all pages","전체 페이지 보기")) { m.query = ""; m.filter = .all }.buttonStyle(ActionStyle())
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity).modifier(Panel())
        }
    }

    private var bottom: some View {
        HStack(spacing:12) {
            if m.loading {
                if !m.notice.isEmpty {
                    Text(m.notice).lineLimit(1).help(m.notice)
                }
                if m.planned > 0 {
                    ProgressView(value:Double(m.processed),total:Double(m.planned)).frame(width:98)
                    Text("\(m.processed) / \(m.planned)").monospacedDigit()
                }
                Text(m.reading).lineLimit(1).truncationMode(.middle)
            } else if !m.notice.isEmpty {
                Text(m.notice).lineLimit(1).help(m.notice)
            } else if m.pages.isEmpty {
                Label(m.access,systemImage:"lock")
            } else {
                Text(t(m.files == 1 ? "1 file" : "\(m.files) files","파일 \(m.files)개")).monospacedDigit()
                Divider().frame(height:12)
                Text(t(m.pages.count == 1 ? "1 page" : "\(m.pages.count) pages","\(m.pages.count)페이지")).monospacedDigit()
            }
            Spacer(minLength:4)
            if m.problemCount > 0 {
                Button { details.toggle() } label: {
                    Label(t("\(m.problemCount) to review","확인 필요 \(m.problemCount)건"),systemImage:"exclamationmark.triangle")
                }.buttonStyle(.borderless).foregroundStyle(.orange)
                .popover(isPresented:$details) {
                    VStack(alignment:.leading,spacing:11) {
                        Text(t("Indexing notes","색인 참고 사항")).font(.headline)
                        ForEach(m.issues.keys.sorted(by:{ $0.rawValue < $1.rawValue }),id:\.self) { issue in
                            HStack { Text(issue.label(m.korean)); Spacer(); Text("\(m.issues[issue] ?? 0)").monospacedDigit() }
                        }
                        Text(t("Local images or PDFs up to 32 MiB each. Up to 20 pages per PDF. Check the source before copying.",
                               "로컬 이미지와 PDF는 파일당 32MiB, PDF당 최대 20페이지입니다. 복사하기 전에 원본을 확인하세요."))
                            .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }.padding().frame(width:310)
                }
            }
            if !m.pages.isEmpty {
                Label(t("In memory only","메모리에만 보관"),systemImage:"lock").fixedSize().help(m.access)
            }
        }.font(.callout).foregroundStyle(.secondary).frame(height:19)
    }
}

private struct ResultRow: View {
    @ObservedObject var m: Workspace
    let match: Match
    @State private var hover = false
    @Environment(\.colorScheme) private var scheme
    private var color: Color { scheme == .dark ? lilac : iris }
    private var selected: Bool { match.id == m.active }
    private var page: LibraryPage { match.page }
    private var snippet: Text {
        guard page.lines.indices.contains(match.selected) else {
            return Text(m.t("No readable text","인식된 텍스트 없음"))
        }
        let lookup = Lookup(m.query)
        var value = AttributedString(lookup.snippet(page.lines[match.selected].text))
        for term in lookup.terms.prefix(8) {
            if let range = value.range(of:term,options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive]) {
                value[range].foregroundColor = color
                value[range].font = .system(size:13,weight:.bold)
            }
        }
        return Text(value)
    }

    var body: some View {
        Button { m.select(match) } label: {
            HStack(spacing:11) {
                if let image = NSImage(data:page.thumbnail) {
                    Image(nsImage:image).resizable().scaledToFit().frame(width:66,height:58)
                        .shadow(color:.black.opacity(0.09),radius:3,y:1)
                }
                VStack(alignment:.leading,spacing:4) {
                    Text(page.name).font(.system(size:14,weight:.semibold)).truncationMode(.middle).lineLimit(1)
                    snippet.font(.system(size:13)).lineLimit(1).foregroundStyle(.secondary)
                    HStack(spacing:6) {
                        Text(page.pdf ? "PDF  \(page.number)/\(page.total)" : (page.name as NSString).pathExtension.uppercased())
                        Spacer()
                        if !m.query.isEmpty {
                            Text(match.rows.isEmpty ? m.t("Filename","파일 이름")
                                 : m.t("\(match.rows.count) " + (match.rows.count == 1 ? "line" : "lines"),"\(match.rows.count)줄"))
                        }
                    }.font(.system(size:11,weight:.medium)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(10).frame(maxWidth:.infinity,alignment:.leading)
            .background(selected ? color.opacity(0.115) : Color.primary.opacity(hover ? 0.045 : 0),in:RoundedRectangle(cornerRadius:11))
            .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(selected ? color.opacity(0.42) : .clear))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(page.url?.path ?? page.locator)
    }
}

private struct Inspector: View {
    @ObservedObject var m: Workspace
    let match: Match
    private var page: LibraryPage { match.page }
    private var numbers: [Int] { match.rows.isEmpty ? Array(page.lines.indices) : match.rows }
    private func t(_ a:String,_ b:String) -> String { m.t(a,b) }
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { scheme == .dark ? lilac : iris }

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:9) {
                VStack(alignment:.leading,spacing:1) {
                    Text(page.locator).font(.system(size:14,weight:.semibold)).lineLimit(1)
                        .truncationMode(.middle)
                    if let url = page.url {
                        if m.stale.contains(url) {
                            Text(t("Earlier copy. Original unavailable.","원본이 변경되어 이전 내용 표시 중"))
                                .font(.caption).foregroundStyle(.orange).lineLimit(1)
                        } else {
                            Text(url.deletingLastPathComponent().lastPathComponent)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }.help(page.url?.path ?? page.name)
                Spacer(minLength:0)
                Picker(t("Preview","미리보기"),selection:$m.showText) {
                    Text(t("Image","이미지")).tag(false)
                    Text(t("Text","텍스트")).tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:145)
                if !m.showText {
                    QuietIcon(icon:m.magnified ? "minus.magnifyingglass" : "plus.magnifyingglass",
                              help:m.magnified ? t("Fit page","페이지 맞춤") : t("Zoom in","확대")) { m.magnified.toggle() }
                }
                if page.url != nil {
                    QuietIcon(icon:"folder",help:t("Show in Finder","Finder에서 보기"),action:m.reveal)
                }
            }.padding(.horizontal,16).frame(height:50)
            Divider()
            if m.showText { transcript } else { canvas }
            Divider()
            controls
        }.modifier(Panel())
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment:.leading,spacing:3) {
                    ForEach(page.lines.indices,id:\.self) { n in
                        Button { m.select(match,index:n) } label: {
                            HStack(alignment:.firstTextBaseline,spacing:12) {
                                Text(String(n+1)).monospacedDigit().foregroundStyle(.secondary).frame(width:36,alignment:.trailing)
                                Text(page.lines[n].text).font(.body).frame(maxWidth:.infinity,alignment:.leading)
                            }.padding(8).background(accent.opacity(m.line == n ? 0.18 : match.contains(n) ? 0.065 : 0),
                                                    in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
                        }.buttonStyle(.plain).id(n)
                    }
                }.padding(12)
            }.onAppear { proxy.scrollTo(m.line,anchor:.center) }
                .onChange(of:m.line) { _,n in proxy.scrollTo(n,anchor:.center) }
        }.id(page.id)
    }

    private var canvas: some View {
        GeometryReader { geo in
            if let image = NSImage(data:page.preview) {
                let scale = min((geo.size.width-32)/image.size.width,(geo.size.height-32)/image.size.height)
                if m.magnified {
                    ScrollViewReader { proxy in
                        ScrollView([.vertical,.horizontal]) {
                            sheet(image,scale:scale*2.3).padding(16)
                                .frame(minWidth:geo.size.width,minHeight:geo.size.height)
                        }.onAppear { proxy.scrollTo(m.line,anchor:.center) }
                            .onChange(of:m.line) { _,n in proxy.scrollTo(n,anchor:.center) }
                    }
                } else {
                    sheet(image,scale:scale).position(x:geo.size.width*0.5,y:geo.size.height*0.5)
                }
            }
        }.background(Color.primary.opacity(scheme == .dark ? 0.035 : 0.045))
    }

    private func sheet(_ image:NSImage,scale:CGFloat) -> some View {
        let w = image.size.width*max(0.01,scale), h = image.size.height*max(0.01,scale)
        return ZStack(alignment:.topLeading) {
            Image(nsImage:image).resizable().frame(width:w,height:h)
                .clipShape(RoundedRectangle(cornerRadius:5)).shadow(color:.black.opacity(0.16),radius:5,y:2)
            ForEach(page.lines.indices,id:\.self) { n in
                let box = page.lines[n].bounds
                let selected = m.line == n, found = match.contains(n)
                RoundedRectangle(cornerRadius:4)
                    .fill(Color.yellow.opacity(selected ? 0.34 : found ? 0.21 : 0))
                    .overlay(RoundedRectangle(cornerRadius:4).stroke(Color.orange.opacity(selected ? 1 : found ? 0.65 : 0),
                                                                   lineWidth:selected ? 2 : 1))
                    .frame(width:w*box.width+6,height:h*box.height+4)
                    .contentShape(Rectangle()).onTapGesture { m.select(match,index:n) }
                    .accessibilityLabel(page.lines[n].text).accessibilityAddTraits(.isButton)
                    .accessibilityAction { m.select(match,index:n) }
                    .id(n)
                    .alignmentGuide(.leading) { _ in 3 - w * box.minX }
                    .alignmentGuide(.top) { _ in 2 - h * box.minY }
            }
        }.frame(width:w,height:h,alignment:.topLeading)
    }

    private var controls: some View {
        HStack(spacing:16) {
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:5) {
                    Text(match.contains(m.line) ? t("Matching line","일치한 줄") : t("Selected line","선택한 줄"))
                        .font(.system(size:12,weight:.semibold)).foregroundStyle(accent)
                    if numbers.count > 1 {
                        QuietIcon(icon:"chevron.left",help:t("Previous line","이전 줄")) { m.moveLine(-1) }
                        Text(numbers.firstIndex(of:m.line).map { "\($0+1) / \(numbers.count)" } ?? "–")
                            .monospacedDigit().font(.caption)
                        QuietIcon(icon:"chevron.right",help:t("Next line","다음 줄")) { m.moveLine(1) }
                    }
                }.frame(height:24)
                Text(page.lines.indices.contains(m.line) ? page.lines[m.line].text : t("No readable text","인식된 텍스트 없음"))
                    .font(.system(size:15,weight:.medium)).textSelection(.enabled).lineLimit(2)
            }.frame(maxWidth:.infinity,alignment:.leading)
            HStack(spacing:7) {
                Button(t("Copy page","페이지 복사")) { m.copy(page:true) }.buttonStyle(ActionStyle())
                Button(t("Copy line","한 줄 복사")) { m.copy() }.buttonStyle(ActionStyle(true))
                    .help(t("Copy this line (⌘Return)","이 줄 복사 (⌘Return)"))
            }.disabled(!m.canCopy || m.searching)
        }.padding(.horizontal,16).frame(height:84)
    }
}

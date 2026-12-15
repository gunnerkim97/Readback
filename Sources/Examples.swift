import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Generated on demand. These are images, so the sample exercises the same
/// decoding, Vision recognition and geometry as a folder the user selects.
@MainActor enum Examples {
    private struct Poster {
        let title: String
        let kicker: String
        let korean: String
        let detail: String
        let place: String
        let sky: Int
        let sun: Int
        let dusk: Int
        let ground: Int
        let ring: Bool
    }

    private static let posters = [
        Poster(title:"Orbit Studio", kicker:"EXHIBITION PASS", korean:"오빗 스튜디오 초대전",
               detail:"Saturday, 12 June", place:"Orbit Hall   /   10:30 AM",
               sky:0x21275C, sun:0xFFC084, dusk:0x6760B7, ground:0x322D72, ring:true),
        Poster(title:"Open studio", kicker:"WEEKEND GUIDE", korean:"작업실 개방 안내",
               detail:"Meet at Orbit Hall", place:"Level 2   /   11:00 AM",
               sky:0x073745, sun:0xF9DA82, dusk:0x41A299, ground:0x075D67, ring:false),
        Poster(title:"Guest list", kicker:"STUDIO NOTES", korean:"방문객 안내 데스크",
               detail:"Orbit reception", place:"Lobby   /   12:00 PM",
               sky:0x562B42, sun:0xFFD877, dusk:0xE98A72, ground:0xA84D59, ring:true),
        Poster(title:"Lunch break", kicker:"VISITOR GUIDE", korean:"전시 관람 후 점심 식사",
               detail:"Orbit garden cafe", place:"Terrace   /   1:00 PM",
               sky:0x18526A, sun:0xFFCC85, dusk:0x7EBCBC, ground:0x29658A, ring:false),
        Poster(title:"Night skies", kicker:"VISITOR GUIDE", korean:"밤하늘 관측 시간",
               detail:"Orbit rooftop", place:"Level 5   /   8:00 PM",
               sky:0x1F2543, sun:0xFCAC66, dusk:0x675E99, ground:0x3B395E, ring:true),
        Poster(title:"Book swap", kicker:"SATURDAY CLUB", korean:"우리 동네 도서 교환전",
               detail:"Bring a book", place:"Library   /   2:00 PM",
               sky:0x345854, sun:0xF9DA82, dusk:0x97B690, ground:0x4D775F, ring:false)
    ]

    private static func color(_ value: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    private static func render(_ info: Poster) throws -> CGImage {
        let w: CGFloat = 1400, h: CGFloat = 900
        guard let ctx = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ReadIssue.invalid }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        func label(_ value: String, top: CGFloat, size: CGFloat, weight: NSFont.Weight, ink: Int) {
            let line = NSAttributedString(string:value, attributes:[
                .font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color(ink)])
            line.draw(at: CGPoint(x: 76, y: h - top - line.size().height))
        }
        ctx.setFillColor(color(0xFFF9EE).cgColor)
        ctx.fill(CGRect(x:0,y:0,width:w,height:h))
        label(info.kicker, top:95, size:34, weight:.bold, ink:info.dusk)
        label(info.title, top:218, size:90, weight:.heavy, ink:info.sky)
        label(info.korean, top:372, size:46, weight:.medium, ink:info.ground)
        ctx.setFillColor(color(info.sun).cgColor)
        ctx.fill(CGRect(x:76,y:351,width:110,height:10))
        label(info.detail, top:640, size:48, weight:.semibold, ink:info.sky)
        label(info.place, top:731, size:40, weight:.regular, ink:info.ground)

        ctx.clip(to:CGRect(x:745,y:0,width:655,height:h))
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [color(info.sky).cgColor, color(info.dusk).cgColor, color(info.sun).cgColor]
        let sky = CGGradient(colorsSpace:space, colors:colors as CFArray, locations:[0,0.58,1])!
        ctx.drawLinearGradient(sky, start:CGPoint(x:1060,y:900), end:CGPoint(x:1060,y:90), options:[.drawsAfterEndLocation])
        for i in 0..<68 {
            let x = 753 + (i * 2053) % 638, y = 312 + (i * 1019) % 581
            let side = 2 + (i * 23) % 5
            ctx.setFillColor(NSColor.white.withAlphaComponent(i % 4 == 0 ? 0.86 : 0.55).cgColor)
            ctx.fillEllipse(in:CGRect(x:x,y:y,width:side,height:side))
        }
        ctx.saveGState()
        ctx.translateBy(x:1070,y:534)
        ctx.rotate(by:.pi / 8)
        let orbit = CGRect(x:-334,y:-67,width:668,height:134)
        ctx.setStrokeColor(color(0xFFF2CC).cgColor)
        ctx.setLineWidth(10)
        if info.ring { ctx.strokeEllipse(in:orbit) }
        ctx.saveGState()
        ctx.addEllipse(in:CGRect(x:-193,y:-193,width:386,height:386))
        ctx.clip()
        let planet = CGGradient(colorsSpace:space,
                                colors:[color(0xFFF4CB).cgColor,color(info.sun).cgColor,color(0xF77B64).cgColor] as CFArray,
                                locations:[0,0.5,1])!
        ctx.drawLinearGradient(planet, start:CGPoint(x:54,y:180), end:CGPoint(x:0,y:-180),
                               options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        ctx.restoreGState()
        if info.ring {
            ctx.clip(to:CGRect(x:-345,y:-90,width:700,height:90))
            ctx.strokeEllipse(in:orbit)
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in:orbit.insetBy(dx:-15,dy:-11))
        }
        ctx.restoreGState()
        func hill(_ shade: Int, _ points: [(CGFloat,CGFloat)]) {
            ctx.beginPath()
            ctx.move(to:CGPoint(x:740,y:0))
            for (x,y) in points { ctx.addLine(to:CGPoint(x:x,y:y)) }
            ctx.addLine(to:CGPoint(x:1401,y:0))
            ctx.closePath()
            ctx.setFillColor(color(shade).cgColor)
            ctx.fillPath()
        }
        hill(info.dusk,[(740,390),(819,323),(890,336),(944,275),(1093,231),(1220,297),(1310,289),(1401,354)])
        hill(info.ground,[(740,215),(821,228),(963,167),(1150,198),(1240,245),(1275,241),(1401,290)])
        hill(info.sky,[(740,159),(850,133),(935,141),(1084,69),(1280,157),(1401,135)])
        guard let image = ctx.makeImage() else { throw ReadIssue.invalid }
        return image
    }

    static func make() throws -> [ImportSource] {
        var files = [ImportSource]()
        for (name, index) in [("Admission.png",0),("Open studio.png",1),("Guest list.png",2),("Book swap.png",5)] {
            let bytes = NSMutableData()
            guard let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
            else { throw ReadIssue.invalid }
            CGImageDestinationAddImage(output,try render(posters[index]),nil)
            guard CGImageDestinationFinalize(output) else { throw ReadIssue.invalid }
            files.append(.demo(name, bytes as Data))
        }
        let data = NSMutableData()
        var frame = CGRect(x:0,y:0,width:700,height:450)
        guard let consumer = CGDataConsumer(data:data),
              let pdf = CGContext(consumer:consumer,mediaBox:&frame,nil) else { throw ReadIssue.invalid }
        for index in [3,4] {
            pdf.beginPDFPage(nil)
            pdf.draw(try render(posters[index]), in:frame)
            pdf.endPDFPage()
        }
        pdf.closePDF()
        files.append(.demo("Visitor guide.pdf",data as Data))
        return files
    }
}

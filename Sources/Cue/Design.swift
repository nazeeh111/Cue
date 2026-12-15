import SwiftUI
import AppKit

extension Color {
    static func swatch(_ value: Int) -> Color {
        Color(.sRGB,red:Double((value >> 16) & 255)/255,green:Double((value >> 8) & 255)/255,blue:Double(value & 255)/255)
    }
    static func pair(_ bright: Int,_ dim: Int) -> Color {
        Color(nsColor:NSColor(name:nil) { mode in
            let value = mode.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dim : bright
            return NSColor(srgbRed:CGFloat((value >> 16)&255)/255,green:CGFloat((value >> 8)&255)/255,
                           blue:CGFloat(value&255)/255,alpha:1)
        })
    }
    static let ink = swatch(0x102622)
    static let pine = swatch(0x05674F)
    static let sea = swatch(0xA8F4CE)
    static let action = pair(0x05654F,0x9BF0C9)
    static let actionText = pair(0xFFFFFF,0x0B2822)
    static let stage = pair(0xF9FAF8,0x131817)
    static let rail = pair(0xEFF3EF,0x0E1312)
    static let paper = pair(0xFFFFFF,0x1B2220)
    static let faint = pair(0x58655F,0xABBAB3)
    static let outline = pair(0xDDE4DE,0x303835)
    static let cloud = pair(0xE0ECE5,0x253831)
    static let labelInk = pair(0x15231D,0xF2F6F3)
    static let amberInk = pair(0x905514,0xFFD292)
    static let blueInk = pair(0x435F9C,0xAFC9FF)
    static let plumInk = pair(0x73519A,0xD2B7F1)
    static let hint = pair(0xF1F5F1,0x222B28)
}

struct CueMark: View {
    var body: some View {
        Canvas { context, size in
            let k = size.width / 32
            var quote = Path()
            for x in [4.0,17.0] {
                quote.move(to:CGPoint(x:x*k,y:20*k))
                quote.addLine(to:CGPoint(x:x*k,y:14*k))
                quote.addQuadCurve(to:CGPoint(x:(x+8)*k,y:6*k),control:CGPoint(x:x*k,y:6*k))
                quote.move(to:CGPoint(x:x*k,y:17*k))
                quote.addLine(to:CGPoint(x:(x+7)*k,y:17*k))
            }
            context.stroke(quote,with:.foreground,style:StrokeStyle(lineWidth:4*k,lineCap:.round))
            var rule = Path()
            rule.move(to:CGPoint(x:4*k,y:27*k))
            rule.addLine(to:CGPoint(x:25*k,y:27*k))
            context.stroke(rule,with:.foreground,style:StrokeStyle(lineWidth:2*k,lineCap:.round))
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

/// The two fixed traces are decorative. Nothing pulses or implies recording
/// while the microphone is off, or moves underneath a line being read.
struct VoicePrint: View, Equatable {
    var amber = false
    var body: some View {
        Canvas { context, size in
            let w = Double(size.width), h = Double(size.height)
            guard w > 1, h > 1 else { return }
            let colors: [Color] = amber
                ? [.swatch(0xB85121),.swatch(0xFFAA68),.swatch(0xFFF2A3)]
                : [.swatch(0x228EB1),.swatch(0x49DFCA),.swatch(0xDAFF98)]
            for lane in 0..<2 {
                let count = lane == 0 ? 31 : 40
                for index in 0..<count {
                    let a = Double(index)/Double(count-1)
                    var path = Path()
                    for i in 0...138 {
                        let x = Double(i)/138
                        let gate = exp(-pow((x - 0.64)/0.39,2.0))
                        let phase = 11.3*x + 1.85*a
                        let z = sin(phase + 0.36*sin(phase)) * gate
                        let v: Double
                        if lane == 0 {
                            v = 0.57 + 0.25*z + 0.29*(a-0.5) + 0.058*cos(17*x+4*a)
                        } else {
                            let back = cos(9.6*x - 1.65*a + 0.5)
                            v = 0.48 + gate*(0.41*back + 0.065*sin(21*x + a*3)) + 0.22*(a-0.5)
                        }
                        let point = CGPoint(x:x*w,y:v*h)
                        if i == 0 { path.move(to:point) } else { path.addLine(to:point) }
                    }
                    var paint = context
                    paint.opacity = (lane == 0 ? 0.31 : 0.65)*(0.40+0.60*cos(a*1.44))
                    let ink: [Color] = lane == 0 ? [.clear,colors[0],colors[1]] : [.clear,colors[1],colors[2]]
                    paint.stroke(path,with:.linearGradient(Gradient(colors:ink),startPoint:.zero,endPoint:CGPoint(x:w*0.91,y:0)),
                                 lineWidth:index == 0 ? 1.55 : 0.77)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct VoiceSurface: View {
    var art: CGFloat = 0.48
    var amber = false
    var strength = 1.0
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment:.trailing) {
                LinearGradient(colors:amber ? [.swatch(0x28201B),.swatch(0x412D23),.swatch(0x56341B)] :
                    [.swatch(0x0C201F),.swatch(0x102D2A),.swatch(0x10453F)],startPoint:.topLeading,endPoint:.bottomTrailing)
                RadialGradient(colors:[(amber ? Color.swatch(0xA85818) : .swatch(0x248572)).opacity(0.38),.clear],
                               center:UnitPoint(x:0.90,y:0.62),startRadius:0,endRadius:proxy.size.width*0.38)
                if art > 0 {
                    VoicePrint(amber:amber).equatable()
                        .frame(width:proxy.size.width*art,height:proxy.size.height*1.04)
                        .opacity(strength)
                }
            }.frame(width:proxy.size.width,height:proxy.size.height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

enum ActionTone { case main, mint, soft, line, glass, alert, flat }
struct CueButton: ButtonStyle {
    let tone: ActionTone
    let height: CGFloat
    let padding: CGFloat
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var over = false
    init(_ tone: ActionTone = .line, height: CGFloat = 34,padding: CGFloat = 13) {
        self.tone = tone
        self.height = height
        self.padding = padding
    }
    private var fill: Color {
        switch tone {
        case .main: .action
        case .mint: .sea
        case .alert: .swatch(0xF5C385)
        case .glass: .white.opacity(0.09)
        case .line: .paper
        case .soft: .cloud
        case .flat: .clear
        }
    }
    private var foreground: Color {
        switch tone {
        case .main: .actionText
        case .mint,.alert: .ink
        case .glass: .white
        case .soft: .action
        case .line,.flat: .labelInk
        }
    }
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius:height >= 40 ? 12 : 9,style:.continuous)
        return configuration.label
            .font(.system(size:height >= 40 ? 14 : 13,weight:.semibold))
            .lineLimit(1).fixedSize(horizontal:true,vertical:false)
            .padding(.horizontal,padding).frame(minHeight:height)
            .foregroundStyle(foreground)
            .background(fill,in:shape)
            .background(shape.fill(foreground.opacity(over ? 0.05 : 0)))
            .overlay(shape.fill(foreground.opacity(configuration.isPressed ? 0.17 : over ? 0.07 : 0)))
            .overlay(shape.strokeBorder(tone == .line ? Color.outline : .white.opacity(tone == .glass ? 0.14 : 0)))
            .contentShape(shape).opacity(enabled ? 1 : 0.62)
            .animation(reduceMotion ? nil : .easeOut(duration:0.12),value:over)
            .onHover { over = $0 }
    }
}
struct Glyph: View {
    let icon: String
    var color: Color = .action
    var size: CGFloat = 34
    init(_ icon: String,_ color: Color = .action,size: CGFloat = 34) {
        self.icon = icon; self.color = color; self.size = size
    }
    var body: some View {
        Image(systemName:icon).font(.system(size:size*0.45,weight:.medium))
            .foregroundStyle(color).frame(width:size,height:size)
            .background(color.opacity(0.105),in:RoundedRectangle(cornerRadius:size*0.3,style:.continuous))
            .accessibilityHidden(true)
    }
}
struct SmallLabel: View {
    let value: String
    var color: Color = .faint
    init(_ value: String,_ color: Color = .faint) { self.value = value; self.color = color }
    var body: some View {
        Text(value.uppercased()).kerning(1.12).font(.system(size:10.5,weight:.semibold)).foregroundStyle(color)
    }
}
extension View {
    func cueSurface(radius: CGFloat = 15) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        return self.background(Color.paper,in:shape).overlay(shape.strokeBorder(Color.outline))
    }
    func velvet(art: CGFloat = 0.48,amber: Bool = false,strength: Double = 1,radius: CGFloat = 19) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        return self.foregroundStyle(.white).background(VoiceSurface(art:art,amber:amber,strength:strength))
            .clipShape(shape).overlay(shape.strokeBorder(.white.opacity(0.10)))
    }
}
struct Keycap: View {
    let keys: String
    var body: some View {
        Text(keys).font(.system(size:12,weight:.medium)).monospaced().foregroundStyle(Color.faint)
            .padding(.horizontal,6).frame(minHeight:22).background(Color.hint,in:RoundedRectangle(cornerRadius:5))
    }
}

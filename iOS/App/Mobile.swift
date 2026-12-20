import UIKit
import SwiftUI
import UniformTypeIdentifiers
private let mint = Color(red:0.36,green:0.87,blue:0.78)
private let panel = Color.white.opacity(0.055)
private let names = ["Front left","Front right","Rear left","Rear right","Tweeter L","Tweeter R","Sub input 1","Sub input 2"]
private func db(_ x:Int)->String { String(format:"%+.1f dB",Double(x-600)/10) }

// Wire bandwidth codes 4...295, ordered from narrowest to widest.
private let qValues:[Double] = [16.052,14.449,13.137,12.044,11.119,10.326,9.639,9.037,8.507,8.035,7.613,7.233,
6.889,6.576,6.291,6.029,5.789,5.566,5.361,5.169,4.991,4.825,4.67,4.524,
4.387,4.258,4.137,4.022,3.914,3.811,3.713,3.62,3.532,3.448,3.368,3.219,
3.218,3.148,3.081,3.017,2.955,2.896,2.839,2.784,2.732,2.681,2.632,2.585,
2.54,2.496,2.453,2.412,2.373,2.334,2.297,2.261,2.226,2.192,2.159,2.127,
2.096,2.066,2.037,2.008,1.98,1.953,1.927,1.902,1.877,1.852,1.829,1.805,
1.783,1.761,1.739,1.718,1.698,1.678,1.658,1.639,1.621,1.602,1.584,1.567,
1.55,1.533,1.517,1.5,1.485,1.469,1.454,1.439,1.425,1.41,1.396,1.383,
1.369,1.356,1.343,1.33,1.318,1.305,1.293,1.281,1.27,1.258,1.247,1.236,
1.225,1.214,1.204,1.193,1.183,1.173,1.163,1.153,1.144,1.134,1.125,1.116,
1.107,1.098,1.089,1.081,1.072,1.064,1.056,1.048,1.04,1.032,1.024,1.016,
1.009,1.001,0.994,0.986,0.979,0.972,0.965,0.958,0.952,0.945,0.938,0.932,
0.925,0.919,0.912,0.906,0.9,0.894,0.888,0.882,0.876,0.87,0.865,0.859,
0.853,0.848,0.842,0.837,0.832,0.826,0.821,0.816,0.811,0.806,0.801,0.796,
0.791,0.786,0.782,0.777,0.772,0.767,0.763,0.758,0.754,0.749,0.745,0.741,
0.736,0.732,0.728,0.724,0.72,0.715,0.711,0.707,0.703,0.699,0.696,0.692,
0.688,0.684,0.68,0.677,0.673,0.669,0.666,0.662,0.658,0.655,0.651,0.648,
0.645,0.641,0.638,0.634,0.631,0.628,0.625,0.621,0.618,0.615,0.612,0.609,
0.606,0.602,0.599,0.596,0.593,0.59,0.588,0.585,0.582,0.579,0.576,0.573,
0.57,0.568,0.565,0.562,0.559,0.557,0.554,0.551,0.549,0.546,0.543,0.541,
0.538,0.536,0.533,0.531,0.528,0.526,0.523,0.521,0.518,0.516,0.514,0.511,
0.509,0.507,0.504,0.502,0.5,0.498,0.495,0.493,0.491,0.489,0.486,0.484,
0.482,0.48,0.478,0.476,0.474,0.472,0.47,0.467,0.465,0.463,0.461,0.459,
0.457,0.455,0.453,0.452,0.45,0.448,0.446,0.444,0.442,0.44,0.438,0.436,
0.435,0.433,0.431,0.429]
private func qText(_ code:Int)->String {
    guard (4...295).contains(code) else {return "N/A"}
    return String(format:"%.3f",qValues[code-4])
}
private let refColors:[Color] = [
    Color(red:1.00,green:0.62,blue:0.26),Color(red:0.45,green:0.65,blue:1.00),
    Color(red:1.00,green:0.45,blue:0.55),Color(red:0.78,green:0.60,blue:1.00),
    Color(red:1.00,green:0.86,blue:0.35),Color(red:0.40,green:0.85,blue:1.00),
    Color(red:0.70,green:0.90,blue:0.40),Color(red:0.92,green:0.92,blue:0.92)]

private func parseNumber(_ s:String)->Double? {
    let t=s.replacingOccurrences(of:",",with:".")
        .trimmingCharacters(in:.whitespacesAndNewlines)
        .replacingOccurrences(of:"−",with:"-")
    guard t.allSatisfy({ "0123456789.-+".contains($0) }), let value=Double(t),value.isFinite else {return nil}
    return value
}
private let sweepHz:[Double]=(0...300).map{20*pow(1000.0,Double($0)/300)}
private func fact(_ n:Int)->Double {n<2 ? 1 : (2...n).reduce(1.0){$0*Double($1)}}
private func besselH2(_ n:Int,_ x:Double)->Double {
    var re=0.0,im=0.0
    for k in 0...n {
        let a=fact(2*n-k)/(pow(2.0,Double(n-k))*fact(k)*fact(n-k))
        let t=a*pow(x,Double(k))
        switch k%4 {
        case 0: re+=t
        case 1: im+=t
        case 2: re-=t
        default: im-=t
        }
    }
    let a0=fact(2*n)/(pow(2.0,Double(n))*fact(n))
    return a0*a0/(re*re+im*im)
}
private let besselScale:[Double]=(1...8).map{ n in
    var lo=0.01,hi=20.0
    for _ in 0..<80 {
        let mid=(lo+hi)/2
        if besselH2(n,mid)>0.5 {lo=mid} else {hi=mid}
    }
    return (lo+hi)/2
}
// Slope index 0...7 = 6...48 dB/oct, 8 = off. family 0 LR, 1 Bessel, 2 Butterworth.
private func crossActive(_ fc:Int,_ slope:Int,high:Bool)->Bool {
    guard slope>=0 && slope<8 && fc>0 else {return false}
    return high ? fc>20 : fc<20000
}
private func crossDB(_ hz:Double,_ fc:Int,_ family:Int,_ slope:Int,high:Bool)->Double {
    guard crossActive(fc,slope,high:high) else {return 0}
    let n=slope+1
    let x=high ? Double(fc)/hz : hz/Double(fc)
    let d:Double
    switch family {
    case 1: d=10*log10(max(1e-30,besselH2(n,besselScale[n-1]*x)))
    case 2: d = -10*log10(1+pow(x,Double(2*n)))
    default: d = -20*log10(1+pow(x,Double(n)))
    }
    return max(-90,d)
}
// Estimated peaking response, independent of the DSP write encoding.
private struct Peak {
    let center:Double
    let boost:Double
    let cut:Double
    init(_ hz:Double,_ gain:Double,_ q:Double) {
        center = cos(2 * Double.pi * hz / 96000)
        let alpha = sin(2 * Double.pi * hz / 96000) / (2*q)
        let a2 = pow(10.0,gain/20)
        boost = alpha*alpha*a2
        cut = alpha*alpha/a2
    }
}
private struct ChannelCurve {
    let peaks:[Peak]
    let hpf:(fc:Int,family:Int,slope:Int)
    let lpf:(fc:Int,family:Int,slope:Int)
    init(_ r:Radio,_ c:Int) {
        var bands = [Peak]()
        for i in 0..<31 {
            let gain = Double(r.field(c,i)-600)/10
            let code = r.field(c,72+i)
            let hz = Double(r.field(c,36+i))
            if gain != 0 && (4...295).contains(code) && hz > 0 && hz <= 24000 {
                bands.append(Peak(hz,gain,qValues[code-4]))
            }
        }
        peaks = bands
        hpf=(r.field(c,34),r.field(c,68),r.field(c,69))
        lpf=(r.field(c,35),r.field(c,70),r.field(c,71))
    }
    var hasCrossover:Bool {
        crossActive(hpf.fc,hpf.slope,high:true) || crossActive(lpf.fc,lpf.slope,high:false)
    }
    func eq(_ hz:Double)->Double {
        let w = 2 * Double.pi * hz / 96000
        let x = cos(w), y = sin(w)
        var level = 0.0
        for p in peaks {
            let t = (x-p.center)*(x-p.center)
            level += 10*log10((t+p.boost*y*y)/(t+p.cut*y*y))
        }
        return level
    }
    func total(_ hz:Double)->Double {
        eq(hz)+crossDB(hz,hpf.fc,hpf.family,hpf.slope,high:true)+crossDB(hz,lpf.fc,lpf.family,lpf.slope,high:false)
    }
}

private struct EQGraph: View {
    @ObservedObject var r:Radio
    let channel:Int
    @Binding var band:Int
    let refs:Set<Int>
    let editable:Bool
    let eqOnly:Bool
    @State private var dragBand:Int?
    @State private var dragOrigin:Int?
    @State private var dragID=UUID()
    @State private var moved=false
    private let left:CGFloat=27,right:CGFloat=14,top:CGFloat=8,bottom:CGFloat=20
    private let maxDB=20.0
    private var minDB:Double {eqOnly ? -20 : -40}

    private func plot(_ s:CGSize)->CGRect {
        CGRect(x:left,y:top,width:max(1,s.width-left-right),height:max(1,s.height-top-bottom))
    }
    private func xFor(_ hz:Double,_ p:CGRect)->CGFloat {
        let f=max(20,min(20000,hz))
        return p.minX+CGFloat((log10(f)-log10(20.0))/3.0)*p.width
    }
    private func yFor(_ db:Double,_ p:CGRect)->CGFloat {
        let c=max(minDB,min(maxDB,db))
        return p.minY+CGFloat((maxDB-c)/(maxDB-minDB))*p.height
    }
    private func line(_ f:(Double)->Double,_ p:CGRect)->Path {
        var path=Path()
        for (i,hz) in sweepHz.enumerated() {
            let pt=CGPoint(x:xFor(hz,p),y:yFor(f(hz),p))
            if i==0 {path.move(to:pt)} else {path.addLine(to:pt)}
        }
        return path
    }
    private func draw(_ ctx:inout GraphicsContext,_ p:CGRect) {
        let grid=Color.white.opacity(0.08),label=Color.white.opacity(0.45)
        for dB in stride(from:Int(minDB),through:20,by:eqOnly ? 5 : 10) {
            let y=yFor(Double(dB),p)
            var l=Path();l.move(to:CGPoint(x:p.minX,y:y));l.addLine(to:CGPoint(x:p.maxX,y:y))
            ctx.stroke(l,with:.color(dB==0 ? Color.white.opacity(0.28) : grid),lineWidth:1)
            ctx.draw(Text(dB==0 ? "0" : String(format:"%+d",dB)).font(.system(size:9,design:.monospaced)).foregroundColor(label),
                     at:CGPoint(x:p.minX-6,y:y),anchor:.trailing)
        }
        let marks:[(Double,String)]=[(20,"20"),(50,"50"),(100,"100"),(200,"200"),(500,"500"),(1000,"1k"),
                                     (2000,"2k"),(5000,"5k"),(10000,"10k"),(20000,"20k")]
        for (hz,name) in marks {
            if p.width < 350 && [50.0,200.0,2000.0,10000.0].contains(hz) {continue}
            let x=xFor(hz,p)
            var l=Path();l.move(to:CGPoint(x:x,y:p.minY));l.addLine(to:CGPoint(x:x,y:p.maxY))
            ctx.stroke(l,with:.color(grid),lineWidth:1)
            ctx.draw(Text(name).font(.system(size:9,design:.monospaced)).foregroundColor(label),
                     at:CGPoint(x:x,y:p.maxY+10),anchor:.center)
        }
        for c in refs.sorted() where c != channel && c<8 {
            let other=ChannelCurve(r,c)
            ctx.stroke(line({eqOnly ? other.eq($0) : other.total($0)},p),with:.color(refColors[c].opacity(0.9)),
                       style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round,dash:[5,3]))
        }
        let cur=ChannelCurve(r,channel)
        if !eqOnly && cur.hasCrossover {
            ctx.stroke(line({cur.eq($0)},p),with:.color(Color.white.opacity(0.3)),
                       style:StrokeStyle(lineWidth:1,lineCap:.round,lineJoin:.round))
        }
        let trace=line({eqOnly ? cur.eq($0) : cur.total($0)},p)
        let zero=yFor(0,p)
        var fill=trace
        fill.addLine(to:CGPoint(x:p.maxX,y:zero))
        fill.addLine(to:CGPoint(x:p.minX,y:zero))
        fill.closeSubpath()
        ctx.fill(fill,with:.color(mint.opacity(0.12)))
        ctx.stroke(trace,with:.color(mint),style:StrokeStyle(lineWidth:2.3,lineCap:.round,lineJoin:.round))
        let sx=xFor(Double(r.field(channel,36+band)),p)
        var g=Path();g.move(to:CGPoint(x:sx,y:p.minY));g.addLine(to:CGPoint(x:sx,y:p.maxY))
        ctx.stroke(g,with:.color(mint.opacity(0.42)),style:StrokeStyle(lineWidth:1,dash:[3,4]))
        // Draw the selection last so coincident bands never cover it.
        for i in (0..<31).filter({$0 != band}) + [band] {
            let hz=Double(r.field(channel,36+i))
            let x=xFor(hz,p),y=yFor(eqOnly ? cur.eq(max(20,hz)) : cur.total(max(20,hz)),p)
            let sel=i==band
            let rad:CGFloat=sel ? 6 : 2.5
            let dot=Path(ellipseIn:CGRect(x:x-rad,y:y-rad,width:2*rad,height:2*rad))
            if sel {
                ctx.fill(Path(ellipseIn:CGRect(x:x-12,y:y-12,width:24,height:24)),with:.color(mint.opacity(0.18)))
            }
            ctx.fill(dot,with:.color(sel ? Color.white : mint))
            if sel {ctx.stroke(dot,with:.color(mint),lineWidth:2)}
        }
    }
    private func nearest(_ point:CGPoint,_ p:CGRect)->(Int,CGFloat) {
        let curve=ChannelCurve(r,channel)
        var best=band, distance=CGFloat.infinity
        for i in 0..<31 {
            let hz=max(20,Double(r.field(channel,36+i)))
            let dx=xFor(hz,p)-point.x
            let dy=yFor(eqOnly ? curve.eq(hz) : curve.total(hz),p)-point.y
            let d=dx*dx+dy*dy
            if d<distance || (d==distance && i==band) {distance=d;best=i}
        }
        return (best,distance.squareRoot())
    }
    private func drag(_ e:DragGesture.Value,_ p:CGRect) {
        guard editable,r.draft.indices.contains(channel) else {return}
        if dragBand==nil {
            let (best,distance)=nearest(e.startLocation,p)
            guard distance<=22 else {return}
            dragID=UUID();dragBand=best;band=best;dragOrigin=r.field(channel,best)
        }
        guard let b=dragBand,let o=dragOrigin else {return}
        if !moved {
            guard abs(e.translation.height)>4 else {return}
            moved=true
        }
        let span = CGFloat((maxDB-minDB)*10)
        let v=o-Int((e.translation.height*span/p.height).rounded())
        r.set(channel,b,max(400,min(800,v)),gesture:dragID)
    }
    var body: some View {
        GeometryReader { g in
            let p=plot(g.size)
            let canvas = Canvas { ctx,_ in draw(&ctx,p) }.contentShape(Rectangle())
            if editable {
                canvas.gesture(DragGesture(minimumDistance:0)
                    .onChanged{ e in drag(e,p) }
                    .onEnded{ _ in dragBand=nil;dragOrigin=nil;moved=false })
            } else {
                canvas.onTapGesture { point in
                    if r.draft.indices.contains(channel) {band=nearest(point,p).0}
                }
            }
        }
    }
}

private let ink=Color(red:0.032,green:0.044,blue:0.063)
private let tile=Color(red:0.073,green:0.096,blue:0.126)
private extension View {
    func card()->some View {
        padding(14).frame(maxWidth:.infinity,alignment:.leading)
            .background(tile,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.white.opacity(0.055),lineWidth:1).allowsHitTesting(false))
    }
}
@main
struct GTDStudioApp: App {
    @StateObject private var radio=Radio()
    @Environment(\.scenePhase) private var phase
    private static let checked:Bool = {
        let ok=runGTDTests()==0
        resetSession()
        return ok && Radio.checkPairs() && Radio.checkUndo()
    }()
    var body:some Scene {
        WindowGroup {
            if Self.checked {
                Studio(r:radio).preferredColorScheme(.dark).tint(mint)
                    .onChange(of:phase){ _,state in
                        radio.focusChanged(state == .active)
                        if state == .background && radio.scanning { radio.stop("Scan stopped in background") }
                    }
            } else {
                ContentUnavailableView("Protocol check failed",systemImage:"exclamationmark.triangle",description:Text("Bluetooth has been disabled."))
            }
        }
    }
}
private struct NumberControl:View {
    let title:String
    let unit:String
    let value:Int
    let range:ClosedRange<Int>
    let convert:(Int)->Double
    let inverse:(Double)->Int
    let precision:Int
    var compact=false
    var logarithmic=false
    var wholeHz=false
    let commit:(Int)->Void
    @Environment(\.dynamicTypeSize) private var typeSize
    private func position(_ n:Int)->Double {logarithmic ? log(convert(n)) : Double(n)}
    private func fromPosition(_ x:Double)->Int {logarithmic ? inverse(exp(x)) : Int(x.rounded())}
    private func step(_ direction:Int) {
        if logarithmic && !wholeHz {
            let n=inverse(convert(value)*(direction>0 ? 1.12 : 1/1.12))
            commit(n==value ? value+direction : n)
        } else {commit(value+direction)}
    }
    @State private var sliding:Double?
    @State private var typing=false
    @State private var input=""
    private func show(_ n:Int)->String {String(format:"%.*f",precision,convert(n))}
    private var valid:Int? {
        guard let x=parseNumber(input),x>=convert(range.lowerBound),x<=convert(range.upperBound) else {return nil}
        if wholeHz && Int(input.trimmingCharacters(in:.whitespacesAndNewlines)) == nil {return nil}
        let n=inverse(x)
        return range.contains(n) ? n : nil
    }
    private var readout:String {
        let n=sliding.map{fromPosition($0)} ?? value
        return show(n)+(unit.isEmpty ? "" : " "+unit)
    }
    private var valueButton:some View {
        Button {
            input=show(value);typing=true
        } label:{
            VStack(alignment:.leading,spacing:2){
                Text(title).foregroundStyle(.secondary).font(.caption.weight(.medium))
                HStack(spacing:4) {
                    Text(verbatim:readout).font(.body.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.75)
                    Image(systemName:"pencil").font(.caption2)
                }.foregroundStyle(mint)
            }.frame(maxWidth:.infinity,minHeight:48,alignment:.leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Edit "+title).accessibilityValue(readout)
    }
    private var adjustment:some View {
        HStack(spacing:0){
            Button {step(-1)} label:{Image(systemName:"minus").frame(width:44,height:44).contentShape(Rectangle())}
                .disabled(value<=range.lowerBound).accessibilityLabel("Decrease "+title)
            Slider(value:Binding(get:{sliding ?? position(min(range.upperBound,max(range.lowerBound,value)))},set:{sliding=$0}),
                   in:position(range.lowerBound)...position(range.upperBound),step:logarithmic ? 0.001 : 1,
                   onEditingChanged:{editing in
                if !editing,let d=sliding {sliding=nil;commit(fromPosition(d))}
            }).accessibilityLabel(title).accessibilityValue(readout)
            Button {step(1)} label:{Image(systemName:"plus").frame(width:44,height:44).contentShape(Rectangle())}
                .disabled(value>=range.upperBound).accessibilityLabel("Increase "+title)
        }
    }
    var body:some View {
        Group {
            if compact && typeSize <= .xLarge {
                HStack(spacing:0){valueButton.frame(width:108);adjustment}
            } else {
                VStack(alignment:.leading,spacing:0){valueButton;adjustment}
            }
        }.alert(title,isPresented:$typing){
            TextField(unit.isEmpty ? title : unit,text:$input).keyboardType(wholeHz ? .numberPad : .numbersAndPunctuation)
            Button("Cancel",role:.cancel){}
            Button("Set"){if let n=valid {commit(n)}}.disabled(valid==nil)
        } message:{Text("\(show(range.lowerBound)) to \(show(range.upperBound)) \(unit)"+(wholeHz ? " • whole Hz" : " • nearest supported value"))}
    }
}
private struct Studio:View {
    @ObservedObject var r:Radio
    @State private var page=0
    @State private var details=false
    @State private var compare=false
    @State private var expandedGraph=false
    @Environment(\.scenePhase) private var scenePhase
    @State private var ch=0
    @State private var band=16
    @State private var refs=[Int:Set<Int>]()
    @State private var only=true
    @State private var drag=false
    @State private var importing=false
    @State private var localIndex=1
    @State private var localName=""
    @State private var localAlert=false
    @State private var slotName=""
    @State private var accept=false
    @State private var confirmApply=false
    @State private var disconnect=false
    @State private var advanced=false
    @State private var copied:(gain:Int,q:Int)?
    private func v(_ field:Int)->Int {r.field(ch,field)}
    private var overlay:Set<Int> {refs[ch] ?? []}
    private var state:String {
        if r.masterBusy {return "VOL SYNC"}
        if r.demo {return "DEMO"}
        if r.paused {return "PAUSED"}
        if r.busy || r.memorySlot>0 {return "PRESET"}
        if r.presetPreview {return "REVIEW"}
        if r.livePending>0 {return "SYNC \(r.livePending)"}
        if r.canTune {return "LIVE"}
        return r.connected ? "SYNC" : "OFFLINE"
    }
    private var tuning:Bool {
        r.loaded && (page==1 || page==2) && !r.presetPreview && !r.busy && r.memorySlot==0
    }
    private var header:some View {
        HStack(spacing:4) {
            Button {details=true} label:{
                VStack(alignment:.leading,spacing:1){
                    HStack(spacing:6){
                        Image(systemName:"waveform").foregroundStyle(mint)
                        Text("GTD Studio").font(.headline)
                        Text(state).font(.system(size:10,weight:.bold,design:.rounded))
                            .foregroundStyle(r.demo || r.paused ? Color.orange : mint)
                            .padding(.horizontal,6).padding(.vertical,3).background(panel,in:Capsule())
                    }
                    Text(r.previewMessage.isEmpty ? r.status : r.previewMessage)
                        .font(.caption).foregroundStyle(r.previewMessage.isEmpty ? Color.secondary : Color.orange)
                        .lineLimit(1).truncationMode(.tail)
                }.frame(maxWidth:.infinity,minHeight:48,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Show full device status")
            if tuning {
                Button {r.restoreTune()} label:{Image(systemName:"arrow.uturn.backward").frame(width:44,height:44)}
                    .disabled(!r.canUndoTune).accessibilityLabel("Undo tuning edit")
                Button {r.restoreTune(redo:true)} label:{Image(systemName:"arrow.uturn.forward").frame(width:44,height:44)}
                    .disabled(!r.canRedoTune).accessibilityLabel("Redo tuning edit")
            }
            if r.connected && r.loaded && r.memorySlot==0 && !r.presetPreview && !r.pendingTest {
                Button {if r.paused {r.resumeLive()} else {r.pauseLive()}} label:{
                    Image(systemName:r.paused ? "play.circle.fill" : "pause.circle").font(.title2).frame(width:44,height:44)
                }.disabled(r.masterBusy || r.readingSlot>0 || (r.paused && r.livePending>0))
                .accessibilityLabel(r.paused ? "Resume and sync" : "Pause and discard unsent edits")
            }
        }.padding(.leading,16).padding(.trailing,8).padding(.vertical,3).background(ink)
        .sheet(isPresented:$details){
            NavigationStack {
                List {
                    Section(state){Text(r.status).textSelection(.enabled)}
                    if !r.previewMessage.isEmpty {
                        Section("Tuning message"){
                            Text(r.previewMessage).foregroundStyle(.orange)
                            Button("Dismiss message"){r.previewMessage=""}
                        }
                    }
                    Section("Recent activity"){
                        ForEach(Array(r.events.prefix(8).enumerated()),id:\.offset){entry in
                            Text(entry.element).font(.footnote.monospacedDigit())
                        }
                    }
                }.navigationTitle("Device status").navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.confirmationAction){Button("Done"){details=false}}}
            }.presentationDetents([.medium,.large])
        }
    }
    var body:some View {
        VStack(spacing:0){
            header
            if r.batchSize>0 {
                HStack {
                    ProgressView(value:Double(r.batchDone),total:Double(max(1,r.batchSize)))
                    Text("\(r.batchDone)/\(r.batchSize) verified").font(.caption.monospacedDigit())
                }.padding(.horizontal,16).padding(.bottom,6)
            }
            if r.memorySlot>0 {screen{storePanel}}
            else if r.busy {screen{progress}}
            else if r.presetPreview {screen{review}}
            else {
                TabView(selection:$page){
                    screen{device}.tabItem{Label("Device",systemImage:"antenna.radiowaves.left.and.right")}.tag(0)
                    tuningPage(eq:false)
                        .tabItem{Label("Outputs",systemImage:"slider.horizontal.3")}.tag(1)
                    tuningPage(eq:true)
                        .tabItem{Label("EQ",systemImage:"waveform.path")}.tag(2)
                    screen{if r.loaded {presets} else {offline}}
                        .tabItem{Label("Presets",systemImage:"square.grid.2x2")}.tag(3)
                    screen{log}.tabItem{Label("Log",systemImage:"list.bullet.rectangle")}.tag(4)
                }
            }
        }.background(ink.ignoresSafeArea())
        .onChange(of:r.keepAwake,initial:true){_,busy in UIApplication.shared.isIdleTimerDisabled=busy}
        .onChange(of:r.connected){_,on in if !on {page=0;drag=false;advanced=false;accept=false}}
        .onChange(of:r.awaitingOverwrite){_,on in
            if on {slotName=r.dspNames[r.memorySlot] ?? "";accept=false}
        }
        .onChange(of:r.loaded){_,on in if !on {drag=false;advanced=false}}
        .onChange(of:ch){_,_ in drag=false;advanced=false}
        .onChange(of:page){_,_ in drag=false;advanced=false;expandedGraph=false}
        .onChange(of:scenePhase){_,phase in if phase != .active {drag=false;advanced=false}}
        .onChange(of:r.canTune){_,allowed in if !allowed {drag=false;advanced=false}}
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]){result in
            do {r.importTune(try result.get())} catch {r.previewMessage=error.localizedDescription}
        }
        .alert("Disconnect?",isPresented:$disconnect){
            Button("Cancel",role:.cancel){}
            Button("Disconnect",role:.destructive){r.stop()}
        } message:{Text("Queued edits will be discarded. Already transmitted edits remain on the DSP.")}
    }
    private func screen<Content:View>(@ViewBuilder _ content:()->Content)->some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14){content()}.padding(16).frame(maxWidth:640)
        }.frame(maxWidth:.infinity).background(ink).scrollDismissesKeyboard(.interactively)
    }
    private func tuningPage(eq:Bool)->some View {
        GeometryReader { bounds in
            if r.loaded {
                ScrollView {
                    VStack(spacing:8) {
                        channels
                        if eq {
                            equalizer(height:expandedGraph ? max(250,bounds.size.height-230) : min(290,max(152,bounds.size.height-433)))
                        } else {output.id(ch)}
                    }.padding(.horizontal,12).padding(.bottom,16).frame(maxWidth:640)
                }.frame(maxWidth:.infinity).background(ink).scrollDismissesKeyboard(.interactively)
            } else {screen{offline}}
        }
    }
    private var offline:some View {
        VStack(spacing:15){
            Image(systemName:"waveform").font(.largeTitle).foregroundStyle(mint)
            Text("Waiting for channel data").font(.headline)
            Button("Open Device"){page=0}
        }.frame(maxWidth:.infinity).card()
    }
    private var device:some View {
        Group {
            VStack(alignment:.leading,spacing:14){
                Text("BLAUPUNKT   /   08 OUT").font(.caption2.bold()).tracking(2).foregroundStyle(mint)
                Text("GTD 1608 A").font(.largeTitle.bold())
                HStack(alignment:.center,spacing:4){
                    ForEach(0..<32,id:\.self){i in
                        Capsule().fill(i%5==0 ? Color.white : mint.opacity(0.75))
                            .frame(height:CGFloat(7+abs(sin(Double(i)*0.5)*cos(Double(i)*0.13))*54))
                    }
                }.frame(height:68).accessibilityHidden(true)
                if r.loaded {
                    HStack {
                        Button {page=2} label:{Label("Open EQ",systemImage:"waveform.path").frame(maxWidth:.infinity)}
                            .buttonStyle(.borderedProminent).foregroundStyle(.black)
                        Button {page=1} label:{Label("Outputs",systemImage:"slider.horizontal.3").frame(maxWidth:.infinity)}
                            .buttonStyle(.bordered)
                    }.controlSize(.large)
                    if r.demo {Button("Reset sample tune"){r.revert()}}
                    else {Button("Refresh from DSP"){r.refresh()}.disabled(!r.canManage)}
                } else if r.connected {ProgressView("Synchronizing")}
                else {
                    Button {r.scan()} label:{Label(r.scanning ? "Scan again" : "Scan for DSP",systemImage:"antenna.radiowaves.left.and.right").frame(maxWidth:.infinity)}
                        .buttonStyle(.borderedProminent).foregroundStyle(.black).controlSize(.large)
                    if r.lastDSP != nil && !r.scanning {
                        Button("Reconnect last DSP"){r.reconnectLast()}.frame(minHeight:44)
                    }
                    Button("Explore offline demo"){r.example();page=2}.frame(maxWidth:.infinity,minHeight:44)
                }
                if r.connected || r.demo || r.scanning {
                    Button(r.demo ? "Exit demo" : r.scanning ? "Stop scanning" : "Disconnect",role:.destructive){
                        if r.connected {disconnect=true} else {r.stop();page=0}
                    }
                }
            }.card()
            if !r.connected && !r.demo && !r.scanning {
                Text(r.status).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if r.scanning {
                HStack {ProgressView();Text("Nearby devices").bold()}
                ForEach(r.devices){dev in
                    Button {r.connect(dev)} label:{
                        HStack {Text(dev.name).lineLimit(1);Spacer();Text("\(dev.strength) dBm").font(.caption.monospacedDigit());Image(systemName:"chevron.right")}.card()
                    }
                }
            }
            if !r.connected && !r.demo {
                VStack(alignment:.leading){
                    Toggle("Read six memory names",isOn:$r.labelsOnConnect)
                    Divider()
                    Toggle("Slow BLE timing",isOn:$r.slow)
                }.card()
                Text("Park first. Close other tuners and select only your DSP. Live edits start after synchronization. Keep playback low and the app open during writes.").font(.footnote).foregroundStyle(.secondary)
            }
            if r.loaded {
                Text("Channel overview").font(.headline)
                VStack(spacing:0) {
                    ForEach(0..<8,id:\.self){i in
                        Button {ch=i;page=1} label:{
                            HStack(spacing:10) {
                                Text(String(format:"%02d",i+1)).font(.caption.monospaced().bold()).foregroundStyle(mint)
                                Text(names[i]).foregroundStyle(.white)
                                Spacer()
                                if r.isLinked(i) {Image(systemName:"link").font(.caption).foregroundStyle(.orange)}
                                Text(r.field(i,67)==0 ? "Muted" : db(r.field(i,32))).monospacedDigit()
                                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                            }.font(.subheadline).frame(minHeight:48).contentShape(Rectangle())
                        }
                        if i<7 {Divider()}
                    }
                }.card()
            }
        }
    }

    private func strip(reference:Bool)->some View {
        HStack(spacing:3){
            ForEach(0..<8,id:\.self){i in
                let selected=reference ? overlay.contains(i) : ch==i
                let locked=reference && (i==ch || (r.isLinked(ch) && i==(ch ^ 1)))
                Button {
                    if reference {
                        var set=overlay
                        if !set.insert(i).inserted {set.remove(i)}
                        refs[ch]=set
                    } else {ch=i}
                } label:{
                    Text("\(i+1)").font(.subheadline.bold()).foregroundStyle(selected ? Color.black : Color.white)
                        .frame(maxWidth:.infinity,minHeight:44)
                        .background(selected ? (reference ? refColors[i] : mint) : panel,in:RoundedRectangle(cornerRadius:10))
                }.disabled(locked).opacity(locked ? 0.25 : 1)
                .accessibilityLabel((reference ? "Reference " : "Channel ")+names[i])
                .accessibilityValue(selected ? "Selected" : "")
            }
        }
    }
    private var channels:some View {
        VStack(spacing:3) {
            strip(reference:false)
            HStack(spacing:6){
                Text(names[ch]).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                if v(67)==0 {Image(systemName:"speaker.slash.fill").foregroundStyle(.orange).accessibilityLabel("Muted")}
                Spacer(minLength:0)
                Button {
                    r.togglePair(ch)
                    if r.isLinked(ch) {
                        refs[ch]?.remove(ch ^ 1)
                        refs[ch ^ 1]?.remove(ch)
                    }
                } label:{
                    Label(r.isLinked(ch) ? "Linked \(ch/2*2+1)+\(ch/2*2+2)" : "Link pair",systemImage:"link")
                        .font(.subheadline.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(r.isLinked(ch) ? Color.orange : mint)
                        .frame(minHeight:44)
                }.disabled(!r.canTune || r.livePending>0)
                if page==2 {
                    Button {compare=true} label:{
                        Image(systemName:"square.on.square").frame(width:44,height:44)
                            .overlay(alignment:.topTrailing){
                                if !overlay.isEmpty {Text("\(overlay.count)").font(.caption2.bold()).padding(3).background(tile,in:Circle())}
                            }
                    }.accessibilityLabel("Compare channels")
                }
            }.padding(.leading,4)
        }
    }
    private func gain(_ field:Int)->some View {
        let eq=field<31
        let top=eq ? 800 : (ch<6 ? 600 : 660)
        return NumberControl(title:eq ? "Gain" : "Output gain",unit:"dB",value:v(field),range:(eq ? 400 : 0)...top,
            convert:{Double($0-600)/10},inverse:{600+Int(($0*10).rounded())},precision:1,compact:true){r.set(ch,field,$0)}
    }
    private var output:some View {
        Group {
            VStack(spacing:12){
                MasterVolume(r:r).frame(minHeight:44)
                Divider()
                gain(32)
                Divider()
                NumberControl(title:"Delay",unit:"ms",value:v(31),range:0...960,convert:{Double($0)/48},inverse:{Int(($0*48).rounded())},precision:3,compact:true){r.set(ch,31,$0)}
                Text(String(format:"%d samples   ·   %.1f cm",v(31),Double(v(31))/48*34.3)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Divider()
                Toggle("Mute",isOn:Binding(get:{v(67)==0},set:{r.set(ch,67,$0 ? 0 : 1)}))
                Toggle("Invert polarity · 180°",isOn:Binding(get:{v(33)==1},set:{r.set(ch,33,$0 ? 1 : 0)}))
            }.card().disabled(!r.canTune)
            Text("Crossover").font(.title3.bold())
            VStack(alignment:.leading,spacing:10){
                Text("Changing a high-pass filter can damage tweeters. Confirm speaker limits before editing.").font(.footnote).foregroundStyle(.orange)
                Toggle("Enable filter edits",isOn:$advanced).disabled(!r.canTune)
            }.card()
            crossover(true)
            crossover(false)
        }
    }
    private func crossover(_ high:Bool)->some View {
        let field=high ? 34 : 35
        let family=high ? 68 : 70
        let types=["Linkwitz-Riley","Bessel","Butterworth"]
        return VStack(spacing:4){
            NumberControl(title:high ? "High-pass" : "Low-pass",unit:"Hz",value:v(field),range:20...20000,convert:{Double($0)},inverse:{Int($0.rounded())},precision:0){r.set(ch,field,$0)}
            HStack{Text("Filter");Spacer()
                Picker("Filter",selection:Binding(get:{v(family)},set:{r.set(ch,family,$0)})){
                    ForEach(0..<3,id:\.self){i in Text(types[i]).tag(i)}
                }.labelsHidden()
            }
            HStack{Text("Slope");Spacer()
                Picker("Slope",selection:Binding(get:{v(family+1)},set:{r.set(ch,family+1,$0)})){
                    ForEach(0..<9,id:\.self){i in Text(i==8 ? "Off" : "\(6*(i+1)) dB/oct").tag(i)}
                }.labelsHidden()
            }
        }.card().disabled(!advanced || !r.canTune)
    }
    private var frequency:Double {Double(max(20,v(36+band)))}
    private func response(_ c:Int)->Double {
        let curve=ChannelCurve(r,c)
        return only ? curve.eq(frequency) : curve.total(frequency)
    }
    private var referenceSheet:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    HStack {Text("Reference channels").font(.headline);Spacer();Button("Clear"){refs[ch]=[]}}
                    strip(reference:true)
                    Text("CH\(ch+1)   "+String(format:"%+.1f dB at %.0f Hz",response(ch),frequency))
                        .monospacedDigit().bold()
                    ForEach(overlay.sorted(),id:\.self){i in
                        HStack {
                            Text(names[i])
                            Spacer()
                            Text(String(format:"%+.1f dB    Δ %+.1f",response(i),response(i)-response(ch))).monospacedDigit()
                        }.font(.subheadline).foregroundStyle(refColors[i])
                    }
                    Text("Dashed curves stay visible on the graph. Unlink to compare a paired channel.").font(.footnote).foregroundStyle(.secondary)
                }.padding()
            }.navigationTitle("Compare").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){compare=false}}}
        }.presentationDetents([.medium,.large])
    }
    private var graphTools:some View {
        HStack(spacing:6){
            Menu {
                Picker("Response",selection:$only) {
                    Text("EQ only").tag(true)
                    Text("EQ + crossover").tag(false)
                }
            } label:{
                HStack(spacing:4){
                    Text(only ? "EQ only" : "EQ + crossover").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName:"chevron.down").font(.caption2)
                }.frame(minHeight:44)
            }
            Spacer(minLength:0)
            Button {drag.toggle()} label:{
                Label(drag ? "Drag on" : "Drag off",systemImage:drag ? "lock.open" : "lock")
                    .font(.caption.bold()).foregroundStyle(drag ? Color.orange : Color.secondary)
                    .padding(.horizontal,9).padding(.vertical,6).background(panel,in:Capsule()).frame(minHeight:44)
            }.disabled(!r.canTune).accessibilityLabel(drag ? "Disable live gain dragging" : "Enable live gain dragging")
            Button {expandedGraph.toggle()} label:{
                Image(systemName:expandedGraph ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").frame(width:44,height:44)
            }.accessibilityLabel(expandedGraph ? "Reduce graph" : "Enlarge graph")
        }
    }
    private var bandNavigation:some View {
        HStack(spacing:4){
            Button {band=max(0,band-1)} label:{Image(systemName:"chevron.left").frame(width:44,height:44)}
                .disabled(band==0).accessibilityLabel("Previous band")
            Menu {
                ForEach(0..<31,id:\.self){i in
                    Button {band=i} label:{
                        if i==band {Label("\(i+1) · \(v(36+i)) Hz",systemImage:"checkmark")}
                        else {Text("\(i+1) · \(v(36+i)) Hz")}
                    }
                }
            } label:{
                HStack(spacing:5){
                    Text("Band \(band+1)").bold()
                    Text("/ 31").foregroundStyle(.secondary)
                    Image(systemName:"chevron.down").font(.caption2)
                }.monospacedDigit().frame(minHeight:44)
            }
            Button {band=min(30,band+1)} label:{Image(systemName:"chevron.right").frame(width:44,height:44)}
                .disabled(band==30).accessibilityLabel("Next band")
            Spacer(minLength:0)
            Menu {
                Button("Flat gain"){r.set(ch,band,600)}.disabled(!r.canTune)
                Button("Copy gain and Q"){copied=(v(band),v(72+band))}.disabled(!supportsQ)
                Button("Paste gain and Q"){if let copy=copied {r.pasteBand(ch,band,copy.gain,copy.q)}}
                    .disabled(!r.canTune || !supportsQ || copied==nil)
            } label:{Image(systemName:"ellipsis.circle").font(.title3).frame(width:44,height:44)}
            .accessibilityLabel("Band actions")
        }
    }
    private var gainComparison:some View {
        HStack(spacing:8) {
            Menu {
                Button("Capture A • all EQ gains"){r.captureGains("A")}
                Button("Capture B • all EQ gains"){r.captureGains("B")}
                Divider()
                Button("Restore pre-reset gains • CH1–8"){r.restoreResetBackup()}
                    .disabled(!r.backupAvailable)
            } label:{Label("A/B",systemImage:"slider.horizontal.3")}
            ForEach(["A","B"],id:\.self){slot in
                Button(slot){r.recallGains(slot)}
                    .disabled(r.gainSlots[slot]==nil)
                    .accessibilityLabel("Apply EQ gains "+slot+" to all channels")
            }
        }.disabled(!r.canManage)
    }
    private func equalizer(height:CGFloat)->some View {
        VStack(spacing:8){
            VStack(spacing:0) {
                graphTools
                gainComparison.buttonStyle(.bordered).frame(minHeight:44)
                HStack(spacing:12) {
                    Button(r.isLinked(ch) ? "Reset linked EQ" : "Reset EQ") {r.resetEQ(ch)}
                        .disabled(!r.canResetEQ(ch))
                        .accessibilityHint("Sets the selected output and its linked partner to zero dB. Undo restores the gains.")
                    Button("Reset All EQ") {r.resetEQ()}
                        .disabled(!r.canResetEQ())
                        .accessibilityHint("Sets every EQ gain on all eight outputs to zero dB. Undo restores the gains.")
                }.font(.subheadline.weight(.semibold)).frame(minHeight:44)
                EQGraph(r:r,channel:ch,band:$band,refs:overlay,editable:drag && r.canTune,eqOnly:only)
                    .frame(height:height).id([only,drag,r.canTune,expandedGraph])
                Text("\(v(36+band)) Hz   ·   \(db(v(band)))   ·   Q \(qText(v(72+band)))")
                    .font(.footnote.monospacedDigit().weight(.medium)).foregroundStyle(mint)
                    .lineLimit(1).minimumScaleFactor(0.7).frame(minHeight:30)
            }.padding(.horizontal,10).padding(.bottom,4)
                .background(LinearGradient(colors:[tile,ink],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.white.opacity(0.1)).allowsHitTesting(false))
            VStack(spacing:3){
                bandNavigation
                Divider()
                VStack(spacing:4){
                    NumberControl(title:"Frequency",unit:"Hz",value:v(36+band),range:20...20000,
                        convert:{Double($0)},inverse:{Int($0.rounded())},precision:0,compact:true,logarithmic:true,wholeHz:true){
                            r.setFrequency(ch,band,String($0))
                        }
                    Divider()
                    gain(band)
                    Divider()
                    qEditor
                }.disabled(!r.canTune).id(band)
            }.padding(.horizontal,12).padding(.bottom,10).background(tile,in:RoundedRectangle(cornerRadius:18))
        }.id(ch).sheet(isPresented:$compare){referenceSheet}
    }
    private var supportsQ:Bool {
        (4...295).contains(v(72+band)) && r.draft.indices.contains(ch) && r.draft[ch][band*8+7]==0
    }
    private func qCode(_ value:Double)->Int {
        let i=qValues.indices.min {abs(qValues[$0]-value)<abs(qValues[$1]-value)} ?? 0
        return i+4
    }
    @ViewBuilder private var qEditor:some View {
        let code=v(72+band)
        if supportsQ {
            NumberControl(title:"Q",unit:"",value:295-code,range:0...291,convert:{qValues[291-$0]},
                inverse:{295-qCode($0)},precision:3,compact:true,logarithmic:true,commit:{r.set(ch,72+band,295-$0)}).disabled(!r.canTune)
        } else {Text("Q unavailable for this filter").font(.caption)}
    }
    private var presets:some View {
        Group {
            Text("DSP memories").font(.title2.bold())
            Text("Loading may immediately change all eight outputs. Pause playback before using a memory.").font(.footnote).foregroundStyle(.secondary)
            VStack(spacing:8){
                ForEach(1...6,id:\.self){n in
                    HStack {
                        Text("M\(n)").monospaced().foregroundStyle(mint)
                        Text(r.dspNames[n] ?? "Not read").lineLimit(1)
                        Spacer()
                        Button("Load…"){accept=false;r.inspectMemory(n,load:true)}.buttonStyle(.bordered)
                            .disabled(!r.canManage || r.demo)
                        Button("Save…"){accept=false;r.inspectMemory(n)}.buttonStyle(.bordered)
                            .disabled(!r.canManage || r.demo)
                    }
                    if n<6 {Divider()}
                }
                Button("Refresh names"){r.readLabels()}.disabled(!r.canManage || r.demo)
            }.card()
            Text("Preset files").font(.headline)
            VStack(alignment:.leading,spacing:12){
                HStack{
                    Button("Import JSON"){importing=true}
                    Spacer()
                    Button("Export JSON"){r.exportTune()}
                }.disabled(!r.canManage)
                if let url=r.presetFile {ShareLink(item:url){Label("Share preset",systemImage:"square.and.arrow.up")}}
                if let url=r.backupFile {ShareLink(item:url){Label("Share previous active tune",systemImage:"clock.arrow.circlepath")}}
                Text("Compatible with GTD Studio Mac JSON. Import opens a review before applying to hardware.").font(.footnote).foregroundStyle(.secondary)
            }.card()
            Text("iPhone backups").font(.headline)
            ForEach(1...6,id:\.self){n in
                HStack{
                    Text(r.localSlots[n]?.title ?? "Backup \(n)").lineLimit(1)
                    Spacer()
                    Button("Load"){r.loadSlot(n)}.disabled(r.localSlots[n]==nil)
                    Button("Save"){localIndex=n;localName=r.localSlots[n]?.title ?? "";localAlert=true}
                }.card().disabled(!r.canManage)
            }
        }.onAppear{r.reloadSlots()}
        .alert("Save on iPhone",isPresented:$localAlert){
            TextField("Backup name",text:$localName)
            Button("Cancel",role:.cancel){}
            Button(r.localSlots[localIndex]==nil ? "Save" : "Replace"){
                r.storeSlot(localIndex,title:localName,replace:r.localSlots[localIndex] != nil)
            }
        } message:{Text("Local backup \(localIndex) • all eight channels. No DSP memory will change.")}
    }
    private var storePanel:some View {
        let n=r.memorySlot
        let valid=(1...15).contains(slotName.utf8.count) && slotName.utf8.allSatisfy{(32...126).contains($0)} && slotName==slotName.trimmingCharacters(in:.whitespaces)
        return VStack(alignment:.leading,spacing:16){
            Text("M\(n) · \(r.dspNames[n] ?? "Memory")").font(.title2.bold())
            if r.awaitingOverwrite && r.recalling {
                Text("Experimental recall").font(.headline).foregroundStyle(.orange)
                Text("Loading M\(n) can immediately change levels and crossovers. The app backs up the active outputs first. Keep playback paused and verify tweeter filters before listening.")
                Toggle("Playback is paused and I want to load M\(n)",isOn:$accept)
                Button("Load M\(n)"){r.loadMemory()}.buttonStyle(.borderedProminent).disabled(!accept)
                Button("Cancel"){r.cancelInspection()}
            } else if r.awaitingOverwrite {
                Text("Experimental overwrite").font(.headline).foregroundStyle(.orange)
                Text("This replaces all eight outputs in M\(n). Only the active tune is backed up. A failed transfer may leave a partial slot. Pause audio and keep the app open.")
                TextField("1–15 ASCII characters",text:$slotName).textFieldStyle(.roundedBorder).autocorrectionDisabled()
                Toggle("I have a spare slot or backup and agree to overwrite M\(n)",isOn:$accept)
                Button("Overwrite M\(n)",role:.destructive){r.saveMemory(slotName)}
                    .buttonStyle(.borderedProminent).tint(.red).disabled(!valid || !accept)
                Button("Cancel"){r.cancelInspection()}
            } else {
                ProgressView(value:Double(r.memoryProgress),total:r.recalling ? 26 : 28)
                Text("Keep power connected. Stored settings cannot be independently verified.")
            }
        }.card()
    }
    private var progress:some View {
        VStack(alignment:.leading,spacing:16){
            Text("Applying preset").font(.title2.bold())
            ProgressView(value:Double(r.completed),total:Double(max(1,r.total)))
            Text("\(r.completed) of \(r.total) groups verified")
            Button("Stop after current exchange",role:.destructive){r.cancelQueue()}
        }.card()
    }
    private var review:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Review \(r.changes.count) changes").font(.title2.bold())
            Text("Check tweeter filters and lower playback volume. Completed writes cannot be undone automatically.").foregroundStyle(.orange)
            HStack{
                Button("Discard"){r.revert()}
                Spacer()
                Button("Apply to DSP"){confirmApply=true}.buttonStyle(.borderedProminent).foregroundStyle(.black)
            }
            ForEach(r.changes,id:\.key){item in
                Text(changeText(item)).font(.footnote.monospacedDigit()).card()
            }
        }.confirmationDialog("Apply to all listed channels?",isPresented:$confirmApply,titleVisibility:.visible){
            Button("Send preset",role:.destructive){r.applyChanges()}
        }
    }
    private let filters = ["Linkwitz-Riley","Bessel","Butterworth"]
    func changeText(_ item:Radio.Change)->String {
        let c=item.ch
        let g=item.group
        let fields = g<31 ? [36+g,g,72+g] : g==31 ? [67,33,32,31] : [34,68,69,35,70,71]
        var rows=["CH \(c+1)   \(names[c])"]
        for f in fields {
            let old=Int(valueAt(Int32(c),Int32(f)))
            let new=r.field(c,f)
            if old==new {continue}
            func label(_ x:Int)->String {
                switch f {
                case 0...30:return db(x)
                case 72...102:return "Q "+qText(x)
                case 31:return String(format:"%.3f ms",Double(x)/48)
                case 32:return db(x)
                case 33:return x==0 ? "0°" : "180°"
                case 67:return x==0 ? "Muted" : "On"
                case 68,70:return filters.indices.contains(x) ? filters[x] : "Unknown"
                case 69,71:return x==8 ? "Off" : "\(6*(x+1)) dB/oct"
                default:return "\(x) Hz"
                }
            }
            let titles=[31:"Delay",32:"Gain",33:"Phase",34:"HPF",35:"LPF",67:"Output",68:"HPF type",69:"HPF slope",70:"LPF type",71:"LPF slope"]
            let title=(36...66).contains(f) ? "Band \(g+1) frequency" : (titles[f] ?? "EQ \(r.field(c,g+36)) Hz")
            rows.append("\(title)   \(label(old)) → \(label(new))")
        }
        return rows.joined(separator:"\n")
    }
    private var log:some View {
        LazyVStack(alignment:.leading,spacing:12) {
            Text("Session").font(.title2.bold())
            Button("Export session JSON"){r.save()}
                .disabled(r.livePending>0 || r.busy || r.memorySlot>0 || r.pendingTest || r.masterBusy)
                .buttonStyle(.borderedProminent).foregroundStyle(.black)
            if let url=r.lastExportURL { ShareLink(item:url){Label("Share session log",systemImage:"square.and.arrow.up")} }
            if !r.exportMessage.isEmpty { Text(r.exportMessage).font(.caption) }
            Text("Logs include raw Bluetooth packets and memory names.").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(r.events.enumerated()),id:\.offset){event in Text(event.element).font(.caption.monospaced()).textSelection(.enabled)}
        }
    }
}
private extension Radio.Change {
    var key:Int {ch*33+group}
}


private struct MasterVolume:View {
    @ObservedObject var r:Radio
    @State private var showing=false
    @State private var proposed=0.0
    @State private var grade=0
    @State private var original:Int?
    private var controls:some View {
        VStack(alignment:.leading,spacing:16){
            Text("Master gain & Noise").font(.title2.bold())
            Text("Adjust overall volume without changing individual channel gains.").font(.callout).foregroundStyle(.secondary)
            if let value=r.masterValue {
                HStack {
                    Text("Current").foregroundStyle(.secondary)
                    Spacer()
                    Text("\(value) / 60").font(.title2.bold().monospacedDigit())
                }
                HStack {
                    Button {proposed=max(0,proposed-1)} label:{Image(systemName:"minus").frame(width:44,height:44)}
                    Slider(value:$proposed,in:0...60,step:1).accessibilityLabel("Master volume")
                    Button {proposed=min(60,proposed+1)} label:{Image(systemName:"plus").frame(width:44,height:44)}
                }.disabled(r.masterBusy)
                Button("Apply \(Int(proposed)) / 60"){r.requestVolume(Int(proposed))}
                    .buttonStyle(.borderedProminent)
                    .disabled(!r.canManage || original != value || Int(proposed)==value)
            }
            if let current=r.noiseValue {
                Divider()
                HStack {
                    Text("Noise").font(.headline)
                    Spacer()
                    Text(current==0 ? "Off" : "Grade \(current)").foregroundStyle(.secondary)
                }
                Picker("Noise grade",selection:$grade) {
                    Text("Off").tag(0)
                    ForEach(1...5,id:\.self){i in Text(String(i)).tag(i)}
                }.pickerStyle(.segmented).disabled(!r.canManage)
                Button("Apply Noise"){r.requestVolume(noise:grade)}
                    .buttonStyle(.borderedProminent).disabled(!r.canManage || grade==current)
            } else if r.masterValue != nil {
                Text("Noise grade unavailable").foregroundStyle(.secondary)
            }
            HStack {
                Button("Refresh"){
                    grade=r.noiseValue ?? 0
                    if let current=r.masterValue {proposed=Double(current);original=current}
                    r.requestVolume()
                }.disabled(!r.canManage)
                Spacer()
                Button("Done"){showing=false}
            }
            if r.masterBusy {ProgressView()}
            Text(r.status).font(.caption).foregroundStyle(.secondary)
        }.padding(20)
    }
    var body:some View {
        Button {
            grade=r.noiseValue ?? 0
            original=r.masterValue
            proposed=Double(original ?? 0)
            showing=true
            r.requestVolume()
        } label:{
            HStack {
                Image(systemName:"speaker.wave.2.fill")
                Text("Master gain & Noise").font(.headline)
                Spacer()
                Text(r.masterValue.map{"\($0) / 60"} ?? "VOL").monospacedDigit()
                Image(systemName:"chevron.right").font(.caption)
            }
        }.disabled(!r.loaded || !r.canManage)
        .sheet(isPresented:$showing){ScrollView {controls}.presentationDetents([.large])}
        .onChange(of:r.noiseValue){ _,value in grade=value ?? 0 }
        .onChange(of:r.masterValue){ _,value in
            original=value
            proposed=Double(value ?? 0)
        }
        .onChange(of:r.loaded){ _,loaded in if !loaded {showing=false} }
    }
}


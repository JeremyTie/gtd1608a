import SwiftUI
import Combine
import AppKit

#if !OFFLINE_TESTS
@main
#endif
struct GTDStudio: App {
    @StateObject private var radio = Radio()
    @State private var monitor:Any?
    private func installShortcuts() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [radio] event in
            let flags = event.modifierFlags.intersection([.control,.command,.option,.shift])
            let base = flags.subtracting(.shift)
            guard base == .control || base == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "z",
                  let window = NSApp.keyWindow, window == NSApp.mainWindow,
                  window.attachedSheet == nil, NSApp.modalWindow == nil else { return event }
            let redo = flags.contains(.shift)
            if let editor = window.firstResponder as? NSTextView {
                guard base == .control else { return event }
                if redo { editor.undoManager?.redo() } else { editor.undoManager?.undo() }
                return nil
            }
            guard !event.isARepeat else { return nil }
            if redo ? radio.canRedoTune : radio.canUndoTune { radio.restoreTune(redo:redo) }
            else { NSSound.beep() }
            return nil
        }
    }
    private static let testResult: Int32 = {
        let result = runGTDTests()
        resetSession()
        if result == 0 && (!Radio.checkPairs() || !Radio.checkUndo()) {return -100}
        return result
    }()
    var body: some Scene {
        Window("GTD Studio  •  BLE 0.11.1",id:"studio") {
            Group {
                if Self.testResult == 0 {
                    Studio(r:radio)
                } else {
                    VStack(spacing:16) {
                        Text("Protocol check failed").font(.title)
                        Text(Self.testResult == -100 ? "Offline tuning test failed. Bluetooth is disabled." : "Tests.c line \(Self.testResult). Bluetooth is disabled.")
                        Button("Quit") { NSApp.terminate(nil) }
                    }
                }
            }
                .frame(minWidth:1180,minHeight:760)
                .preferredColorScheme(.dark)
                .onAppear { installShortcuts(); NSApp.setActivationPolicy(.regular); if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps:true) } }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                    radio.focusChanged(false)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    radio.focusChanged(true)
                }
                .onDisappear {
                    if let monitor { NSEvent.removeMonitor(monitor) }
                    monitor = nil
                    radio.stop()
                }
        }.defaultSize(width:1280,height:840)
    }
}
private let mint = Color(red:0.36,green:0.87,blue:0.78)
private let panel = Color(red:0.077,green:0.099,blue:0.129)
private let canvasInk = Color(red:0.033,green:0.045,blue:0.064)
private let names = ["Front left","Front right","Rear left","Rear right","Tweeter L","Tweeter R","Sub input 1","Sub input 2"]
private func db(_ x:Int)->String { String(format:"%+.1f dB",Double(x-600)/10) }

// Wire bandwidth codes 4...295, ordered from narrowest to widest.
let qValues:[Double] = [16.052,14.449,13.137,12.044,11.119,10.326,9.639,9.037,8.507,8.035,7.613,7.233,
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
// Slider and keyboard positions for Q live on a log scale. 292 codes are not evenly spaced in Q.
private func qCodeNear(_ logQ:Double)->Int { EQStep.nearestQCode(exp(logQ),table:qValues) }
private enum BandClip { static var value:(gain:Int,q:Int)? = nil }
private func qText(_ code:Int)->String {
    guard (4...295).contains(code) else {return "N/A"}
    return String(format:"%.3f",qValues[code-4])
}

struct Studio: View {
    @ObservedObject var r: Radio
    @State private var channel = 0
    @State private var band = 16
    @State private var confirm = false
    @State private var references = [Int:Set<Int>]()
    @State private var graphMode = GraphMode.select
    @State private var eqOnly = false
    private var refs:Set<Int> { references[channel] ?? [] }
    private func blockedReference(_ i:Int)->Bool { i == channel || (r.isLinked(channel) && i == (channel ^ 1)) }
    private func toggleReference(_ i:Int) {
        guard !blockedReference(i) else {return}
        var selection = refs
        if selection.contains(i) {selection.remove(i)} else {selection.insert(i)}
        references[channel] = selection
    }
    @State private var expanded=false
    @State private var comparing=false
    @State private var shortcuts=false
    @State private var pendingHz:Double?
    private var shownHz:Int { pendingHz.map {Int(exp($0).rounded())} ?? val(36+band) }
    @State private var logs = false
    @State private var page = 0
    @State private var savingSlot = 0
    @State private var slotTitle = ""
    @State private var slotDialog = false
    private func val(_ f:Int)->Int {r.pendingValue(channel,f) ?? r.field(channel,f)}
    private let filters = ["Linkwitz-Riley","Bessel","Butterworth"]
    private let filterShort = ["LR","Bessel","Butter"]
    private let slopes = ["6","12","18","24","30","36","42","48","Off"]
    var body: some View {
        HStack(spacing:0){
            sidebar
            Divider()
            VStack(alignment:.leading,spacing:10){
                HStack(spacing:10) {
                    connectionState
                    Text(r.status).font(.callout).lineLimit(1).help(r.status)
                    Spacer()
                    Button {shortcuts.toggle()} label:{Image(systemName:"keyboard")}
                        .help("Tuning shortcuts").popover(isPresented:$shortcuts){shortcutList}
                    Button("Session log"){logs.toggle()}.popover(isPresented:$logs){
                        ScrollView {LazyVStack(alignment:.leading,spacing:8){
                            ForEach(Array(r.events.enumerated()),id:\.offset){entry in Text(entry.element).font(.system(.caption,design:.monospaced))}
                        }.padding()}.frame(width:390,height:320)
                    }
                    Button("Export log"){logs=false;r.save()}.disabled(r.masterBusy || r.hasKeyEdit || r.connected && (!r.loaded || r.pendingTest || r.livePending>0 || r.readingSlot>0))
                }
                Divider()
                if r.busy {
                    Spacer()
                    Text("Verifying changes").font(.title2.bold())
                    ProgressView(value:Double(r.completed),total:Double(max(1,r.total)))
                    Text("\(r.completed) of \(r.total) groups verified • already applied changes stay on the DSP.")
                    Button("Stop queue"){r.cancelQueue()}
                    Spacer()
                } else if r.loaded { editor.id(channel) }
                else if r.connected {
                    Spacer()
                    ProgressView().frame(maxWidth:.infinity)
                    Text("Waiting for the DSP").foregroundStyle(.secondary).frame(maxWidth:.infinity)
                    Spacer()
                } else { discovery }
            }.padding(.horizontal,16).padding(.vertical,12).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.background(canvasInk).tint(mint)
        .sheet(isPresented:$confirm){review}
        .studioChange(of:r.connected){_ in confirm=false;slotDialog=false}
        .studioChange(of:channel){_ in graphMode = .select;comparing=false;pendingHz=nil}
        .studioChange(of:page){_ in graphMode = .select;comparing=false}
        .studioChange(of:r.loaded){if !$0 {expanded=false;comparing=false}}
    }
    private var stateLabel:String {
        if r.demo {return "DEMO"}
        if r.paused {return "PAUSED"}
        if r.masterBusy {return "VOL"}
        if r.presetPreview {return "REVIEW"}
        if r.livePending>0 || r.hasKeyEdit {return "SYNC"}
        if r.canTune {return "LIVE"}
        if r.connected {return "SYNC"}
        return r.scanning ? "SCAN" : "OFFLINE"
    }
    private var connectionState:some View {
        let state = stateLabel
        let color:Color = (r.demo || r.paused) ? .orange : ((r.connected || r.scanning) ? mint : .secondary)
        return HStack(spacing:5) {
            Circle().fill(color).frame(width:6,height:6)
            Text(state).font(.caption.bold()).foregroundStyle(color)
        }.frame(width:74,height:24).background(panel,in:Capsule())
    }
    private var shortcutList:some View {
        VStack(alignment:.leading,spacing:12){
            Text("EQ shortcuts").font(.headline)
            LabeledContent("Previous / next band",value:"←   →")
            LabeledContent("Undo / redo",value:"⌘ Z   /   ⇧ ⌘ Z")
            Divider()
            Text("With Edit graph on").foregroundStyle(mint)
            LabeledContent("Adjust gain",value:"↑   ↓")
            LabeledContent("0.5 / 2 dB steps",value:"⌥   /   ⇧")
            LabeledContent("Change Q",value:"[   ]")
            LabeledContent("Enter a value",value:"Return")
            LabeledContent("Flat gain",value:"0")
            Text("Hover over the graph to use the editing keys. Hold Shift while dragging for finer gain control.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.padding(18).frame(width:285)
    }
    private func channelRow(_ i:Int)->some View {
        let selected=page != 2 && channel==i
        let muted=r.loaded && r.field(i,67)==0
        let gain=r.field(i,32)
        let changed=r.changes.contains(where:{$0.ch==i})
        return Button {
            r.flushKeys();channel=i;page=0
        } label:{
            HStack(spacing:8){
                Text(String(format:"%02d",i+1)).font(.system(.callout,design:.monospaced).bold())
                    .foregroundColor(selected ? .black : mint).frame(width:28,height:28)
                    .background(selected ? mint : Color.white.opacity(0.06),in:RoundedRectangle(cornerRadius:8))
                Text(names[i]).font(.callout.weight(.medium)).lineLimit(1)
                Spacer(minLength:0)
                if r.isLinked(i) {Image(systemName:"link").font(.caption2).foregroundStyle(mint)}
                if muted {Image(systemName:"speaker.slash.fill").foregroundStyle(.orange)}
                else if r.loaded {
                    Text(verbatim:String(format:"%+.1f",Double(gain-600)/10)).font(.system(.caption,design:.monospaced))
                        .foregroundStyle(changed || selected ? mint : Color.secondary)
                }
                Circle().fill(changed ? mint : Color.clear).frame(width:5,height:5)
            }.padding(.horizontal,8).frame(height:43)
             .background(selected ? mint.opacity(0.12) : Color.clear,in:RoundedRectangle(cornerRadius:10))
             .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!r.loaded || r.readingSlot>0)
        .help(names[i]+(r.loaded ? "  "+db(gain) : "")+(changed ? " • unverified changes" : ""))
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:7){
            HStack(spacing:10){
                Image(systemName:"waveform").font(.title2.bold()).foregroundColor(.black)
                    .frame(width:36,height:36).background(mint,in:RoundedRectangle(cornerRadius:10))
                VStack(alignment:.leading,spacing:2){
                    Text("GTD Studio").font(.title2.bold())
                    Text("1608 A   /   BLE   0.11.1").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }.padding(.bottom,12)
            MasterVolume(r:r).buttonStyle(.plain).padding(11).background(panel,in:RoundedRectangle(cornerRadius:10))
            Button {r.flushKeys();page=2} label:{
                Label("DSP memories",systemImage:"square.grid.2x2").frame(maxWidth:.infinity,alignment:.leading)
                    .padding(11).background(page==2 ? mint.opacity(0.16) : panel,in:RoundedRectangle(cornerRadius:10))
            }.buttonStyle(.plain).disabled(!r.loaded || r.masterBusy)
            HStack {
                Text("OUTPUTS").tracking(1.2)
                Spacer()
                Text("GAIN  /  dB")
            }.font(.caption.bold()).foregroundStyle(.secondary).padding(.horizontal,7).padding(.top,10)
            VStack(spacing:2) {
                ForEach(0..<8,id:\.self){i in channelRow(i)}
            }
            // The overlay cannot change the size of the editor or the output list.
            Color.clear.frame(maxWidth:.infinity,maxHeight:.infinity)
                .overlay(alignment:.bottomLeading) {
                    if !r.previewMessage.isEmpty || !r.exportMessage.isEmpty {
                        ViewThatFits(in:.vertical) {
                            notices.fixedSize(horizontal:false,vertical:true)
                            ScrollView { notices }.id([r.previewMessage,r.exportMessage])
                        }
                    }
                }
            if r.connected || r.demo || r.scanning {
                Button(r.demo ? "Leave demo" : r.scanning ? "Stop scan" : "Disconnect"){r.stop()}
            } else {
                Button("Scan for DSP"){r.scan()}.buttonStyle(.borderedProminent).foregroundColor(.black)
            }
        }.padding(14).frame(width:232).frame(maxHeight:.infinity).background(Color.white.opacity(0.021))
    }
    private var notices:some View {
        VStack(alignment:.leading,spacing:8) {
            if !r.previewMessage.isEmpty {
                notice(r.previewMessage,export:false)
                    .task(id:r.previewMessage) {
                        guard r.previewMessage == editHint else {return}
                        do { try await Task.sleep(nanoseconds:3_000_000_000) } catch {return}
                        if !Task.isCancelled && r.previewMessage == editHint {r.previewMessage = ""}
                    }
            }
            if !r.exportMessage.isEmpty {
                notice(r.exportMessage,export:true)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func notice(_ message:String,export:Bool)->some View {
        let color:Color = (message == editHint || (export && r.lastExportURL != nil)) ? mint : .orange
        return VStack(alignment:.leading,spacing:5) {
            HStack {
                Image(systemName:export ? "square.and.arrow.up" : "info.circle").foregroundStyle(color)
                Text(export ? "Export" : "Tuning").font(.caption.bold())
                Spacer()
                Button {
                    if export {r.clearExportMessage()} else {r.previewMessage = ""}
                } label: {
                    Image(systemName:"xmark").frame(width:18,height:18).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Dismiss message")
            }
            Text(verbatim:message).font(.callout).fixedSize(horizontal:false,vertical:true)
                .textSelection(.enabled)
            if export && r.lastExportURL != nil {
                Button("Show in Finder"){r.showExport()}.controlSize(.small)
            }
        }.padding(10).background(color.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
    }
    var discovery: some View {
        VStack(alignment:.leading,spacing:18){
            HStack(spacing:24) {
                VStack(alignment:.leading,spacing:12){
                    Text("BLAUPUNKT   /   8 OUTPUTS").tracking(1.5).font(.caption.bold()).foregroundStyle(mint)
                    Text("GTD 1608 A").font(.system(size:34,weight:.bold,design:.rounded))
                    Text("Lower playback volume, close other tuners and unplug the tuning USB before connecting.").foregroundStyle(.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button {r.scan()} label:{
                            Label(r.scanning ? "Scan again" : "Scan for DSP",systemImage:"antenna.radiowaves.left.and.right")
                        }.buttonStyle(.borderedProminent).foregroundColor(.black).keyboardShortcut("s")
                        if r.lastDSP != nil && !r.scanning {Button("Reconnect last DSP"){r.reconnectLast()}}
                        Button("Explore demo"){r.example()}
                    }.controlSize(.large)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Divider().frame(height:145)
                VStack(alignment:.leading,spacing:12) {
                    Text("Connection settings").font(.headline)
                    Toggle("Read DSP names",isOn:$r.labelsOnConnect).help("Reads memory names without recalling presets.")
                    Toggle("60 s idle test",isOn:$r.idleDiagnostic)
                    Toggle("Slow timing",isOn:$r.slow).help("Longer delays for a second test after a timeout.")
                }.frame(width:215,alignment:.leading)
            }.padding(26).background(panel,in:RoundedRectangle(cornerRadius:16))
            HStack(spacing:10) {
                Text("Nearby devices").font(.title3.bold())
                if r.scanning {ProgressView().controlSize(.small)}
            }
            if r.devices.isEmpty || !r.scanning {
                Spacer()
                Image(systemName:"antenna.radiowaves.left.and.right").font(.system(size:36)).foregroundStyle(mint).frame(maxWidth:.infinity)
                Text(r.scanning ? "Looking for Bluetooth devices…" : "Scan to find your DSP, or open Demo to tune offline.")
                    .foregroundStyle(.secondary).frame(maxWidth:.infinity)
                Spacer()
            } else {
                ScrollView {
                    ForEach(r.devices) { d in
                        HStack{
                            VStack(alignment:.leading){Text(d.name).bold();Text(String(d.id.uuidString.prefix(8))).font(.caption.monospaced()).foregroundStyle(.secondary)}
                            Spacer();Text("\(d.strength) dBm").foregroundStyle(.secondary)
                            Button("Connect"){r.connect(d)}
                        }.padding(12).background(panel,in:RoundedRectangle(cornerRadius:10))
                    }
                }
            }
            Text("Select only your own DSP. Live tuning starts after synchronization. Back up your tune before editing.").font(.caption)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }
    var editor:some View {
        VStack(alignment:.leading,spacing:12){
            if page != 2 {
                channelHeader
                HStack(alignment:.top,spacing:14){
                    VStack(alignment:.leading,spacing:8){
                        graphToolbar
                        HStack(spacing:8) {
                            Button(r.isLinked(channel) ? "Reset linked EQ" : "Reset EQ") {r.resetEQ(channel)}
                                .disabled(!r.canResetEQ(channel))
                                .help("Set all 31 gains on this output (and its linked partner) to 0 dB. Undo restores them.")
                            Button("Reset All EQ") {r.resetEQ()}
                                .disabled(!r.canResetEQ())
                                .help("Set all 248 gains on CH1–8 to 0 dB. Lower playback volume first. Undo restores them.")
                            Spacer(minLength:0)
                            gainComparison
                        }.controlSize(.small)
                        EQGraph(r:r,channel:channel,band:$band,refs:refs,editable:r.canTune,eqOnly:eqOnly,mode:graphMode,
                                sliderGain:pendingGain,sliderQ:pendingQ,sliderHz:pendingHz)
                            .id("\(eqOnly)-\(graphMode.rawValue)-\(r.canTune)")
                            .studioChange(of:r.canTune) { if !$0 { graphMode = .select } }
                            .frame(minHeight:230,maxHeight:.infinity)
                            .background(LinearGradient(colors:[panel,canvasInk],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:12))
                        Group {
                            if activeRefs.isEmpty {graphHint}
                            else {ScrollView(.horizontal) {Text(refReadout).font(.caption.monospacedDigit()).fixedSize()}}
                        }.frame(height:23,alignment:.leading)
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                    bandInspector.frame(width:300)
                }.frame(maxHeight:.infinity)
                if !expanded {channelStrip}
            } else {
                presets.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            }
            Divider()
            liveFooter
        }
    }
    var channelHeader:some View {
        HStack(spacing:10) {
            Text("CH \(channel+1)").font(.title.bold()).foregroundStyle(mint)
            Text(names[channel]).font(.title.bold())
            Button {expanded.toggle()} label:{
                Image(systemName:expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
            }.help(expanded ? "Show output and crossover controls" : "Expand EQ graph")
            if r.pendingTest {Label("\(r.remaining)s idle check",systemImage:"timer").monospacedDigit()}
            Spacer()
            Button { r.restoreTune() } label: { Image(systemName:"arrow.uturn.backward") }
                .accessibilityLabel("Undo tuning edit")
                .help("Undo tuning edit (⌃Z or ⌘Z)").disabled(!r.canUndoTune)
            Button { r.restoreTune(redo:true) } label: { Image(systemName:"arrow.uturn.forward") }
                .accessibilityLabel("Redo tuning edit")
                .help("Redo tuning edit (⇧⌃Z or ⇧⌘Z)").disabled(!r.canRedoTune)
            Button { r.set(channel,33,val(33)==0 ? 1 : 0) } label:{
                Label(val(33)==0 ? "Phase 0°" : "Phase 180°",systemImage:"plusminus.circle")
            }.disabled(!r.canTune).help("Polarity. 180° inverts this output.")
            Button {
                r.togglePair(channel)
                if r.isLinked(channel) {
                    references[channel]?.remove(channel ^ 1)
                    references[channel ^ 1]?.remove(channel)
                }
            } label:{
                Label(r.isLinked(channel) ? "Match \(channel/2*2+1) + \(channel/2*2+2)" : "Link pair",systemImage:"link")
            }.disabled(!r.canTune || r.livePending>0)
            .help("Set each edited value equally on both outputs. Linking removes their mutual reference. Wait for pending edits before unlinking.")
            Button {r.set(channel,67,val(67)==0 ? 1 : 0)} label:{
                Label(val(67)==0 ? "Unmute" : "Mute",systemImage:val(67)==0 ? "speaker.slash.fill" : "speaker.wave.2")
                    .foregroundStyle(val(67)==0 ? Color.orange : Color.primary)
            }
                .disabled(!r.canTune)
        }
    }
    var liveFooter:some View {
        HStack(spacing:12){
            if r.presetPreview {
                Text("Preset preview • \(r.changes.count) changed groups").bold()
                Spacer()
                Button("Discard"){r.revert()}
                Button("Review preset"){confirm=true}.disabled(r.demo || !r.canStage)
            } else if r.demo {
                Text("Demo • no Bluetooth writes").foregroundStyle(.orange)
                Spacer()
                Button("Reset demo"){r.revert()}
            } else if r.memorySlot>0 {
                Text(r.awaitingOverwrite ? (r.recalling ? "Review before loading" : "Review before writing") : "DSP memory transfer").foregroundStyle(.secondary)
            } else if r.masterBusy {
                ProgressView().controlSize(.small)
                Text("Synchronizing volume and noise").foregroundStyle(.secondary)
            } else if r.pendingTest || r.readingSlot>0 {
                Text("Reading DSP • controls locked").foregroundStyle(.secondary)
            } else {
                Circle().fill(r.paused ? Color.orange : mint).frame(width:9,height:9)
                if r.paused {
                    Text(r.livePending>0 ? "Pausing after readback" : "Paused • controls locked")
                } else if r.batchSize>0 {
                    ProgressView(value:Double(r.batchDone),total:Double(max(1,r.batchSize))).frame(width:130)
                    Text("\(r.batchDone)/\(r.batchSize) verified").monospacedDigit()
                } else if r.livePending>0 {
                    Text("Live • \(r.livePending) in progress or queued").bold()
                } else {
                    Text("Live • changes go directly to the DSP").foregroundStyle(mint)
                }
                Spacer()
                if r.paused {
                    Button("Resume and sync"){r.resumeLive()}.disabled(r.livePending>0)
                } else {
                    Button("Refresh"){r.refresh()}.disabled(!r.canManage)
                    Button("Pause live"){r.pauseLive()}.help("Discard unsent edits and finish any write in progress")
                }
            }
        }.frame(minHeight:32)
    }
    func tile(_ title:String,_ value:String,_ field:Int,_ note:String)->some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text(title).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack {
                Text(value).font(.title3.monospacedDigit())
                Spacer()
                steps(field)
            }
        }.padding(10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    func entryTile(_ title:String,_ f:Int,unit:String,shown:String,note:String)->some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text(title).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(spacing:6) {
                EntryField(shown:shown,width:92,enabled:r.canTune){enter(f,$0)}
                if !unit.isEmpty {Text(unit).foregroundStyle(.secondary)}
                Spacer()
                steps(f)
            }
            if f==31 {
                ReleaseSlider(value:Double(val(31)),range:0...960,enabled:r.canTune,
                              label:{String(format:"%.3f ms",$0/48)}){apply(31,Int($0.rounded()))}
            } else {
                ReleaseSlider(value:Double(val(32)),range:0...(channel<6 ? 600.0 : 660.0),enabled:r.canTune,
                              label:{db(Int($0.rounded()))}){apply(32,Int($0.rounded()))}
            }
        }.padding(10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    // Typed values and slider releases go through apply, which uses the same
    // r.set path as the buttons. Only the DSP value ranges are enforced.
    private func enter(_ f:Int,_ text:String) {
        guard r.canTune else {return}
        guard let x=parseNumber(text),abs(x)<1000 else {r.previewMessage="Not a valid number";return}
        switch f {
        case 31:
            guard (0.0...20.0).contains(x) else {r.previewMessage="Delay must be 0–20 ms";return}
            apply(31,Int((x*48).rounded()))
        case 32:
            let limit = channel < 6 ? 0.0 : 6.0
            guard x >= -60 && x <= limit else {
                r.previewMessage = channel < 6 ? "Output gain must be -60 to 0 dB" : "Output gain must be -60 to +6 dB"
                return
            }
            apply(32,600 + Int((x*10).rounded()))
        case 0...30:
            guard abs(x) <= 20 else {r.previewMessage="EQ gain must be within ±20 dB";return}
            apply(f,600+Int((x*10).rounded()))
        default: return
        }
    }
    private func enterFreq(_ f:Int,_ text:String) {
        guard r.canTune else {return}
        guard let x=parseNumber(text),abs(x)<100000 else {r.previewMessage="Not a valid number";return}
        let v=Int(x.rounded())
        guard x>=20 && x<=20000 else {r.previewMessage="Frequency must be 20–20000 Hz";return}
        r.set(channel,f,v)
    }
    private func apply(_ f:Int,_ v:Int) {
        guard r.canTune else {return}
        switch f {
        case 31:
            guard v>=0 && v<=960 else {r.previewMessage="Delay must be 0–20 ms";return}
        case 32:
            let top=channel<6 ? 600 : 660
            guard v>=0 && v<=top else {r.previewMessage=String(format:"Output gain must be -60 to %.1f dB",Double(top-600)/10);return}
        case 0...30:
            guard v>=400 && v<=800 else {r.previewMessage="EQ gain must be within ±20 dB";return}
        default: return
        }
        r.set(channel,f,v)
    }
    func steps(_ f:Int)->some View {
        let isFrequency=(36...66).contains(f)
        let maximum = isFrequency ? 20000 : f<31 ? 800 : f==31 ? 960 : f==32 ? (channel<6 ? 600 : 660) : 1
        return HStack(spacing:5) {
            Button {r.nudge(channel,f,-1)} label:{Image(systemName:"minus").frame(width:13)}
                .disabled(val(f)<=(isFrequency ? 20 : f<31 ? 400 : 0))
            Button {r.nudge(channel,f,1)} label:{Image(systemName:"plus").frame(width:13)}
                .disabled(val(f)>=maximum)
        }.disabled(!r.canTune)
    }
    var activeRefs:[Int] {refs.filter{$0 != channel && $0<8}.sorted()}
    var refReadout:String {
        let hz = Double(max(20,shownHz))
        func level(_ c:Int)->Double {
            let curve = c==channel ? ChannelCurve(r,c,band:band,gainRaw:pendingGain,logQ:pendingQ,logHz:pendingHz) : ChannelCurve(r,c)
            return eqOnly ? curve.eq(hz) : curve.total(hz)
        }
        let base = level(channel)
        var parts = [String(format:"Modeled   %.0f Hz   CH%d %+.1f dB",hz,channel+1,base)]
        for c in activeRefs {
            let g = level(c)
            parts.append(String(format:"CH%d %+.1f dB (Δ %+.1f)",c+1,g,g-base))
        }
        return parts.joined(separator:"    ")
    }
    @State private var pendingGain: Double?
    @State private var pendingQ: Double?
    private func copyBand() { r.flushKeys();BandClip.value = (val(band),val(72+band)) }
    private func pasteBand() {
        guard let clip = BandClip.value else {r.previewMessage="Copy a band first";return}
        r.pasteBand(channel,band,clip.gain,clip.q)
    }
    private var frequencyRow:some View {
        VStack(alignment:.leading,spacing:6){
            HStack(spacing:6){
                Text("Frequency").font(.callout.bold())
                Spacer(minLength:0)
                EntryField(shown:String(shownHz),width:84,enabled:r.canTune){
                    r.setFrequency(channel,band,$0)
                }.accessibilityLabel("Band frequency in hertz")
                Text("Hz").foregroundStyle(.secondary)
                steps(36+band)
            }
            ReleaseSlider(value:log(Double(max(20,val(36+band)))),range:log(20.0)...log(20000.0),enabled:r.canTune,
                          label:{String(Int(exp($0).rounded()))+" Hz"},preview:$pendingHz){
                r.setFrequency(channel,band,String(Int(exp($0).rounded())))
            }.accessibilityLabel("Band frequency")
        }.help("Type a whole frequency from 20 to 20000 Hz or use ± for 1 Hz steps. The slider sends on release.")
    }
    private var bandInspector:some View {
        let f = 72+band
        let code = val(f)
        let qOn = r.canTune && r.draft.indices.contains(channel) && (4...295).contains(code) && r.draft[channel][8*band+7] == 0
        return VStack(alignment:.leading,spacing:10) {
            HStack(spacing:6) {
                Button {r.flushKeys();band=max(0,band-1)} label:{Image(systemName:"chevron.left").frame(width:14)}
                    .disabled(band==0).help("Previous band (←)")
                Picker("Band",selection:Binding(get:{band},set:{r.flushKeys();band=$0})) {
                    ForEach(0..<31,id:\.self){i in Text("Band \(i+1) · \(val(36+i)) Hz").tag(i)}
                }.labelsHidden().frame(maxWidth:.infinity).monospacedDigit()
                Button {r.flushKeys();band=min(30,band+1)} label:{Image(systemName:"chevron.right").frame(width:14)}
                    .disabled(band==30).help("Next band (→)")
            }
            Divider()
            frequencyRow
            VStack(alignment:.leading,spacing:6) {
                HStack(spacing:6) {
                    Text("Gain").font(.callout.bold())
                    Spacer()
                    EntryField(shown:String(format:"%+.1f",((pendingGain?.rounded() ?? Double(val(band)))-600)/10),width:84,enabled:r.canTune){enter(band,$0)}
                        .foregroundColor(pendingGain == nil ? .primary : mint)
                        .accessibilityLabel("Band gain in decibels")
                    Text("dB").foregroundStyle(.secondary)
                    steps(band)
                }
                ReleaseSlider(value:Double(val(band)),range:400...800,enabled:r.canTune,
                              label:{String(format:"%+.1f dB",($0-600)/10)},preview:$pendingGain) {
                    apply(band,Int($0.rounded()))
                }.accessibilityLabel("Band gain in decibels")
            }
            qBlock(on:qOn,code:code)
            Text(val(band)==600 ? "At 0 dB, changing Q has no audible effect." : "Lower Q widens the band. Higher Q narrows it.")
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).frame(height:16)
            Divider()
            HStack(spacing:8) {
                Button("Flat"){r.set(channel,band,600)}.disabled(!r.canTune || val(band)==600)
                    .help("Reset this band’s gain to 0 dB (double-click a dot in Edit mode)")
                Button("Copy"){copyBand()}.help("Copy this band’s gain and Q")
                Button("Paste"){pasteBand()}.disabled(!r.canTune).help("Paste the copied gain and Q onto this band")
                Spacer()
            }.controlSize(.small)
            Spacer(minLength:0)
        }
        .padding(14)
        .frame(maxHeight:.infinity,alignment:.top)
        .background(panel,in:RoundedRectangle(cornerRadius:12))
        .id(band).id(r.canTune)
        .onDisappear { pendingGain=nil; pendingQ=nil; pendingHz=nil }
        .studioChange(of:band) { _ in pendingGain=nil; pendingQ=nil; pendingHz=nil }
        .studioChange(of:r.canTune) { _ in pendingGain=nil; pendingQ=nil; pendingHz=nil }
    }
    private func qBlock(on:Bool,code:Int)->some View {
        let f = 72+band
        let lo = log(qValues[291]), hi = log(qValues[0])
        let now = (4...295).contains(code) ? log(qValues[code-4]) : lo
        return VStack(alignment:.leading,spacing:6) {
            HStack(spacing:6) {
                Text("Q").font(.callout.bold())
                Spacer()
                EntryField(shown:qText(pendingQ.map {qCodeNear($0)} ?? code),width:84,enabled:on) { input in
                    guard let x=parseNumber(input), x >= qValues[291], x <= qValues[0] else {
                        r.previewMessage="Q must be 0.429 to 16.052"
                        return
                    }
                    r.set(channel,f,EQStep.nearestQCode(x,table:qValues))
                }
                .foregroundColor(pendingQ == nil ? .primary : mint)
                .accessibilityLabel("Q factor")
                Text("Hz").hidden()
                Button {r.set(channel,f,EQStep.qCode(code,table:qValues,narrower:false,size:.normal))} label:{Image(systemName:"minus").frame(width:13)}
                    .disabled(!on || code>=295).accessibilityLabel("Decrease Q").help("Wider (about 12% per click)")
                Button {r.set(channel,f,EQStep.qCode(code,table:qValues,narrower:true,size:.normal))} label:{Image(systemName:"plus").frame(width:13)}
                    .disabled(!on || code<=4).accessibilityLabel("Increase Q").help("Narrower (about 12% per click)")
            }
            ReleaseSlider(value:now,range:lo...hi,enabled:on,label:{qText(qCodeNear($0))},preview:$pendingQ) {
                r.set(channel,f,qCodeNear($0))
            }.accessibilityLabel("Q, wide to narrow")
        }.id(band+200).help("Left widens the band. Right narrows it. The slider is logarithmic. Return sends the nearest supported Q. Link pair sets the same Q on both channels.")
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
    var graphToolbar:some View {
        HStack(spacing:8){
            graphControls
            Spacer(minLength:0)
            Button {comparing.toggle()} label:{
                Label(activeRefs.isEmpty ? "Compare" : "Compare (\(activeRefs.count))",systemImage:"square.on.square")
            }.popover(isPresented:$comparing){
                VStack(alignment:.leading,spacing:12){
                    Text("Reference channels").font(.headline)
                    referenceChips
                    Text("Select outputs to overlay their curves. Unlink a pair to compare its channels.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.padding(16).frame(width:332)
            }
        }.frame(height:28)
        .onDisappear { graphMode = .select }
        .studioChange(of:graphMode) { _ in
            if r.previewMessage == editHint {r.previewMessage = ""}
        }
    }
    private var graphControls:some View {
        HStack(spacing:14) {
            Toggle(isOn:Binding(get:{graphMode == .drag},set:{graphMode = $0 ? .drag : .select})) {
                Label(graphMode == .drag ? "Editing" : "Edit graph",systemImage:graphMode == .drag ? "lock.open.fill" : "lock.fill")
            }.toggleStyle(.button).fixedSize().disabled(!r.canTune)
            .help("Off: the graph only selects bands. On: drag, arrow keys, scroll and double-click change the DSP live.")
            Picker("Curve",selection:$eqOnly) {
                Text("EQ + crossover").tag(false)
                Text("EQ only").tag(true)
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }.fixedSize()
    }
    var referenceChips:some View {
        HStack(spacing:4) {
            Text("Ref").font(.caption).foregroundStyle(.secondary)
            ForEach(0..<8,id:\.self){ i in
                Button {
                    toggleReference(i)
                } label:{
                    Text("\(i+1)").font(.system(.caption,design:.monospaced).bold()).frame(width:24,height:22)
                        .background(refs.contains(i) && i != channel ? refColors[i] : panel,in:RoundedRectangle(cornerRadius:6))
                        .foregroundColor(refs.contains(i) && i != channel ? .black : .white)
                }.buttonStyle(.plain).disabled(blockedReference(i)).opacity(blockedReference(i) ? 0.3 : 1)
                .help(i == channel ? "Editing this channel" : blockedReference(i) ? "Unlink the pair to use this reference" : names[i])
            }
            Button { references[channel] = [] } label:{Image(systemName:"xmark.circle")}
                .buttonStyle(.plain).disabled(activeRefs.isEmpty).help("Clear references")
        }
    }
    var graphHint:some View {
        let text:String
        if !r.canTune {
            text = "Read-only • connect to a DSP or open Demo to edit"
        } else if graphMode == .select {
            text = "Click a dot or press ← → to pick a band • turn on Edit graph to change values"
        } else {
            text = "↑↓ 0.1 dB (⌥ 0.5 · ⇧ 2) • [ ] Q • scroll on a dot = Q • ⇧-drag fine • double-click = flat • right-click for more • ⏎ type a value"
        }
        return Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
    }
    var channelStrip:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(alignment:.top,spacing:10) {
                entryTile("Output gain",32,unit:"dB",shown:String(format:"%.1f",Double(val(32)-600)/10),
                          note:channel<6 ? "-60 to 0" : "-60 to +6")
                entryTile("Delay",31,unit:"ms",shown:String(format:"%.3f",Double(val(31))/48),
                          note:"\(val(31)) smp • ≈ "+String(format:"%.1f",Double(val(31))/48*34.3)+" cm")
                filterCard(true)
                filterCard(false)
            }.fixedSize(horizontal:false,vertical:true)
            Text("Crossover edits are experimental. Check tweeter limits before adjusting. Sliders send on release.")
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
    func filterCard(_ high:Bool)->some View {
        let f=high ? 34 : 35
        let family=high ? 68 : 70
        let slope=family+1
        let on=r.canTune
        return VStack(alignment:.leading,spacing:6) {
            HStack(spacing:6) {
                Text(high ? "High-pass" : "Low-pass").font(.callout).foregroundStyle(.secondary)
                Spacer()
                EntryField(shown:"\(val(f))",width:76,enabled:on){enterFreq(f,$0)}
                Text("Hz").foregroundStyle(.secondary)
            }
            ReleaseSlider(value:log10(Double(max(20,val(f)))),range:log10(20.0)...log10(20000.0),enabled:on,
                          label:{"\(Int(pow(10.0,$0).rounded())) Hz"}){r.set(channel,f,Int(pow(10.0,$0).rounded()))}
            HStack(spacing:6) {
                Picker("Filter",selection:Binding(get:{val(family)},set:{r.set(channel,family,$0)})){
                    ForEach(0..<3,id:\.self){i in Text(filterShort[i]).tag(i)}
                }.labelsHidden().frame(maxWidth:.infinity).help("Filter family: Linkwitz-Riley (LR), Bessel or Butterworth")
                Picker("Slope",selection:Binding(get:{val(slope)},set:{r.set(channel,slope,$0)})){
                    ForEach(0..<9,id:\.self){i in Text(i==8 ? "Off" : slopes[i]+" dB/oct").tag(i)}
                }.labelsHidden().frame(maxWidth:.infinity)
            }
        }.disabled(!r.canTune).padding(10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
         .background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    @State private var hardwareName = ""
    @State private var overwriteAccepted = false
    private var hardwareSave:some View {
        let n=r.memorySlot
        let valid=(1...15).contains(hardwareName.utf8.count) && hardwareName.utf8.allSatisfy { (32...126).contains($0) } && hardwareName==hardwareName.trimmingCharacters(in:.whitespaces)
        return VStack(alignment:.leading,spacing:14) {
            Text("M\(n)  •  \(r.dspNames[n] ?? "DSP memory")").font(.title2.bold())
            if r.awaitingOverwrite && r.recalling {
                Text("Load M\(n) onto all eight active outputs?").font(.headline)
                Text("Pause playback and lower the volume. Loading can change gain, mute and tweeter crossovers before verification finishes. Check the filters before playing music.").foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                Text("The Mac saves a backup first. Loading clears undo history and channel links. The stored preset is left intact.")
                HStack {
                    Button("Cancel"){ r.cancelInspection() }
                    Spacer()
                    Button("Load M\(n)"){ r.loadMemory() }.buttonStyle(.borderedProminent)
                }
            } else if r.awaitingOverwrite {
                Text("Replace this preset with the current eight outputs? The old slot is not backed up.")
                TextField("New preset name",text:$hardwareName).textFieldStyle(.roundedBorder)
                Text("Use 1–15 ASCII characters. The Mac backs up your current active tune only.").foregroundStyle(.secondary)
                Text("Experimental hardware save. Pause playback and keep the DSP powered. A disconnect can leave the slot partially written. Use a spare slot for the first test.").foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                Toggle("I have a backup or spare slot and agree to overwrite M\(n) on the DSP",isOn:$overwriteAccepted)
                HStack {
                    Button("Cancel"){r.cancelInspection()}
                    Spacer()
                    Button("Overwrite M\(n)",role:.destructive){r.saveMemory(hardwareName)}
                        .disabled(!valid || !overwriteAccepted)
                }
            } else {
                ProgressView(value:Double(r.memoryProgress),total:r.recalling ? 26 : 28)
                Text(r.status)
                Text("Keep the DSP connected. Other controls are locked during this operation.").foregroundStyle(.secondary)
            }
        }.padding(18).background(panel,in:RoundedRectangle(cornerRadius:12))
        .studioChange(of:r.awaitingOverwrite){ ready in
            if ready {
                overwriteAccepted=false
                hardwareName=r.dspNames[n] ?? ""
            }
        }
    }
    var presets:some View {
        VStack(alignment:.leading,spacing:14){
            HStack {
                Text("DSP memories").font(.title.bold())
                Spacer()
                Text("6 onboard memories").foregroundStyle(mint)
            }
            if r.memorySlot>0 {hardwareSave} else {
            Text("Load activates a stored tune. Save replaces the selected DSP memory.").foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10){
                ForEach(1...6,id:\.self){ n in
                    HStack {
                        Text("M\(n)").bold().foregroundStyle(mint)
                        Text(r.dspNames[n] ?? (r.readingSlot == n ? "Reading…" : "Name unavailable")).lineLimit(1)
                        Spacer()
                        Button("Load…"){
                            r.inspectMemory(n,load:true)
                        }.disabled(!r.canManage || r.demo || !r.changes.isEmpty)
                        Button("Save…"){
                            overwriteAccepted=false
                            hardwareName=""
                            r.inspectMemory(n)
                        }.disabled(!r.canManage || r.demo || !r.changes.isEmpty)
                    }.padding(12).background(panel,in:RoundedRectangle(cornerRadius:8))
                }
            }
            DisclosureGroup("Mac backups • independent of DSP memories") {
                ScrollView {
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8){
                        ForEach(1...6,id:\.self){ n in slotCard(n) }
                    }
                }.frame(height:180)
            }
            HStack {
                Button(r.readingSlot>0 ? "Reading \(r.readingSlot)/6…" : "Read names"){r.readLabels()}
                    .disabled(!r.canManage || r.demo || !r.changes.isEmpty)
                Spacer()
                Button("Backups"){r.showBackups()}
                Button("Import JSON…"){r.openPreset()}.disabled(!r.canManage || !r.changes.isEmpty)
                Button("Export preset…"){r.savePreset()}.disabled(!r.canManage)
            }
            if r.demo {Text("Demo • Mac slots and DSP queries are locked.").font(.caption)}
            else if r.pendingTest {Text("Waiting for idle check • \(r.remaining)s").font(.caption)}
            }
        }.onAppear {r.reloadSlots()}
        .sheet(isPresented:$slotDialog){
            VStack(alignment:.leading,spacing:16){
                Text("Save CH1–8 to Mac slot \(savingSlot)").font(.title2.bold())
                TextField("Preset name",text:$slotTitle)
                if let old=r.localSlots[savingSlot] {
                    Text("This will replace “\(old.title)” on this Mac.").foregroundStyle(.orange)
                }
                Text("Saves all eight outputs. No hardware memory will change.")
                HStack {
                    Button("Cancel"){slotDialog=false}.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(r.localSlots[savingSlot] == nil ? "Save" : "Replace Mac slot"){
                        r.storeSlot(savingSlot,title:slotTitle,replace:r.localSlots[savingSlot] != nil)
                        slotDialog=false
                    }.disabled(!r.canManage)
                }
            }.padding(24).frame(width:430)
        }
    }
    func slotCard(_ n:Int)->some View {
        let entry=r.localSlots[n]
        return VStack(alignment:.leading,spacing:6){
            HStack {
                Text("Mac \(n)").bold().foregroundStyle(mint)
                Text(entry?.title ?? "Empty Mac slot").bold().lineLimit(1)
                Spacer()
                Button("Preview"){r.loadSlot(n)}.disabled(entry==nil || !r.changes.isEmpty)
                Button("Save…"){
                    savingSlot=n;slotTitle=entry?.title ?? "Preset \(n)"
                    slotDialog=true
                }
            }
            if let value=entry {Text(value.saved.formatted(date:.abbreviated,time:.shortened)).font(.caption)}
            else {Text("No saved preset").font(.caption).foregroundStyle(.secondary)}
        }.padding(12).background(panel,in:RoundedRectangle(cornerRadius:12)).disabled(!r.canManage || r.demo)
    }
    var review:some View {
        let changes=r.changes
        return VStack(alignment:.leading,spacing:14){
            Text("Preset • \(changes.count) changed groups").font(.title.bold())
            Text("Pause playback, lower volume and save a backup first. Each group is verified separately. Stopping cannot undo completed writes. Mute and crossover writes are experimental.").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment:.leading,spacing:12){
                    ForEach(changes.indices,id:\.self){i in
                        let item=changes[i]
                        Text(description(item)).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                        Divider()
                    }
                }
            }
            HStack {
                Button("Back"){confirm=false}.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Load preset onto DSP"){confirm=false;r.applyChanges()}
                    .buttonStyle(.borderedProminent).foregroundColor(.black)
                    .disabled(r.demo || !r.canStage || changes.isEmpty)
            }
        }.padding(24).frame(width:560,height:470)
    }
    func description(_ item:Radio.Change)->String {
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
}

private let refColors:[Color] = [
    Color(red:1.00,green:0.62,blue:0.26),Color(red:0.45,green:0.65,blue:1.00),
    Color(red:1.00,green:0.45,blue:0.55),Color(red:0.78,green:0.60,blue:1.00),
    Color(red:1.00,green:0.86,blue:0.35),Color(red:0.40,green:0.85,blue:1.00),
    Color(red:0.70,green:0.90,blue:0.40),Color(red:0.92,green:0.92,blue:0.92)]

func parseNumber(_ s:String)->Double? {
    let t=s.replacingOccurrences(of:",",with:".")
        .trimmingCharacters(in:.whitespacesAndNewlines)
        .replacingOccurrences(of:"−",with:"-")
    guard t.allSatisfy({ "0123456789.-+".contains($0) }), let value=Double(t),value.isFinite else {return nil}
    return value
}

// Slider that shows the pending value while dragging and sends once on release,
// so a click or fast drag cannot push a stream of large steps to the DSP.
private struct ReleaseSlider: View {
    let value:Double
    let range:ClosedRange<Double>
    let enabled:Bool
    let label:(Double)->String
    var preview: Binding<Double?>? = nil
    let commit:(Double)->Void
    @State private var drag:Double?
    var body: some View {
        let pending:String = drag==nil ? "" : "→ "+label(drag ?? 0)
        return HStack(spacing:8) {
            Slider(value:Binding(get:{drag ?? min(max(value,range.lowerBound),range.upperBound)},set:{drag=$0;preview?.wrappedValue=$0}),
                   in:range,onEditingChanged:{ editing in
                       if !editing,let d=drag {drag=nil;preview?.wrappedValue=nil;commit(d)}
                   })
                .disabled(!enabled)
            if preview == nil {
                Text(pending).font(.caption.monospacedDigit()).foregroundStyle(mint)
                    .frame(width:88,alignment:.leading)
            }
        }
    }
}

// Text box that only sends on Return. Clicking away restores the real value.
private struct EntryField: View {
    let shown:String
    let width:CGFloat
    let enabled:Bool
    var autofocus = false
    let commit:(String)->Void
    @State private var text=""
    @FocusState private var focused:Bool
    var body: some View {
        TextField("",text:$text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .font(.title3.monospacedDigit())
            .frame(width:width)
            .focused($focused)
            .disabled(!enabled)
            .onAppear{text=shown;if autofocus {DispatchQueue.main.async{focused=true}}}
            .studioChange(of:shown){text=$0}
            .studioChange(of:focused){if !$0 {text=shown}}
            .onExitCommand{text=shown;focused=false}
            .onSubmit{guard enabled else {return};commit(text);text=shown;focused=false}
    }
}

// ---- Modeled response: EQ curve plus crossover filters -------------------
// Crossover shapes use textbook models: Butterworth, Linkwitz-Riley (two
// Butterworths of half the order, -6 dB at the corner) and Bessel (scaled to
// -3 dB at the corner). The DSP's own filters may differ in detail.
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
struct ChannelCurve {
    private let peaks:[Peak]
    let hpf:(fc:Int,family:Int,slope:Int)
    let lpf:(fc:Int,family:Int,slope:Int)
    init(_ r:Radio,_ c:Int, band:Int? = nil, gainRaw:Double? = nil, logQ:Double? = nil, logHz:Double? = nil) {
        var bands = [Peak]()
        for i in 0..<31 {
            let raw = (i == band ? gainRaw : nil).map { Int($0.rounded()) } ?? r.field(c,i)
            let gain = Double(raw-600)/10
            let code = (i == band ? logQ : nil).map(qCodeNear) ?? r.field(c,72+i)
            let hz = (i == band ? logHz : nil).map {exp($0).rounded()} ?? Double(r.field(c,36+i))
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

private let editHint = "Turn on Edit graph to adjust gain or Q."

private struct EQGraph: View {
    @ObservedObject var r:Radio
    let channel:Int
    @Binding var band:Int
    let refs:Set<Int>
    let editable:Bool
    let eqOnly:Bool
    let mode: GraphMode
    let sliderGain:Double?
    let sliderQ:Double?
    let sliderHz:Double?
    private func frequencyFor(_ i:Int)->Int {
        if i==band,let sliderHz {return Int(exp(sliderHz).rounded())}
        return r.field(channel,36+i)
    }
    private var pendingGain:Double? {sliderGain ?? r.pendingValue(channel,band).map {Double($0)}}
    private var pendingQ:Double? {sliderQ ?? r.pendingValue(channel,band+72).map {log(qValues[$0-4])}}
    @State private var pointer: CGPoint?
    @State private var gesture: EQDrag?
    @GestureState private var tracking = false
    @State private var nudger = KeyNudger()
    @State private var quickEdit = false
    @State private var focusQ = false
    @State private var graphFocus = GraphFocus()
    private func point(_ i:Int,_ curve:ChannelCurve,_ p:CGRect) -> CGPoint {
        let hz = max(20,Double(frequencyFor(i)))
        return CGPoint(x:xFor(hz,p),y:yFor(eqOnly ? curve.eq(hz) : curve.total(hz),p))
    }
    private let left:CGFloat=36,right:CGFloat=20,top:CGFloat=14,bottom:CGFloat=26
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
    private func draw(_ ctx:inout GraphicsContext,_ p:CGRect,_ cur:ChannelCurve) {
        let grid=Color.white.opacity(0.08),label=Color.white.opacity(0.45)
        for dB in stride(from:Int(minDB),through:20,by:eqOnly ? 5 : 10) {
            let y=yFor(Double(dB),p)
            var l=Path();l.move(to:CGPoint(x:p.minX,y:y));l.addLine(to:CGPoint(x:p.maxX,y:y))
            ctx.stroke(l,with:.color(dB==0 ? Color.white.opacity(0.28) : grid),lineWidth:1)
            ctx.draw(Text(dB==0 ? "0" : String(format:"%+d",dB)).font(.system(size:10,design:.monospaced)).foregroundColor(label),
                     at:CGPoint(x:p.minX-6,y:y),anchor:.trailing)
        }
        let marks:[(Double,String)]=[(20,"20"),(50,"50"),(100,"100"),(200,"200"),(500,"500"),(1000,"1k"),
                                     (2000,"2k"),(5000,"5k"),(10000,"10k"),(20000,"20k")]
        for (hz,name) in marks {
            let x=xFor(hz,p)
            var l=Path();l.move(to:CGPoint(x:x,y:p.minY));l.addLine(to:CGPoint(x:x,y:p.maxY))
            ctx.stroke(l,with:.color(grid),lineWidth:1)
            ctx.draw(Text(name).font(.system(size:10,design:.monospaced)).foregroundColor(label),
                     at:CGPoint(x:x,y:p.maxY+10),anchor:.center)
        }
        for c in refs.sorted() where c != channel && c<8 {
            let other=ChannelCurve(r,c)
            ctx.stroke(line({eqOnly ? other.eq($0) : other.total($0)},p),with:.color(refColors[c].opacity(0.9)),
                       style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round,dash:[5,3]))
        }
        if !eqOnly && cur.hasCrossover {
            ctx.stroke(line({cur.eq($0)},p),with:.color(Color.white.opacity(0.3)),
                       style:StrokeStyle(lineWidth:1,lineCap:.round,lineJoin:.round))
        }
        let trace=line({eqOnly ? cur.eq($0) : cur.total($0)},p)
        var shade=trace
        let zero=yFor(0,p)
        shade.addLine(to:CGPoint(x:p.maxX,y:zero))
        shade.addLine(to:CGPoint(x:p.minX,y:zero))
        shade.closeSubpath()
        ctx.fill(shade,with:.color(mint.opacity(0.105)))
        ctx.stroke(trace,with:.color(mint),
                   style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round))
        let sx=xFor(Double(frequencyFor(band)),p)
        var g=Path();g.move(to:CGPoint(x:sx,y:p.minY));g.addLine(to:CGPoint(x:sx,y:p.maxY))
        ctx.stroke(g,with:.color(mint.opacity(0.46)),style:StrokeStyle(lineWidth:1,dash:[4,4]))
        let centers = (0..<31).map { point($0,cur,p) }
        for i in (0..<31).filter({ $0 != band }) + [band] {
            let center = centers[i]
            let x=center.x, y=center.y
            let sel=i==band
            let rad:CGFloat=sel ? 6 : 2.5
            let dot=Path(ellipseIn:CGRect(x:x-rad,y:y-rad,width:2*rad,height:2*rad))
            ctx.fill(dot,with:.color(sel ? Color.white : mint))
            if sel {ctx.stroke(dot,with:.color(mint),lineWidth:2)}
        }
        let hovered = pointer.flatMap { EQDrag.hit(points:centers,start:$0,selected:band) }
        let previewing = pendingGain != nil || pendingQ != nil || sliderHz != nil
        let i = gesture?.band ?? (previewing ? band : hovered ?? band)
        let dot = centers[i]
        let ring = CGRect(x:dot.x-7,y:dot.y-7,width:14,height:14)
        ctx.fill(Path(ellipseIn:ring.insetBy(dx:-5,dy:-5)),with:.color(mint.opacity(0.18)))
        ctx.stroke(Path(ellipseIn:ring),with:.color(.white),lineWidth:1)
        let gain = pendingGain.map { Int($0.rounded()) } ?? r.field(channel,i)
        let q = pendingQ.map { qCodeNear($0) } ?? r.field(channel,72+i)
        let prefix = i == band ? "" : "Hover  "
        let hz = String(frequencyFor(i))
        let gainText = String(format:"%+.1f dB",Double(gain-600)/10)
        let pairText = r.isLinked(channel) ? "  ·  pair" : ""
        var frequency = prefix + hz + " Hz  ·  " + gainText
        frequency += "  ·  Q " + qText(q) + pairText
        let text = ctx.resolve(Text(verbatim:frequency).font(.system(size:12,weight:.semibold,design:.monospaced)).foregroundColor(.white))
        // Reserve room for the widest supported frequency, gain and Q.
        let sample = ctx.resolve(Text(verbatim:"20000 Hz  ·  +20.0 dB  ·  Q 16.052" + pairText)
            .font(.system(size:12,weight:.semibold,design:.monospaced)))
        let width = ceil((i == band ? sample : text).measure(in:CGSize(width:400,height:24)).width) + 16
        let box = eqLabelBox(plot:p,dot:dot,centers:centers,width:width)
        let bubble = Path(roundedRect:box,cornerRadius:6)
        ctx.fill(bubble,with:.color(.black.opacity(0.92)))
        ctx.stroke(bubble,with:.color(mint.opacity(0.8)),lineWidth:1)
        ctx.draw(text,at:CGPoint(x:box.midX,y:box.midY),anchor:.center)
    }
    private var displayCurve:ChannelCurve {
        ChannelCurve(r,channel,band:band,gainRaw:pendingGain,logQ:pendingQ,logHz:sliderHz)
    }
    private func allPoints(_ p:CGRect)->[CGPoint] {
        let curve = displayCurve
        return (0..<31).map { point($0,curve,p) }
    }
    private func qEditable(_ b:Int)->Bool {
        r.draft.indices.contains(channel) && (4...295).contains(r.field(channel,72+b)) && r.draft[channel][8*b+7] == 0
    }
    private func drag(_ e:DragGesture.Value,_ p:CGRect) {
        if gesture == nil {
            flush()
            guard let hit = EQDrag(points:allPoints(p),start:e.startLocation,selected:band,mode:mode,
                                   gain:{r.field(channel,$0)}) else {return}
            if let target = graphFocus.view { target.window?.makeFirstResponder(target) }
            gesture = hit
            band = hit.band
            // Double-click resets the band to flat as its own undo step.
            if editable && mode == .drag && (NSApp.currentEvent?.clickCount ?? 1) >= 2 {
                nudger.suppressDrag = true
                r.set(channel,hit.band,600)
                return
            }
        }
        guard editable, !nudger.suppressDrag, var active = gesture,
              let value = active.target(dy:e.translation.height,height:p.height,span:maxDB-minDB,
                                        fine:NSEvent.modifierFlags.contains(.shift)) else {return}
        gesture = active
        r.set(channel,active.band,value,gesture:active.id)
    }

    // ---- keyboard, scroll and context menu -------------------------------------
    // Keyboard and scroll edits only show a preview first. The write goes out after a short
    // pause, and a burst of presses is one undo step. This keeps BLE traffic low.
    private func flush() { r.flushKeys() }
    private func select(_ i:Int) {
        flush()
        band = min(max(i,0),30)
    }
    private func hintEdit() {
        if r.previewMessage.isEmpty { r.previewMessage = editHint }
    }
    private func nudgeGain(up:Bool,size:EQStep.Size) {
        let b = band
        nudger.begin(band:b)
        let base = pendingGain.map { Int($0.rounded()) } ?? r.field(channel,b)
        let next = EQStep.gain(base,up:up,size:size)
        if up && next == base && base >= EQStep.keyboardCeiling {
            r.previewMessage = "Keyboard boost stops at +6 dB • type a value or drag to go higher"
        }
        if next != base {r.stageKey(channel,b,gain:next,id:nudger.gestureID)}
    }
    private func nudgeQ(narrower:Bool,size:EQStep.Size) {
        let b = band
        guard qEditable(b) else { r.previewMessage = "Q cannot be edited for this band"; return }
        nudger.begin(band:b)
        let base = pendingQ.map { qCodeNear($0) } ?? r.field(channel,72+b)
        let next = EQStep.qCode(base,table:qValues,narrower:narrower,size:size)
        if next != base {r.stageKey(channel,b,q:next,id:nudger.gestureID)}
    }
    private func makeFlat() {
        flush()
        r.set(channel,band,600)
    }
    private func handleKey(_ e:NSEvent)->Bool {
        let mods = e.modifierFlags.intersection([.command,.control,.option,.shift])
        guard !mods.contains(.command), !mods.contains(.control) else {return false}   // leave ⌘Z and friends alone
        let size = EQStep.size(option:mods.contains(.option),shift:mods.contains(.shift))
        let canEdit = editable && mode == .drag
        switch e.keyCode {
        case 123: select(band-1); return true
        case 124: select(band+1); return true
        case 126,125:
            guard canEdit else {hintEdit();return true}
            nudgeGain(up:e.keyCode == 126,size:size)
            return true
        case 51,117:
            guard !e.isARepeat else {return true}
            guard canEdit else {hintEdit();return true}
            makeFlat()
            return true
        case 36,76:
            guard !e.isARepeat else {return true}
            guard canEdit else {hintEdit();return true}
            flush()
            focusQ = false; quickEdit = true
            return true
        default: break
        }
        switch e.charactersIgnoringModifiers ?? "" {
        case "[","{","]","}":
            guard canEdit else {hintEdit();return true}
            let narrower = ["]","}"].contains(e.charactersIgnoringModifiers ?? "")
            nudgeQ(narrower:narrower,size:size)
            return true
        case "0":
            guard !e.isARepeat, mods.isEmpty else {return false}
            guard canEdit else {hintEdit();return true}
            makeFlat()
            return true
        default: return false
        }
    }
    private func handleScroll(_ e:NSEvent,_ p:CGRect)->Bool {
        guard editable, mode == .drag, let loc = pointer,
              let hit = EQDrag.hit(points:allPoints(p),start:loc,selected:band) else {return false}
        if e.momentumPhase != [] {return true}
        var d = Double(e.scrollingDeltaY)
        if e.isDirectionInvertedFromDevice { d = -d }
        nudger.scrollAccum += d
        let unit = e.hasPreciseScrollingDeltas ? 16.0 : 1.0
        let steps = Int(nudger.scrollAccum / unit)
        guard steps != 0 else {return true}
        nudger.scrollAccum -= Double(steps) * unit
        if hit != band { flush(); band = hit }
        let size = EQStep.size(option:e.modifierFlags.contains(.option),shift:e.modifierFlags.contains(.shift))
        for _ in 0..<min(abs(steps),6) { nudgeQ(narrower:steps > 0,size:size) }
        return true
    }
    private func showMenu(_ event:NSEvent,_ p:CGRect)->Bool {
        guard let loc = pointer, let view = event.window?.contentView,
              let hit = EQDrag.hit(points:allPoints(p),start:loc,selected:band) else {return false}
        flush()
        band = hit
        let b = hit
        let gain = r.field(channel,b), q = r.field(channel,72+b)
        let canEdit = editable && mode == .drag
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = "Band \(b+1) · \(r.field(channel,36+b)) Hz · " + String(format:"%+.1f dB",Double(gain-600)/10) + " · Q " + qText(q)
        let header = NSMenuItem(title:title,action:nil,keyEquivalent:"")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        func add(_ title:String,enabled:Bool = true,_ run:@escaping ()->Void) {
            let action = MenuAction(run)
            let item = NSMenuItem(title:title,action:#selector(MenuAction.fire),keyEquivalent:"")
            item.target = action
            item.representedObject = action      // the menu item does not retain its target
            item.isEnabled = enabled
            menu.addItem(item)
        }
        if editable && !canEdit {
            add("Turn on Edit graph to change values",enabled:false){}
        }
        add("Set gain…",enabled:canEdit){ focusQ = false; quickEdit = true }
        add("Set Q…",enabled:canEdit && qEditable(b)){ focusQ = true; quickEdit = true }
        add("Flat band (0 dB)",enabled:canEdit && gain != 600){ r.set(channel,b,600) }
        menu.addItem(.separator())
        add("Copy band settings"){ BandClip.value = (gain,q) }
        add("Paste band settings",enabled:canEdit && BandClip.value != nil){
            if let clip = BandClip.value { r.pasteBand(channel,b,clip.gain,clip.q) }
        }
        NSMenu.popUpContextMenu(menu,with:event,for:view)
        return true
    }
    private func updateCursor(_ loc:CGPoint,_ p:CGRect) {
        if EQDrag.hit(points:allPoints(p),start:loc,selected:band) != nil {
            (editable && mode == .drag ? NSCursor.resizeUpDown : NSCursor.pointingHand).set()
        } else {
            NSCursor.arrow.set()
        }
    }

    // ---- typed entry popover (Return, or right-click → Set gain / Set Q) ----------
    private func quickRect(_ p:CGRect)->CGRect {
        let c = point(band,ChannelCurve(r,channel),p)
        return CGRect(x:c.x-8,y:c.y-8,width:16,height:16)
    }
    private func commitGain(_ text:String,_ b:Int) {
        defer { graphFocus.submitted = true; quickEdit = false }
        guard editable, let x = parseNumber(text) else {r.previewMessage = "Not a valid number";return}
        guard abs(x) <= 20 else {r.previewMessage = "EQ gain must be within ±20 dB";return}
        r.set(channel,b,600+Int((x*10).rounded()))
    }
    private func commitQ(_ text:String,_ b:Int) {
        defer { graphFocus.submitted = true; quickEdit = false }
        guard editable, qEditable(b), let x = parseNumber(text), x >= qValues[291], x <= qValues[0] else {
            r.previewMessage = "Q must be 0.429 to 16.052"
            return
        }
        r.set(channel,72+b,EQStep.nearestQCode(x,table:qValues))
    }
    private var quickEditor:some View {
        let b = band
        let code = r.field(channel,72+b)
        return VStack(alignment:.leading,spacing:10) {
            Text(verbatim:"Band \(b+1) · \(r.field(channel,36+b)) Hz").font(.headline)
            HStack(spacing:8) {
                Text("Freq").frame(width:34,alignment:.leading)
                EntryField(shown:String(r.field(channel,36+b)),width:84,enabled:editable){
                    r.setFrequency(channel,b,$0)
                    graphFocus.submitted=true
                    quickEdit=false
                }
                Text("Hz").foregroundStyle(.secondary)
            }
            HStack(spacing:8) {
                Text("Gain").frame(width:34,alignment:.leading)
                EntryField(shown:String(format:"%+.1f",Double(r.field(channel,b)-600)/10),width:84,enabled:editable,autofocus:!focusQ){ commitGain($0,b) }
                Text("dB").foregroundStyle(.secondary)
            }
            HStack(spacing:8) {
                Text("Q").frame(width:34,alignment:.leading)
                EntryField(shown:qText(code),width:84,enabled:editable && qEditable(b),autofocus:focusQ){ commitQ($0,b) }
            }
            Text("Return applies • Esc closes").font(.caption).foregroundStyle(.secondary)
        }.padding(14)
    }
    var body: some View {
        GeometryReader { g in
            let p=plot(g.size)
            let curve = displayCurve
            Canvas { ctx,_ in draw(&ctx,p,curve) }
                .contentShape(Rectangle())
                .onContinuousHover(coordinateSpace:.local) { phase in
                    switch phase {
                    case .active(let location):
                        pointer = location
                        updateCursor(location,p)
                    case .ended:
                        pointer = nil
                        NSCursor.arrow.set()
                    }
                }
                .gesture(DragGesture(minimumDistance:0)
                    .updating($tracking) { _,state,_ in state = true }
                    .onChanged{ e in drag(e,p) }
                    .onEnded{ _ in gesture=nil; nudger.suppressDrag=false })
                .studioChange(of:tracking) { if !$0 { gesture=nil; nudger.suppressDrag=false } }
                .background(KeyCatcher(focus:graphFocus, hovering:pointer != nil, editing:quickEdit,
                                       onKey:{ handleKey($0) },
                                       onScroll:{ handleScroll($0,p) },
                                       onRightClick:{ showMenu($0,p) }))
                .overlay(RoundedRectangle(cornerRadius:10)
                    .stroke(mint.opacity(pointer != nil && editable && mode == .drag ? 0.45 : 0),lineWidth:1)
                    .allowsHitTesting(false))
                .popover(isPresented:$quickEdit,attachmentAnchor:.rect(.rect(quickRect(p))),arrowEdge:.top){
                    quickEditor.onDisappear { graphFocus.restoreAfterSubmit() }
                }
                .onDisappear { flush() }
        }
    }
}

/// State that must survive re-renders but never drives them.
private final class KeyNudger {
    var gestureID = UUID()
    var scrollAccum = 0.0
    var suppressDrag = false
    private var lastKey = Date.distantPast
    private var lastBand = -1
    /// A new undo step starts after a pause or when the band changes.
    func begin(band:Int) {
        let now = Date()
        if band != lastBand || now.timeIntervalSince(lastKey) > 0.8 { gestureID = UUID() }
        lastKey = now
        lastBand = band
    }

}

private final class MenuAction: NSObject {
    let run:()->Void
    init(_ run:@escaping ()->Void) { self.run = run }
    @objc func fire() { run() }
}

// Give AppKit a real responder to return to after the popover field editor exits.
private final class GraphKeyView:NSView {
    override var acceptsFirstResponder:Bool { true }
}
private final class GraphFocus {
    weak var view:GraphKeyView?
    var submitted = false {
        didSet { if submitted { forwardingUntil = ProcessInfo.processInfo.systemUptime + 0.45 } }
    }
    var forwardingUntil:TimeInterval = 0
    func restoreAfterSubmit() {
        guard submitted else {return}
        submitted = false
        // Let SwiftUI finish dismissing the popover before restoring the main responder.
        DispatchQueue.main.async { [weak self] in
            guard let view = self?.view, let w = view.window,
                  w.attachedSheet == nil, NSApp.modalWindow == nil else {return}
            w.makeFirstResponder(view)
        }
    }
}

// Keyboard edits follow hover or explicit graph focus. Mouse actions still require hover.
private struct KeyCatcher: NSViewRepresentable {
    let focus:GraphFocus
    let hovering:Bool
    let editing:Bool
    let onKey:(NSEvent)->Bool
    let onScroll:(NSEvent)->Bool
    let onRightClick:(NSEvent)->Bool
    func makeCoordinator()->Monitors { Monitors() }
    func makeNSView(context:Context)->NSView {
        let view = GraphKeyView()
        focus.view = view
        context.coordinator.view = view
        context.coordinator.focus = focus
        context.coordinator.install()
        return view
    }
    func updateNSView(_ view:NSView,context:Context) {
        let m = context.coordinator
        m.hovering = hovering
        m.editing = editing
        m.onKey = onKey
        m.onScroll = onScroll
        m.onRightClick = onRightClick
    }
    static func dismantleNSView(_ view:NSView,coordinator:Monitors) { coordinator.remove() }
    final class Monitors {
        weak var view:GraphKeyView?
        weak var focus:GraphFocus?
        var hovering = false
        var editing = false
        var onKey:(NSEvent)->Bool = { _ in false }
        var onScroll:(NSEvent)->Bool = { _ in false }
        var onRightClick:(NSEvent)->Bool = { _ in false }
        private var tokens = [Any]()
        private static func canHandle()->Bool {
            guard let w = NSApp.keyWindow, w == NSApp.mainWindow, w.attachedSheet == nil, NSApp.modalWindow == nil else {return false}
            return !(w.firstResponder is NSTextView)
        }
        private func monitor(_ mask:NSEvent.EventTypeMask,_ pick:@escaping (Monitors)->((NSEvent)->Bool)) {
            let token = NSEvent.addLocalMonitorForEvents(matching:mask) { [weak self] event in
                guard let s = self, let view = s.view, let w = view.window else {return event}
                // The closing popover can still be the key window on the first arrow.
                if event.type == .keyDown, event.keyCode == 123 || event.keyCode == 124,
                   let focus = s.focus, ProcessInfo.processInfo.systemUptime < focus.forwardingUntil,
                   w == NSApp.mainWindow, w.attachedSheet == nil, NSApp.modalWindow == nil {
                    return s.onKey(event) ? nil : event
                }
                guard !s.editing,
                      w === NSApp.keyWindow, Monitors.canHandle(),
                      s.hovering || (event.type == .keyDown && w.firstResponder === view) else {return event}
                return pick(s)(event) ? nil : event
            }
            if let t = token { tokens.append(t) }
        }
        func install() {
            guard tokens.isEmpty else {return}
            if let token = NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.keyDown], handler:{ [weak self] event in
                if event.type != .keyDown || (event.keyCode != 123 && event.keyCode != 124) {
                    self?.focus?.forwardingUntil = 0
                }
                return event
            }) { tokens.append(token) }
            monitor(.keyDown) { $0.onKey }
            monitor(.scrollWheel) { $0.onScroll }
            monitor(.rightMouseDown) { $0.onRightClick }
        }
        func remove() {
            tokens.forEach { NSEvent.removeMonitor($0) }
            tokens.removeAll()
        }
        deinit { remove() }
    }
}

private struct MasterVolume:View {
    @ObservedObject var r:Radio
    @State private var showing=false
    @State private var proposed=0.0
    @State private var original:Int?
    @State private var grade=0
    private func noiseName(_ n:Int)->String { n==0 ? "Off" : "Grade \(n)" }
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
                Divider()
                if let current=r.noiseValue {
                    HStack {
                        Text("Noise").font(.headline)
                        Spacer()
                        Text("Current • \(noiseName(current))").foregroundStyle(.secondary)
                    }
                    Picker("Noise grade",selection:$grade){
                        ForEach(0...5,id:\.self){ i in Text(noiseName(i)).tag(i) }
                    }.labelsHidden().disabled(r.masterBusy)
                    Button("Apply Noise"){ r.requestVolume(noise:grade) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!r.canManage || grade==current)
                } else {
                    Text("Noise grade unavailable").foregroundStyle(.secondary)
                }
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
                Image(systemName:"speaker.wave.2.fill").foregroundStyle(mint)
                VStack(alignment:.leading,spacing:2){
                    Text("Master gain").font(.callout.bold())
                    Text(r.noiseValue.map{"Noise • " + noiseName($0)} ?? "Noise").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(r.masterValue.map{"\($0) / 60"} ?? "VOL").monospacedDigit().foregroundStyle(mint)
                Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
            }
        }.disabled(!r.loaded || !r.canManage)
        .popover(isPresented:$showing){controls.frame(width:335)}
        .studioChange(of:r.noiseValue){ grade=$0 ?? 0 }
        .studioChange(of:r.masterValue){ value in
            original=value
            proposed=Double(value ?? 0)
        }
        .studioChange(of:r.loaded){ loaded in if !loaded {showing=false} }
    }
}

private extension View {
    @ViewBuilder
    func studioChange<Value:Equatable>(of value:Value, perform action:@escaping (Value)->Void) -> some View {
        if #available(macOS 14, *) {
            self.onChange(of:value) { _, updated in action(updated) }
        } else {
            self.onChange(of:value,perform:action)
        }
    }
}

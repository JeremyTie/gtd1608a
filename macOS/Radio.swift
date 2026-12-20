import Foundation
import Combine
import CoreBluetooth
import AppKit

struct Nearby: Identifiable {
    let device: CBPeripheral
    let name: String
    let strength: Int
    var id: UUID { device.identifier }
}
final class Radio: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private var manager: CBCentralManager!
    private var link: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private let service = CBUUID(string:"AE30"), writeID = CBUUID(string:"AE01"), notifyID = CBUUID(string:"AE02")
    private var timeout: DispatchWorkItem?
    private var generation = 0
    private var waiting = -2
    private var sending = false
    private var chunks = [Data]()
    private var ack = false
    private var writing = false
    struct Change {
        let ch:Int
        let group:Int
        let data:[UInt8]
    }
    private var planned: Change?
    private var queue = [Change]()
    @Published private(set) var draft = [[Int]]()
    @Published private(set) var busy = false
    @Published private(set) var linkedPairs = Set<Int>()
    @Published private(set) var completed = 0
    @Published private(set) var total = 0
    @Published var previewMessage = ""
    @Published var idleDiagnostic = false
    @Published var labelsOnConnect = true
    private var autoLabels = false
    @Published private(set) var presetPreview = false
    @Published private(set) var livePending = 0
    @Published private(set) var paused = false
    private var verifiedWrites=0
    private var recent = Array(repeating:0.0,count:8)
    private var liveItem:Change?
    private var diagnostic = false
    var canStage:Bool { !masterBusy && loaded && !busy && readingSlot==0 && (demo || checked) && draft.count==8 }
    private var liveReady:Bool {canStage && !presetPreview && !paused}
    var canTune:Bool {liveReady && batchSize==0}
    // Keep deferred keyboard edits independent of slider bindings and the visible band.
    private struct KeyEdit {
        let ch:Int, band:Int, gesture:UUID
        var gain:Int?, q:Int?
    }
    @Published private var keyEdit:KeyEdit?
    private var keyTimer:DispatchWorkItem?
    var hasKeyEdit:Bool { keyEdit != nil }
    func pendingValue(_ ch:Int,_ field:Int)->Int? {
        guard let e=keyEdit, e.ch==ch else {return nil}
        if field==e.band {return e.gain}
        return field==72+e.band ? e.q : nil
    }
    private func discardKeys() {
        keyTimer?.cancel()
        keyTimer=nil
        if keyEdit != nil {keyEdit=nil}
    }
    func flushKeys() {
        guard let e=keyEdit else {return}
        discardKeys()
        guard canTune else {return}
        if let g=e.gain {set(e.ch,e.band,g,gesture:e.gesture)}
        if let q=e.q {set(e.ch,72+e.band,q,gesture:e.gesture)}
    }
    func stageKey(_ ch:Int,_ band:Int,gain:Int?=nil,q:Int?=nil,id:UUID) {
        guard canTune,(0..<8).contains(ch),(0..<31).contains(band),
              gain != nil || q != nil else {return}
        if let q, !(4...295).contains(q) {return}
        if let gain, !(400...800).contains(gain) {return}
        if let e=keyEdit, e.ch != ch || e.band != band {flushKeys()}
        guard canTune else {return}
        var e=keyEdit ?? KeyEdit(ch:ch,band:band,gesture:id)
        if let gain { e.gain=gain }
        if let q { e.q=q }
        keyTimer?.cancel()
        keyEdit=e
        let timer=DispatchWorkItem { [weak self] in self?.flushKeys() }
        keyTimer=timer
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25,execute:timer)
    }
    var canManage:Bool {batchSize==0 && canStage && !hasKeyEdit && livePending==0 && !presetPreview && !paused}
    private func invalidateReads(){recent=Array(repeating:0,count:8)}
    func nudge(_ ch:Int,_ f:Int,_ amount:Int) {flushKeys();set(ch,f,field(ch,f)+amount)}
    func isLinked(_ ch:Int)->Bool { linkedPairs.contains(ch/2) }
    func togglePair(_ ch:Int) {
        flushKeys()
        guard canTune,livePending==0,(0..<8).contains(ch) else {return}
        let pair=ch/2
        if isLinked(ch) {linkedPairs.remove(pair)} else {linkedPairs.insert(pair)}
        note("CH \(pair*2+1) + \(pair*2+2) " + (isLinked(ch) ? "linked • matching edits" : "unlinked"))
    }
    private func clearLiveWork(){
        clearLive();liveItem=nil;livePending=0
    }
    private func notifyLive(){
        livePending=Int(liveCount())+(liveItem==nil ? 0 : 1)
    }
    private func dispatchLive(){
        guard liveReady,connected,!demo,liveItem==nil,!sending,ready() != 0 else {return}
        while liveCount()>0 {
            let key=Int(popLive())
            guard key>=0 else {stop("Queue state invalid");return}
            let c=key/33, g=key%33
            let range=(g*8)..<(g*8+8)
            if draft[c][range]==finalState[c][range] {continue}
            let item=Change(ch:c,group:g,data:draft[c][range].map{UInt8($0)})
            liveItem=item;notifyLive()
            if ProcessInfo.processInfo.systemUptime-recent[c] < 15 && recent[c]>0 {
                commit(item)
            } else {
                planned=item; read(c)
            }
            return
        }
        notifyLive()
        if batchSize>0 && livePending==0 {
            previewMessage="Verified \(batchDone) of \(batchSize) EQ / output groups"
            batchSize=0;batchDone=0
        }
    }
    private func scheduleLive(_ targets:[Int],_ group:Int){
        for c in targets {
            guard markLive(Int32(c),Int32(group)) != 0 else {stop("Unable to queue live edit");return}
        }
        notifyLive()
        // Send the first position immediately. During a continuous drag the
        // queue supplies the most recent value after each verified write.
        if liveItem==nil {dispatchLive()}
    }
    @Published private(set) var masterValue:Int?
    @Published private(set) var masterBusy=false
    @Published private(set) var noiseValue:Int?
    private var masterResult=0
    private var masterWriting=false
    private func forgetMaster(){
        clearMaster()
        masterValue=nil
        noiseValue=nil
        masterResult=0
        masterBusy=false
        masterWriting=false
    }
    func requestVolume(_ target:Int? = nil, noise:Int? = nil){
        guard canManage,!pendingTest,!sending,!writing,waiting == -2 else {return}
        if let target {
            guard (0...60).contains(target),masterValue != nil else {return}
        }
        if let noise {
            guard target == nil, (0...5).contains(noise), let current=noiseValue, noise != current else {return}
        }
        if demo {
            masterValue=target ?? masterValue ?? 30
            noiseValue=noise ?? noiseValue ?? 0
            return
        }
        guard connected,checked,changes.isEmpty else {return}
        var bytes=[UInt8](repeating:0,count:24)
        let size = noise.map { noiseRequest(Int32($0),&bytes) } ?? masterRequest(Int32(target ?? -1),&bytes)
        guard size==24 else {
            previewMessage="Read master volume again before editing."
            return
        }
        masterBusy=true
        masterResult=0
        received=false
        stage(target==nil && noise==nil ? "Reading volume and noise" : "Rechecking volume and noise")
        transmit(bytes)
    }
    private func advanceVolume(){
        guard masterResult != 0 else {return}
        let result=masterResult
        masterResult=0
        timeout?.cancel()
        if result==23 {
            let value=Int(masterLevel())
            guard (0...60).contains(value) else {stop("Invalid master volume");return}
            masterValue=value
            let grade=Int(noiseGrade())
            noiseValue=grade<0 ? nil : grade
            masterWriting=false
            masterBusy=false
            let label = grade<0 ? "unsupported" : grade==0 ? "Off" : "Grade \(grade)"
            stage("Verified • Volume \(value)/60 • Noise \(label)")
            return
        }
        var bytes=[UInt8](repeating:0,count:24)
        guard masterNext(&bytes)==24 else {stop("Master transfer blocked");return}
        masterWriting=true
        stage(result==21 ? "Applying global setting" : "Verifying volume and noise")
        transmit(bytes)
    }
    func pauseLive(){
        guard !masterBusy,readingSlot==0,!demo,connected,!busy,!presetPreview else {return}
        if batchSize>0 {previewMessage="Paused • unsent changes discarded. Resume to resync."}
        batchSize=0;batchDone=0
        resetEdits();paused=true;clearLive();invalidateReads()
        draft=finalState;notifyLive()
        if liveItem != nil {note("Paused • finishing current exchange")}
        else {note("Paused • unsent edits discarded")}
    }
    func resumeLive(){
        guard canStage,livePending==0,paused else {return}
        paused=false;refresh()
    }
    func field(_ ch:Int,_ f:Int)->Int {
        guard draft.count == 8,(0..<8).contains(ch) else {return 0}
        let row = draft[ch]
        func word(_ i:Int)->Int {row[i]+256*row[i+1]}
        switch f {
        case 0...30:return word(f*8+2)
        case 31:return word(252)
        case 32:return word(250)
        case 33:return row[249]
        case 34:return word(256)
        case 35:return word(260)
        case 36...66:return word((f-36)*8)
        case 67:return row[248]
        case 68:return row[258]
        case 69:return row[259]
        case 70:return row[262]
        case 71:return row[263]
        case 72...102:return word(8*(f-72)+4)
        default:return 0
        }
    }
    var changes:[Change] {
        guard draft.count==8,finalState.count==8 else {return []}
        var result=[Change]()
        for ch in 0..<8 {
            for g in 0...32 {
                let range = (g*8)..<(g*8+8)
                if draft[ch][range] != finalState[ch][range] {
                    result.append(Change(ch:ch,group:g,data:draft[ch][range].map{UInt8($0)}))
                }
            }
        }
        return result
    }
    func revert(){
        guard canStage else {return}
        guard livePending==0 else {return}
        resetEdits();presetPreview=false;draft = finalState; previewMessage = ""
    }
    private struct Edit {
        let before:[[Int]], after:[[Int]]
        let group:Int, gesture:UUID?
    }
    private var past=[Edit](), future=[Edit]()
    var canUndoTune:Bool { canTune && (hasKeyEdit || !past.isEmpty) }
    var canRedoTune:Bool { canTune && !hasKeyEdit && !future.isEmpty }
    private func resetEdits() {
        discardKeys()
        past.removeAll()
        future.removeAll()
    }
    func restoreTune(redo:Bool = false) {
        if hasKeyEdit {
            if !redo { discardKeys(); previewMessage="Cancelled pending EQ edit" }
            return
        }
        guard canTune, let edit = redo ? future.last : past.last else { return }
        let source = redo ? edit.before : edit.after
        let target = redo ? edit.after : edit.before
        guard draft == source else {
            resetEdits()
            previewMessage = "Tune changed • history cleared"
            return
        }
        let channels = draft.indices.filter { source[$0] != target[$0] }
        guard let groups = checkedChanges(from:source,to:target) else { return }
        if redo { past.append(future.removeLast()) }
        else { future.append(past.removeLast()) }
        draft = target
        previewMessage = (redo ? "Redo" : "Undo") + " • " + channels.map{"CH \($0+1)"}.joined(separator:", ")
        if !demo { scheduleLiveGroups(groups) }
    }
    // Validate every changed group before mutating the draft or undo history.
    private func checkedChanges(from source:[[Int]],to target:[[Int]]) -> [Change]? {
        guard source.count==8,target.count==8,
              source.allSatisfy({$0.count==296}),target.allSatisfy({$0.count==296}) else {return nil}
        var result=[Change]()
        for ch in 0..<8 {
            for group in 0..<33 {
                let range=(group*8)..<(group*8+8)
                if source[ch][range]==target[ch][range] {continue}
                let bytes=target[ch][range].map{UInt8($0)}
                guard validGroup(Int32(ch),Int32(group),bytes) != 0 else {
                    previewMessage="CH \(ch+1) • unsupported group; edit blocked"
                    return nil
                }
                result.append(Change(ch:ch,group:group,data:bytes))
            }
        }
        return result
    }
    // Queue the complete batch before starting BLE; each write still gets verified.
    private func scheduleLiveGroups(_ groups:[Change]) {
        if livePending==0 && groups.count>1 {
            batchSize=groups.count
            batchDone=0
        }
        for item in groups {
            guard markLive(Int32(item.ch),Int32(item.group)) != 0 else {
                stop("Unable to queue live edit");return
            }
        }
        notifyLive()
        if liveItem==nil {dispatchLive()}
    }
    private func eqResetTargets(_ channel:Int?) -> [Int] {
        guard let ch=channel else {return Array(0..<8)}
        guard (0..<8).contains(ch) else {return []}
        return isLinked(ch) ? [ch,ch ^ 1] : [ch]
    }
    func canResetEQ(_ channel:Int? = nil) -> Bool {
        guard canManage else {return false}
        return eqResetTargets(channel).contains {ch in (0..<31).contains {field(ch,$0) != 600}}
    }
    // nil = all outputs. Only the gain bytes of bands 0...30 are changed.
    func resetEQ(_ channel:Int? = nil) {
        guard canResetEQ(channel) else {return}
        let targets=eqResetTargets(channel)
        var next=draft
        for ch in targets {
            for band in 0..<31 {
                next[ch][band*8+2]=600 & 255
                next[ch][band*8+3]=600 >> 8
            }
        }
        applyGainEdit(next,label:channel == nil ? "Reset all EQ" : "Reset "+targets.map{"CH\($0+1)"}.joined(separator:", "),backup:true)
    }
    @Published private(set) var batchSize=0
    @Published private(set) var batchDone=0
    @Published private(set) var lastDSP:UUID?
    @Published private(set) var backupAvailable=false
    @Published private(set) var gainSlots=[String:[[Int]]]()
    private var reconnectID:UUID?
    private var interrupted=[UUID:[[Int]]]()
    private var demoBackup:[[Int]]?
    private var reconnectTimer:DispatchWorkItem?
    private func backupURL() throws -> URL {
        guard let id=link?.identifier else {throw CocoaError(.fileNoSuchFile)}
        let folder=try slotURL(1).deletingLastPathComponent().appendingPathComponent("ActiveBackups",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        return folder.appendingPathComponent("BeforeReset-"+id.uuidString+".json")
    }
    private func backupRows() throws -> [[Int]] {
        if demo,let rows=demoBackup {return rows}
        let p=try JSONDecoder().decode(Preset.self,from:Data(contentsOf:try backupURL()))
        guard p.format=="GTD1608A-outputs-1",p.rows.count==8,
              p.rows.allSatisfy({$0.count==296 && $0.allSatisfy({(0...255).contains($0)})})
        else {throw CocoaError(.fileReadCorruptFile)}
        return p.rows
    }
    private func saveBeforeReset() -> Bool {
        do {
            if demo {demoBackup=draft}
            else {
                guard connected,checked,draft==finalState else {return false}
                let p=Preset(format:"GTD1608A-outputs-1",rows:draft)
                let url=try backupURL()
                let bytes=try JSONEncoder().encode(p)
                try bytes.write(to:url,options:.atomic)
            }
            let saved=try backupRows()
            guard saved==draft else {throw CocoaError(.fileReadCorruptFile)}
            backupAvailable=true
            return true
        } catch {
            previewMessage="Reset cancelled • backup failed: "+error.localizedDescription
            return false
        }
    }
    func captureGains(_ name:String) {
        guard canManage,["A","B"].contains(name) else {return}
        gainSlots[name]=draft
        previewMessage="Captured "+name+" • EQ gains, CH1–8"
    }
    func recallGains(_ name:String) {
        guard canManage,let rows=gainSlots[name] else {return}
        applyGains(rows,label:"EQ "+name)
    }
    func restoreResetBackup() {
        guard canManage,backupAvailable else {return}
        do {applyGains(try backupRows(),label:"Pre-reset gains")}
        catch {previewMessage="Backup unavailable: "+error.localizedDescription}
    }
    private func applyGains(_ rows:[[Int]],label:String) {
        var next=draft
        for ch in 0..<8 {
            for b in 0..<31 {
                let i=8*b+2
                next[ch][i]=rows[ch][i]
                next[ch][i+1]=rows[ch][i+1]
            }
        }
        applyGainEdit(next,label:label,backup:false)
    }
    private func applyGainEdit(_ next:[[Int]],label:String,backup:Bool) {
        guard canManage,let groups=checkedChanges(from:draft,to:next) else {return}
        guard !groups.isEmpty else {previewMessage=label+" • already matched";return}
        guard groups.allSatisfy({$0.group<31}) else {return}
        if backup && !saveBeforeReset() {return}
        past.append(Edit(before:draft,after:next,group:-1,gesture:nil))
        if past.count>100 {past.removeFirst()}
        future.removeAll()
        
        draft=next
        previewMessage=label+(demo ? " • demo" : " • syncing")
        if !demo {
            if groups.count==1 {previewMessage=""}
            scheduleLiveGroups(groups)
        }
    }
    func reconnectLast() {
        guard !connected,!scanning,!demo,let id=lastDSP else {return}
        scan()
        guard wantsScan else {return}
        reconnectID=id
        let stamp=generation
        let timer=DispatchWorkItem { [weak self] in
            guard let self=self,self.generation==stamp,self.reconnectID==id else {return}
            self.stop("Previous DSP not found. Check power and scan again.")
        }
        reconnectTimer=timer
        DispatchQueue.main.asyncAfter(deadline:.now()+15,execute:timer)
        note("Looking for the last synchronized DSP…")
    }
    private func didSyncOutputs() {
        guard let id=link?.identifier else {return}
        lastDSP=id
        backupAvailable=(try? backupRows()) != nil
        if let previous=interrupted.removeValue(forKey:id) {
            let changed=(0..<8).filter{previous[$0] != finalState[$0]}
            let names=changed.map{"CH\($0+1)"}.joined(separator:", ")
            previewMessage=changed.isEmpty ? "Resynced • matches last verified outputs. No edits resumed." :
                "Resynced • changed since last readback: "+names+". No edits resumed."
        }
    }
    func pasteBand(_ ch:Int,_ band:Int,_ gain:Int,_ q:Int){
        flushKeys()
        guard canTune,(0..<8).contains(ch),(0..<31).contains(band) else {return}
        guard (400...800).contains(gain),(4...295).contains(q) else {
            previewMessage="Copied band has unsupported gain or Q"
            return
        }
        let targets=isLinked(ch) ? [ch,ch ^ 1] : [ch]
        var next=draft
        let i=band*8
        for c in targets {
            next[c][i+2]=gain & 255;next[c][i+3]=gain >> 8
            next[c][i+4]=q & 255;next[c][i+5]=q >> 8
            let bytes=next[c][i..<(i+8)].map{UInt8($0)}
            guard bytes[7]==0,validGroup(Int32(c),Int32(band),bytes) != 0 else {
                previewMessage="Incompatible band on CH \(c+1)"
                return
            }
        }
        guard next != draft else {return}
        past.append(Edit(before:draft,after:next,group:band,gesture:nil))
        if past.count>100 {past.removeFirst()}
        future.removeAll();previewMessage=""
        draft=next
        if !demo {scheduleLive(targets,band)}
    }
    func setFrequency(_ ch:Int,_ band:Int,_ text:String) {
        guard (0..<31).contains(band),
              let hz=Int(text.trimmingCharacters(in:.whitespacesAndNewlines)),
              (20...20000).contains(hz) else {
            previewMessage="Enter a whole frequency from 20 to 20000 Hz."
            return
        }
        set(ch,36+band,hz)
    }
    func set(_ ch:Int,_ f:Int,_ newValue:Int,gesture:UUID? = nil) {
        if hasKeyEdit {flushKeys()}
        guard canTune, (0..<8).contains(ch), (0...102).contains(f) else {return}
        // Capture the pair once. A matching source may still need to repair its partner.
        let targets = (isLinked(ch) ? [ch,ch ^ 1] : [ch]).filter { field($0,f) != newValue }
        guard !targets.isEmpty else {return}
        var next = draft
        let group:Int
        switch f {
        case 0...30: group=f
        case 36...66: group=f-36
        case 72...102: group=f-72
        case 31,32,33,67: group=31
        default: group=32
        }
        for c in targets {
            let x = newValue
            let pos:Int
            switch f {
            case 0...30: pos = 8*f+2
            case 31: pos = 252
            case 32: pos = 250
            case 33: pos = 249
            case 34: pos = 256
            case 35: pos = 260
            case 67: pos = 248
            case 68: pos = 258
            case 69: pos = 259
            case 70: pos = 262
            case 71: pos = 263
            case 36...66: pos = 8*(f-36)
            case 72...102: pos = 8*(f-72)+4
            default: return
            }
            let wide = (36...66).contains(f) || f >= 72 || f <= 32 || f==34 || f==35
            guard x>=0,x <= (wide ? 65535 : 255) else {previewMessage = "Outside range";return}
            next[c][pos] = x & 255
            if wide { next[c][pos+1] = x >> 8 }
            let bytes = next[c][(group*8)..<(group*8+8)].map{UInt8($0)}
            guard validGroup(Int32(c),Int32(group),bytes) != 0 else {
                previewMessage = "CH \(c+1) • value outside the DSP range, change blocked";return
            }
        }
        var before = draft
        if let id = gesture, let last = past.last, last.gesture == id, last.group == group {
            before = past.removeLast().before
        }
        if before != next {
            past.append(Edit(before:before,after:next,group:group,gesture:gesture))
            if past.count > 100 { past.removeFirst() }
        }
        future.removeAll()
        draft = next; previewMessage = ""
        if !demo {
            if isLinked(ch) {
                let line = clock+"s   Linked field \(f), raw \(newValue), targets "+targets.map{String($0+1)}.joined(separator:",")
                history.append(line)
                if history.count>1500 {history.removeFirst(100)}
            }
            scheduleLive(targets,group)
        }
    }
    struct Preset: Codable {
        let format:String
        let rows:[[Int]]
    }
    struct Slot:Codable {
        let title:String
        let saved:Date
        let preset:Preset
    }
    @Published private(set) var localSlots = [Int:Slot]()
    private var sessionNames = [String:String]()
    @Published private(set) var dspNames = [Int:String]()
    @Published private(set) var readingSlot = 0
    private func slotURL(_ index:Int) throws -> URL {
        let root = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        let folder = root.appendingPathComponent("GTDStudioBLE",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        return folder.appendingPathComponent("M\(index).json")
    }
    func showBackups(){
        do {
            let folder=try slotURL(1).deletingLastPathComponent().appendingPathComponent("ActiveBackups",isDirectory:true)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            if !NSWorkspace.shared.open(folder) {previewMessage="Could not open the backups folder."}
        } catch {previewMessage=error.localizedDescription}
    }
    func reloadSlots(){
        var result = [Int:Slot]()
        for n in 1...6 {
            do {
                let url = try slotURL(n)
                if FileManager.default.fileExists(atPath:url.path) {
                    result[n] = try JSONDecoder().decode(Slot.self,from:Data(contentsOf:url))
                }
            } catch {previewMessage="Could not open Mac slot M\(n). Check Application Support."}
        }
        localSlots=result
    }
    func storeSlot(_ n:Int,title:String,replace:Bool){
        guard canManage,!demo,(1...6).contains(n) else {return}
        let trimmed=title.trimmingCharacters(in:.whitespacesAndNewlines)
        let entry=Slot(title:trimmed.isEmpty ? "Preset \(n)" : String(trimmed.prefix(40)),saved:Date(),
                       preset:Preset(format:"GTD1608A-outputs-1",rows:draft))
        do {
            let url=try slotURL(n)
            if !replace && FileManager.default.fileExists(atPath:url.path) {
                previewMessage="M\(n) already exists. Reopen the preset page to check it.";return
            }
            let encoded=try JSONEncoder().encode(entry)
            try encoded.write(to:url,options:.atomic)
            localSlots[n]=entry
            previewMessage="M\(n) saved on this Mac • CH1–8"
        } catch {previewMessage=error.localizedDescription}
    }
    func loadSlot(_ n:Int){
        guard canManage,!demo,changes.isEmpty,let slot=localSlots[n] else {return}
        stagePreset(slot.preset,source:"M\(n) • "+slot.title)
    }
    @Published private(set) var memorySlot = 0
    @Published private(set) var awaitingOverwrite = false
    @Published private(set) var memoryProgress = 0
    private var memoryWriteStarted = false
    private var memoryName = ""
    private var nameChecks = Set<Int>()
    private var acknowledgedSlots = Set<Int>()

    @Published private(set) var recalling = false
    private var downloaded = 0
    func inspectMemory(_ n:Int, load:Bool = false) {
        guard canManage,connected,checked,!demo,!sending,!writing,waiting == -2,
              changes.isEmpty,ready() != 0,(1...6).contains(n),beginMemory(Int32(n)) == 1 else {return}
        forgetMaster();recalling=load;memorySlot=n;readingSlot=n;memoryWriteStarted=false;memoryName=""
        previewMessage="";invalidateReads();sendMemoryStep()
    }
    func cancelInspection(){
        guard awaitingOverwrite,!memoryWriteStarted else {return}
        finishMemory("Inspection closed. No memory written.")
    }
    private func finishMemory(_ message:String){
        endMemory();recalling=false;memorySlot=0;readingSlot=0;memoryProgress=0
        awaitingOverwrite=false;memoryWriteStarted=false;invalidateReads()
        stage(message)
    }
    func saveMemory(_ name:String){
        let n=memorySlot
        guard !recalling,awaitingOverwrite,n>0,connected,!demo,!sending,checked,
              changes.isEmpty,finalState==draft,livePending==0,memoryStep()==1 else {return}
        let bytes=Array(name.utf8)
        guard (1...15).contains(bytes.count),bytes.allSatisfy({(32...126).contains($0)}),
              name==name.trimmingCharacters(in:.whitespaces) else {previewMessage="Use 1–15 printable ASCII characters without outer spaces.";return}
        guard backupActive(n) else {return}
        guard authorizeMemory(Int32(n),bytes,Int32(bytes.count))==1 else {cancelInspection();return}
        memoryName=name;awaitingOverwrite=false;previewMessage=""
        sendMemoryStep()
    }
    private func backupActive(_ n:Int) -> Bool {
        do {
            let folder=try slotURL(n).deletingLastPathComponent().appendingPathComponent("ActiveBackups",isDirectory:true)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let url=folder.appendingPathComponent("M\(n)-\(UUID().uuidString).json")
            let copy=Preset(format:"GTD1608A-outputs-1",rows:finalState)
            let data=try JSONEncoder().encode(copy)
            try data.write(to:url,options:.withoutOverwriting)
            guard try Data(contentsOf:url)==data else {throw CocoaError(.fileReadCorruptFile)}
            note("Saved active tune before accessing M\(n) • \(dspNames[n] ?? "") • \(url.lastPathComponent)")
        } catch {previewMessage="Backup failed: "+error.localizedDescription;return false}
        return true
    }
    func loadMemory(){
        let n=memorySlot
        guard recalling,awaitingOverwrite,n>0,connected,!demo,!sending,checked,
              changes.isEmpty,finalState==draft,livePending==0,memoryStep()==1,
              backupActive(n) else {return}
        guard authorizeRecall(Int32(n))==1 else {cancelInspection();return}
        awaitingOverwrite=false;previewMessage=""
        sendMemoryStep()
    }
    private func completeLoad(_ n:Int){
        let target = (0..<8).map { c in (0..<296).map { Int(recalledByte(Int32(c),Int32($0))) } }
        guard target.allSatisfy({$0.allSatisfy{(0...255).contains($0)}}) else {
            stop("Incomplete memory response");return
        }
        let active=snapshot()
        downloaded+=1
        finalState=active;draft=active;resetEdits();linkedPairs.removeAll()
        if active==target {
            finishMemory("M\(n) loaded • all eight active outputs match")
        } else {
            let diff = (0..<8).filter { active[$0] != target[$0] }.map {String($0+1)}.joined(separator:", ")
            finishMemory("M\(n) load incomplete • active CH \(diff) differ")
            stagePreset(Preset(format:"GTD1608A-outputs-1",rows:target),source:"M\(n)")
            if presetPreview {
                previewMessage="Active outputs differ. Review before applying editable settings. Discard keeps the current DSP state."
            } else {
                previewMessage="M\(n) differs in unsupported settings. Check the DSP before playback."
            }
        }
    }
    private func sendMemoryStep(){
        if recalling && memoryStep()==26 {completeLoad(memorySlot);return}
        let step=Int(memoryStep()), n=memorySlot
        memoryProgress=step
        if step==28 {
            dspNames[n]=memoryName;sessionNames["M\(n)"]=memoryName
            acknowledgedSlots.insert(n)
            finishMemory("M\(n) acknowledged. Name and active tune checked. Stored rows unverified.")
            return
        }
        var data=[UInt8](repeating:0,count:312)
        let size=Int(nextMemory(&data,312))
        guard size>0 else {stop("Memory transfer blocked");return}
        let action:String
        if recalling && step>=10 {
            action=step<18 ? "Loading CH \(step-9)" : "Verifying active CH \(step-17)"
        } else { switch step {
        case 0: action="Reading slot name"
        case 1: action="Rechecking slot name"
        case 2...9: action="Checking active tune"
        case 10...18:
            action="Writing preset"
            memoryWriteStarted=true;acknowledgedSlots.remove(n)
        case 19: action="Verifying name"
        default: action="Checking active outputs"
        }}
        received=false
        stage("M\(n) • \(action) • \(step+1)/\(recalling ? 26 : 28)")
        transmit(Array(data.prefix(size)))
    }
    private func advanceMemory(){
        if memoryStep()==1 && memoryProgress==0 {
            let n=memorySlot
            let raw=(0..<16).map {UInt8(labelByte(Int32($0)))}
            let text=String(decoding:raw.prefix{$0 != 0 && $0 != 255},as:UTF8.self)
            dspNames[n]=text.isEmpty ? "Unnamed" : text
            sessionNames["M\(n)"]=dspNames[n];nameChecks.insert(n)
            awaitingOverwrite=true
            stage("M\(n) name checked • no writes yet")
            return
        }
        sendMemoryStep()
    }
    func readLabels(){
        guard canManage,!demo,checked,connected,!sending,changes.isEmpty else {return}
        invalidateReads();sessionNames=[:];dspNames=[:]
        requestLabel(1)
    }
    private func requestLabel(_ n:Int){
        var bytes=[UInt8](repeating:0,count:16)
        guard presetLabelRequest(Int32(n),&bytes)==16 else {
            readingSlot=0;note("Preset label request blocked");return
        }
        readingSlot=n;received=false
        stage("Reading DSP label \(n) of 6")
        transmit(bytes)
    }
    func savePreset(){
        guard canManage else {return}
        let panel = NSSavePanel();panel.nameFieldStringValue = "GTD-preset.json"
        let data = Preset(format:"GTD1608A-outputs-1",rows:draft)
        if panel.runModal() == .OK, let url=panel.url {
            do {try JSONEncoder().encode(data).write(to:url,options:.atomic);previewMessage = "Saved local preset"}
            catch {previewMessage = error.localizedDescription}
        }
    }
    func openPreset(){
        guard canManage else {return}
        let panel=NSOpenPanel();panel.allowsMultipleSelection=false
        guard panel.runModal() == .OK, let url=panel.url, canManage else {return}
        do {
            let blob=try Data(contentsOf:url)
            guard blob.count<250000 else {previewMessage = "Preset too large";return}
            let p=try JSONDecoder().decode(Preset.self,from:blob)
            stagePreset(p,source:"Imported preset")
        } catch {previewMessage=error.localizedDescription}
    }
    private func stagePreset(_ p:Preset,source:String){
            guard canManage,changes.isEmpty else {return}
            guard p.format=="GTD1608A-outputs-1",p.rows.count==8,
                  p.rows.allSatisfy({$0.count==296 && $0.allSatisfy({(0...255).contains($0)})})
            else {previewMessage = "Incompatible preset";return}
            var next=finalState
            for c in 0..<8 {
                for g in 0...32 {
                    let range=(8*g)..<(8*g+8)
                    guard p.rows[c][range] != finalState[c][range] else {continue}
                    let bytes=p.rows[c][range].map{UInt8($0)}
                    guard validGroup(Int32(c),Int32(g),bytes) != 0 else {
                        previewMessage = "Preset rejected • incompatible CH \(c+1), group \(g)";return
                    }
                    next[c].replaceSubrange(range,with:p.rows[c][range])
                }
            }
            resetEdits();draft=next;linkedPairs.removeAll();presetPreview = !changes.isEmpty
            previewMessage=source + (changes.isEmpty ? " • already matches all editable settings" : " • review all channels before applying")
    }
    private var wire = [String]()
    private var started = ProcessInfo.processInfo.systemUptime
    private var phase = "Offline"
    private var firstPass: [[Int]] = []
    private var secondPass = false
    private var history = [String]()
    private var finalState: [[Int]] = []
    @Published private(set) var checked = false
    @Published private(set) var pendingTest = false
    @Published private(set) var remaining = 0
    @Published var slow = false
    private var sessionSlow = false
    private var clock: String {
        String(format:"%07.3f",ProcessInfo.processInfo.systemUptime - started)
    }
    private func details(_ error: Error?) -> String {
        guard let error = error else {return "no OS error supplied"}
        let code = error as NSError
        return "\(code.domain) \(code.code) - \(code.localizedDescription)"
    }
    private func stage(_ s:String) {
        phase = s; note(s)
    }
    private func beginIdleCheck() {
        firstPass = snapshot()
        pendingTest = true
        stage("Idle check started - no commands for 60 seconds")
        idleTick(generation, until:ProcessInfo.processInfo.systemUptime+60)
    }
    private func idleTick(_ stamp:Int, until end:TimeInterval) {
        guard stamp == generation, pendingTest, !secondPass, connected, loaded else {return}
        remaining = max(0,Int(ceil(end-ProcessInfo.processInfo.systemUptime)))
        if remaining > 0 {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in
                self?.idleTick(stamp,until:end)
            }
        } else {
            secondPass = true
            loaded = false
            stage("Idle interval complete - repeating all reads")
            resetSession()
            read(-1)
        }
    }
    private var original: [[Int]] = []
    @Published var devices = [Nearby]()
    @Published var status = "Choose Scan to find your DSP."
    @Published var connected = false
    @Published var demo = false
    @Published var loaded = false
    @Published var armed = false
    @Published var scanning = false
    @Published var events = [String]()
    private var wantsScan = false
    override init() { super.init(); resetSession() }
    func note(_ s:String) {
        status = s
        let line = clock+"s   "+s
        events.insert(line,at:0)
        history.append(line)
        if history.count > 1500 {history.removeFirst(100)}
        if events.count > 80 { events.removeLast() }
    }
    func scan() {
        stop("Preparing Bluetooth…")
        devices = []
        wantsScan = true
        if manager == nil { manager = CBCentralManager(delegate:self,queue:.main) }
        else { centralManagerDidUpdateState(manager) }
    }
    func centralManagerDidUpdateState(_ central:CBCentralManager) {
        switch central.state {
        case .poweredOn:
            guard wantsScan else {return}
            scanning = true
            central.scanForPeripherals(withServices:nil)
            note("Scanning • Choose your GTD 1608 A")
        case .unauthorized: stop("Allow Bluetooth in System Settings → Privacy & Security.")
        case .poweredOff: stop("Turn Bluetooth on, then scan again.")
        case .unsupported: stop("Bluetooth LE unavailable.")
        default: if connected { stop("Bluetooth reset. Scan again.") }
        }
    }
    func centralManager(_ central:CBCentralManager,didDiscover p:CBPeripheral,advertisementData ad:[String:Any],rssi RSSI:NSNumber) {
        guard scanning else {return}
        if let id=reconnectID,id != p.identifier {return}
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        let services = ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard reconnectID != nil || !name.isEmpty || services.contains(service) else {return}
        let item = Nearby(device:p,name:name.isEmpty ? "Unnamed AE30" : name,strength:RSSI.intValue)
        if reconnectID==p.identifier {connect(item);return}
        devices.removeAll{$0.id == item.id}
        devices.append(item)
        devices.sort { score($0) > score($1) }
    }
    private func score(_ d:Nearby)->Int {
        d.strength + (["1608","GTD","DSP","BLAUPUNKT","AE30"].contains(where:{d.name.uppercased().contains($0)}) ? 500 : 0)
    }
    func connect(_ item:Nearby) {
        guard scanning,reconnectID==nil || reconnectID==item.id else {return}
        reconnectTimer?.cancel();reconnectTimer=nil;reconnectID=nil
        clearExportMessage()
        manager.stopScan(); scanning = false; wantsScan = false
        completed=0;total=0;verifiedWrites=0
        started = ProcessInfo.processInfo.systemUptime
        downloaded=0;nameChecks.removeAll();acknowledgedSlots.removeAll()
        sessionNames = [:]; history = []; events = []; finalState = []; firstPass = []
        checked = false; secondPass = false; pendingTest = false
        sessionSlow = slow;diagnostic = idleDiagnostic;autoLabels = labelsOnConnect
        link = item.device; connected = true; wire = []; original = []
        item.device.delegate = self
        stage("Connecting to selected peripheral (\(item.strength) dBm)")
        manager.connect(item.device); deadline()
    }
    private func deadline(){
        timeout?.cancel()
        let stamp = generation
        let t = DispatchWorkItem { [weak self] in
            guard let self = self, self.generation == stamp else {return}
            self.stop("Timeout during \(self.phase). Export JSON.")
        }
        timeout = t; DispatchQueue.main.asyncAfter(deadline:.now()+(sessionSlow ? 18.0 : 10.0),execute:t)
    }
    func stop(_ message:String = "Disconnected") {
        let volumeWarning=masterWriting ? " • Volume and noise unverified. Check level before playback." : ""
        reconnectTimer?.cancel();reconnectTimer=nil;reconnectID=nil
        let interruptedWrite=livePending>0 || busy || masterWriting || memorySlot>0
        if interruptedWrite,let id=link?.identifier,finalState.count==8 {interrupted[id]=finalState}
        batchSize=0;batchDone=0;gainSlots.removeAll();demoBackup=nil;backupAvailable=false
        forgetMaster()
        let message = recalling && memoryProgress>=10 ? message+" • Load interrupted. Active outputs may have changed. Keep volume down and reconnect." : memorySlot==0 ? message : message + (memoryWriteStarted ? " • M\(memorySlot) may be incomplete. Do not recall until checked." : " • No preset written.")
        recalling=false;memorySlot=0;awaitingOverwrite=false;memoryWriteStarted=false;memoryProgress=0
        if livePending>0 {note("Stopped with \(livePending) pending. Check both outputs after reconnecting.")}
        clearLiveWork();paused=false;presetPreview=false
        if busy {note("Queue stopped after \(completed) of \(total) verified groups")}
        resetEdits();readingSlot=0;dspNames=[:];busy=false;queue=[];draft=[];linkedPairs.removeAll();invalidateReads();previewMessage=""
        if pendingChannel() >= 0 {note("Unverified write - check the official tuner before continuing")}
        pendingTest = false; checked = false; remaining = 0; secondPass = false
        notificationsStarted = false; planned = nil; generation += 1; received = false; scheduled = false; timeout?.cancel(); wantsScan = false
        if scanning { manager?.stopScan() }
        scanning = false
        if let p = link { p.delegate = nil; manager.cancelPeripheralConnection(p) }
        link = nil; tx = nil; rx = nil; demo = false; loaded = false; armed = false
        connected = false; waiting = -2; sending = false; writing = false; ack = false; chunks = []
        resetSession(); note(message+volumeWarning+(interruptedWrite ? " • Resync before playback. Pending edits discarded." : ""))
    }
    // Run only during startup, before CoreBluetooth is initialized.
    static func checkResetEQ() -> Bool {
        let t=Radio()
        defer {resetSession()}
        t.example()
        // Exercise every band on every channel, including custom frequency and Q.
        for ch in 0..<8 {
            for band in 0..<31 {t.set(ch,band,band%2==0 ? 615 : 585)}
            t.set(ch,36,57)
            t.set(ch,72,120)
        }
        let original=t.draft
        func flat(_ channels:[Int]) -> [[Int]] {
            var result=original
            for ch in channels {
                for b in 0..<31 {
                    result[ch][b*8+2]=88;result[ch][b*8+3]=2
                }
            }
            return result
        }
        t.captureGains("A")
        t.resetEQ(2)
        t.captureGains("B")
        guard t.backupAvailable else {return false}
        t.restoreResetBackup()
        guard t.draft==original else {return false}
        t.recallGains("B")
        guard t.draft==flat([2]) else {return false}
        t.recallGains("A")
        guard t.draft==original else {return false}
        t.resetEQ(2)
        guard t.draft==flat([2]),!t.canResetEQ(2),t.canResetEQ() else {return false}
        t.restoreTune()
        guard t.draft==original else {return false}
        t.restoreTune(redo:true)
        guard t.draft==flat([2]) else {return false}
        t.restoreTune()
        t.togglePair(4)
        t.resetEQ(4)
        guard t.draft==flat([4,5]),t.isLinked(4) else {return false}
        t.restoreTune()
        guard t.draft==original else {return false}
        t.resetEQ()
        guard t.draft==flat(Array(0..<8)),!t.canResetEQ(),t.isLinked(4) else {return false}
        t.resetEQ() // no-op must not add history
        t.restoreTune()
        guard t.draft==original,t.canRedoTune else {return false}
        t.restoreTune(redo:true)
        guard t.draft==flat(Array(0..<8)) else {return false}
        t.restoreTune()
        t.set(0,0,601)
        guard !t.canRedoTune,t.livePending==0 else {return false}
        t.set(0,36,123)
        t.set(0,72,155)
        t.set(0,31,96)
        t.set(0,32,490)
        t.recallGains("A")
        guard t.field(0,36)==123,t.field(0,72)==155,t.field(0,31)==96,
              t.field(0,32)==490,t.field(0,0)==615 else {return false}
        t.stop()
        return t.gainSlots.isEmpty && !t.backupAvailable && t.batchSize==0
    }
    static func checkUndo() -> Bool {
        guard checkResetEQ() else {return false}
        let t = Radio()
        defer { resetSession() }
        t.example()
        let untouched=t.draft
        t.requestVolume()
        t.requestVolume(noise:5)
        t.requestVolume(noise:6)
        guard t.noiseValue==5, t.masterValue==30 else {return false}
        t.requestVolume(29)
        guard t.noiseValue==5 else {return false}
        guard t.masterValue==29, t.draft==untouched, !t.canUndoTune else {return false}
        t.togglePair(0)
        let original=t.draft
        t.pasteBand(0,3,650,296)
        t.setFrequency(0,5,"19")
        t.setFrequency(0,5,"20001")
        t.setFrequency(0,5,"57.5")
        guard t.draft==original,!t.canUndoTune else {return false}
        t.setFrequency(0,5,"57")
        var expected=original
        for c in 0...1 {expected[c][40]=57;expected[c][41]=0}
        guard t.draft==expected else {return false}
        t.restoreTune()
        guard t.draft==original else {return false}
        t.restoreTune(redo:true)
        guard t.draft==expected else {return false}
        let preset=Preset(format:"GTD1608A-outputs-1",rows:t.draft)
        guard let bytes=try? JSONEncoder().encode(preset),
              let decoded=try? JSONDecoder().decode(Preset.self,from:bytes) else {return false}
        t.example()
        t.stagePreset(decoded,source:"Test")
        guard t.draft==expected else {return false}
        t.example()
        t.set(1,0,570)
        let start = t.draft
        t.togglePair(0)
        t.pasteBand(0,3,620,155)
        guard t.field(0,3)==620,t.field(1,75)==155 else {return false}
        t.restoreTune()
        guard t.draft==start else {return false}
        let drag = UUID()
        t.set(0,0,610,gesture:drag)
        t.set(0,0,620,gesture:drag)
        let end = t.draft
        t.togglePair(0)
        t.restoreTune()
        guard t.draft == start, t.canRedoTune else { return false }
        t.restoreTune(redo:true)
        guard t.draft == end, t.field(1,0)==620 else { return false }
        t.restoreTune()
        t.set(0,32,510)
        guard !t.canRedoTune else { return false }
        t.restoreTune()
        guard t.draft == start else { return false }
        t.example()
        return !t.canUndoTune && !t.canRedoTune
    }
    static func checkPairs() -> Bool {
        let test=Radio()
        defer {resetSession()}
        test.example()
        for left in stride(from:0,to:8,by:2) {
            let right=left+1
            let before=test.draft
            test.togglePair(right)
            guard test.isLinked(left),test.draft==before else {return false}
            for field in 0...102 {
                let value:Int
                switch field {
                case 0...30: value=603
                case 36...66: value=1234+field
                case 31: value=72
                case 32: value=510
                case 33,67,68,70: value=1
                case 34: value=120
                case 35: value=10000
                case 69,71: value=3
                default: value=134
                }
                test.set(left+field%2,field,value)
                test.focusChanged(false)
                test.focusChanged(true)
                guard !test.paused,test.field(left,field)==value,test.field(right,field)==value else {return false}
            }
            test.togglePair(left)
            test.set(right,17,590)
            guard test.field(left,17)==603,test.field(right,17)==590 else {return false}
            test.togglePair(left)
            test.set(left,17,603)
            guard test.field(right,17)==603 else {return false}
            for ch in 0..<8 where ch/2 != left/2 {
                if test.draft[ch] != before[ch] {return false}
            }
        }
        return test.linkedPairs.count==4 && test.livePending==0
    }
    func example(){
        clearExportMessage()
        downloaded=0;nameChecks.removeAll();acknowledgedSlots.removeAll()
        stop("Offline"); sessionNames = [:]; history = []; events = []; finalState = []; firstPass = []; wire = []; demoSession(); demo = true; loaded = true; original = []; finalState=snapshot(); draft=finalState
        note("Demo • sample settings only")
    }
    func centralManager(_ central:CBCentralManager,didConnect p:CBPeripheral) {
        guard p === link else {return}
        stage("BLE connected - discovering AE30"); deadline(); p.discoverServices([service])
    }
    func centralManager(_ central:CBCentralManager,didFailToConnect p:CBPeripheral,error:Error?) {
        if p === link {stop("Connection failed - "+details(error))}
    }
    func centralManager(_ central:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?) {
        if p === link {stop("Disconnected during \(phase) - \(details(error))")}
    }
    func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?) {
        guard p === link else {return}
        guard error == nil, let s = p.services?.first(where:{$0.uuid == service}) else {stop("AE30 service missing - "+details(error));return}
        stage("Finding AE01 and AE02"); deadline()
        p.discoverCharacteristics([writeID,notifyID],for:s)
    }
    func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor s:CBService,error:Error?) {
        guard p === link else {return}
        guard error == nil, let w = s.characteristics?.first(where:{$0.uuid == writeID}),
              let r = s.characteristics?.first(where:{$0.uuid == notifyID}),
              w.properties.contains(.write) || w.properties.contains(.writeWithoutResponse),
              r.properties.contains(.notify) || r.properties.contains(.indicate) else {stop("Incompatible BLE characteristics - "+details(error));return}
        let mode: CBCharacteristicWriteType = w.properties.contains(.write) ? .withResponse : .withoutResponse
        let limit = p.maximumWriteValueLength(for:mode)
        guard limit >= 20 else {stop("BLE write capacity below 20 bytes");return}
        note("AE01 properties \(w.properties.rawValue), AE02 properties \(r.properties.rawValue), write capacity \(limit)")
        stage("Subscribing to AE02"); deadline()
        tx = w; rx = r; p.setNotifyValue(true,for:r)
    }
    func peripheral(_ p:CBPeripheral,didUpdateNotificationStateFor c:CBCharacteristic,error:Error?) {
        guard p === link, c === rx else {return}
        guard error == nil,c.isNotifying else {stop("Notifications unavailable - "+details(error));return}
        guard !notificationsStarted else {return}
        notificationsStarted = true
        stage("Notifications enabled - waiting for firmware query")
        let stamp = generation
        DispatchQueue.main.asyncAfter(deadline:.now()+(sessionSlow ? 1.0 : 0.25)) { [weak self] in
            guard let self = self, self.generation == stamp, self.connected else {return}
            self.read(-1)
        }
    }
    private func read(_ ch:Int){
        var bytes = [UInt8](repeating:0,count:24)
        let n = request(Int32(ch),&bytes)
        guard n > 0 else {stop("Request blocked");return}
        waiting = ch
        stage(ch < 0 ? "Checking firmware…" : "Reading CH \(ch+1) of 8")
        transmit(Array(bytes.prefix(Int(n))))
    }
    func refresh() {
        guard canManage && !demo && !pendingTest else {return}
        autoLabels = labelsOnConnect
        dspNames = [:]
        forgetMaster();resetEdits();armed = false; loaded = false; invalidateReads(); resetSession(); read(-1)
    }
    // Focus is informational. Only explicit user actions or transport errors stop edits.
    func focusChanged(_ active:Bool) {
        guard connected || demo else {return}
        history.append(clock+"s   "+(active ? "Foreground" : "Background")+" • pending \(livePending)")
        if history.count>1500 {history.removeFirst(100)}
    }
    func applyChanges(){
        guard canStage,!paused,presetPreview,checked,!demo,connected,!sending,livePending==0,ready() != 0 else {return}
        let list=changes
        guard !list.isEmpty else {return}
        for item in list {
            guard validGroup(Int32(item.ch),Int32(item.group),item.data) != 0 else {
                previewMessage="Invalid change. Refresh before continuing.";return
            }
        }
        armed=true;busy=true;completed=0;total=list.count;queue=list
        loaded=false;nextGroup()
    }
    func cancelQueue(){
        queue=[];armed=false
        if planned != nil {stop("Stopped before write. Reconnect to synchronize.")}
        else {note("Stopping after current readback")}
    }
    private func nextGroup(){
        if queue.isEmpty || !armed {
            busy=false;armed=false;loaded=true;waiting = -2;presetPreview=false;draft=finalState
            stage("\(completed) of \(total) changes verified")
            return
        }
        let item=queue.removeFirst()
        if recent[item.ch]>0 && ProcessInfo.processInfo.systemUptime-recent[item.ch] < 2 {
            commit(item)
        } else {
            planned=item;read(item.ch)
        }
    }
    private func channelBytes(_ ch:Int)->[Int] {
        (0..<296).map {Int(snapshotByte(Int32(ch),Int32($0)))}
    }
    private func commit(_ item:Change) {
        var bytes=[UInt8](repeating:0,count:24)
        let n=stageGroup(Int32(item.ch),Int32(item.group),item.data,&bytes)
        guard n==24 else {stop("Group blocked before transmission");return}
        writing=true;ack=false;waiting = -2
        stage("CH \(item.ch+1) • waiting for acknowledgment")
        transmit(bytes)
    }
    private func transmit(_ bytes:[UInt8]) {
        guard !sending else {stop("Transfer already active");return}
        deadline(); sending = true
        chunks = stride(from:0,to:bytes.count,by:20).map {Data(bytes[$0..<min($0+20,bytes.count)])}
        pump()
    }
    private func pump(){
        guard let p = link,let w = tx,sending else {return}
        if chunks.isEmpty {sending = false; advance();return}
        let response = w.properties.contains(.write)
        if !response && !p.canSendWriteWithoutResponse {return}
        let data = chunks.removeFirst()
        record("TX",data)
        p.writeValue(data,for:w,type:response ? .withResponse : .withoutResponse)
        if !response { later() }
    }
    private var scheduled = false
    private var notificationsStarted = false
    private func later(){
        let stamp = generation; scheduled = true
        DispatchQueue.main.asyncAfter(deadline:.now()+(sessionSlow ? 0.10 : 0.045)){ [weak self] in
            guard let self = self,self.generation == stamp else {return}
            self.scheduled = false; self.pump()
        }
    }
    func peripheralIsReady(toSendWriteWithoutResponse p:CBPeripheral){
        if p === link && !scheduled && tx?.properties.contains(.write) == false {pump()}
    }
    func peripheral(_ p:CBPeripheral,didWriteValueFor c:CBCharacteristic,error:Error?) {
        guard p === link,c === tx else {return}
        if let e = error {stop("BLE write failed - "+details(e));return}
        later()
    }
    private var received = false
    func peripheral(_ p:CBPeripheral,didUpdateValueFor c:CBCharacteristic,error:Error?){
        guard p === link,c === rx else {return}
        guard error == nil,let data = c.value else {stop("Notification error - "+details(error));return}
        record("RX",data)
        for byte in data {
            let result = Int(ingest(byte))
            if masterBusy && result != 0 {
                guard (21...23).contains(result),masterResult==0,chunks.isEmpty else {
                    stop("Master response changed or unsupported • disconnected")
                    return
                }
                masterResult=result
                continue
            }
            if result == -5 || result == -6 {
                stop(result == -5 ? "M\(memorySlot) reply mismatch at step \(memoryProgress+1)" : "M\(memorySlot) data mismatch at step \(memoryProgress+1)")
                return
            }
            if result == 20 {
                guard memorySlot>0,!received,chunks.isEmpty else {stop("Unexpected memory reply");return}
                received=true
                continue
            }
            if result == -4 {stop("Acknowledgment did not match the pending edit");return}
            if result < 0 {stop(result == -2 ? "Firmware mismatch • disconnected" : result == -3 ? "DSP rejected command • check settings" : "Invalid frame • disconnected");return}
            if (11...16).contains(result) {
                guard readingSlot==result-10,!received,chunks.isEmpty else {
                    stop("Unexpected preset label response");return
                }
                let raw = (0..<16).map {UInt8(labelByte(Int32($0)))}
                let bytes = Array(raw.prefix { $0 != 0 && $0 != 255 })
                let title = (String(bytes:bytes,encoding:.utf8) ?? String(decoding:bytes,as:UTF8.self))
                    .trimmingCharacters(in:.whitespacesAndNewlines)
                dspNames[readingSlot] = title.isEmpty ? "Unnamed" : title
                sessionNames["M\(readingSlot)"] = dspNames[readingSlot]
                received=true
            }
            if result == 10 {
                guard writing, chunks.isEmpty, !ack else {stop("Unexpected acknowledgment");return}
                ack = true
            }
            if result == 1 {
                guard waiting == -1, chunks.isEmpty, !received else {stop("Unexpected identity response");return}
                received = true
            }
            if (2...9).contains(result) {
                guard result-2 == waiting, chunks.isEmpty, !received else {
                    stop("Unexpected channel data • reconnect to synchronize");return
                }
                received = true
            }
        }
        advance()
    }
    private func advance(){
        guard !sending,connected else {return}
        if masterBusy {advanceVolume();return}
        if writing {
            guard ack else {return}
            writing = false; ack = false; received = false; read(Int(pendingChannel()));return
        }
        guard received else {return}
        received = false; timeout?.cancel()
        if memorySlot>0 {advanceMemory();return}
        if readingSlot>0 {
            if readingSlot<6 {requestLabel(readingSlot+1)}
            else {readingSlot=0;stage("Six names read • only the active tune is synced")}
            return
        }
        if let item = planned {
            let ch=item.ch
            planned = nil
            guard checked, (armed || liveItem != nil), waiting == ch, finalState[ch] == channelBytes(ch) else {
                stop("Channel changed since sync • edit cancelled");return
            }
            recent[ch]=ProcessInfo.processInfo.systemUptime
            if liveItem != nil {
                liveItem=nil
                if paused {notifyLive();waiting = -2;note("Paused before write");return}
                let range=(item.group*8)..<(item.group*8+8)
                if draft[ch][range]==finalState[ch][range] {
                    waiting = -2;dispatchLive();return
                }
                let latest=Change(ch:ch,group:item.group,data:draft[ch][range].map{UInt8($0)})
                liveItem=latest;notifyLive();commit(latest);return
            }
            commit(item); return
        }
        if pendingChannel() >= 0 {
            guard confirmEdit() == 1 else {stop("Readback differs • check DSP before continuing");return}
            stage("CH \(waiting+1) verified"); recent[waiting]=ProcessInfo.processInfo.systemUptime
            waiting = -2; finalState=snapshot(); verifiedWrites += 1
            if busy {completed += 1}
            if liveItem != nil {
                if batchSize>0 {batchDone+=1}
                liveItem=nil;notifyLive()
                if paused {draft=finalState;note("Paused • last write verified");return}
                dispatchLive();return
            }
            nextGroup();return
        }
        if (0..<8).contains(waiting) {recent[waiting]=ProcessInfo.processInfo.systemUptime}
        if waiting < 7 {read(waiting+1);return}
        guard ready() != 0 else {stop("Incomplete snapshot");return}
        waiting = -2; loaded = true
        if original.isEmpty {original = snapshot()}
        resetEdits();finalState = snapshot(); draft = finalState
        if secondPass {
            pendingTest = false; secondPass = false
            let changed = (0..<8).filter { firstPass[$0] != finalState[$0] }
            guard changed.isEmpty else {
                note("Changed channels: "+changed.map {String($0+1)}.joined(separator:", "))
                stop("Idle check mismatch. Export JSON before reconnecting."); return
            }
            checked = true
            stage("Live • idle check passed")
        } else if !checked && diagnostic {
            beginIdleCheck()
        } else {
            checked=true;stage("Live • 8 channels synchronized")
        }
        if checked {didSyncOutputs()}
        if checked && autoLabels {autoLabels=false;readLabels()}
    }
    private func snapshot()->[[Int]]{
        (0..<8).map {channelBytes($0)}
    }
    private func record(_ direction:String,_ data:Data) {
        wire.append(clock+" "+direction+" "+data.map{String(format:"%02X",$0)}.joined(separator:" "))
        if wire.count>4096 {wire.removeFirst(512)}
    }
    @Published private(set) var lastExportURL:URL?
    @Published private(set) var exportMessage = ""
    private struct SessionLog:Codable,Equatable {
        let version:String
        let status:String
        let events:[String]
        let linkedPairStarts:[Int]
        let verifiedGroups:Int
        let idleDiagnostic:Bool
        let presetLabelsRead:Int
        let presetNames:[String:String]
        let storedTunesDownloaded:Int
        let nameChecks:[Int]
        let acknowledgedMemoryWrites:[Int]
        let demo:Bool
        let slowTiming:Bool
        let initial:[[Int]]
        let lastCompleteSnapshot:[[Int]]
        let packets:[String]
        let os:String
    }
    private func sessionReport()->SessionLog {
        let links:[Int] = linkedPairs.sorted().map { $0*2+1 }
        return SessionLog(
            version:"0.11.1",status:status,events:history,linkedPairStarts:links,
            verifiedGroups:demo ? 0 : verifiedWrites,idleDiagnostic:diagnostic,
            presetLabelsRead:sessionNames.count,presetNames:sessionNames,
            storedTunesDownloaded:downloaded,nameChecks:nameChecks.sorted(),
            acknowledgedMemoryWrites:acknowledgedSlots.sorted(),demo:demo,slowTiming:sessionSlow,
            initial:original,lastCompleteSnapshot:finalState,packets:demo ? [] : wire,
            os:ProcessInfo.processInfo.operatingSystemVersionString)
    }
    func save(){
        let snapshot=sessionReport()
        do {
            let encoder=JSONEncoder()
            encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
            let data=try encoder.encode(snapshot)
            let fm=FileManager.default
            let base=try fm.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
            let folder=base.appendingPathComponent("GTDStudioBLE",isDirectory:true)
                .appendingPathComponent("Session Logs",isDirectory:true)
            try fm.createDirectory(at:folder,withIntermediateDirectories:true)
            let format=DateFormatter()
            format.locale=Locale(identifier:"en_US_POSIX")
            format.dateFormat="yyyyMMdd-HHmmss"
            let name="GTD-session-\(format.string(from:Date()))-\(UUID().uuidString.prefix(8)).json"
            let url=folder.appendingPathComponent(name)
            try data.write(to:url,options:.withoutOverwriting)
            let saved=try Data(contentsOf:url)
            let decoded=try JSONDecoder().decode(SessionLog.self,from:saved)
            guard saved==data,decoded==snapshot else {throw CocoaError(.fileReadCorruptFile)}
            lastExportURL=url
            exportMessage="Saved and verified \(name)"
        } catch {
            lastExportURL=nil
            exportMessage="Export failed • "+error.localizedDescription
        }
    }
    func showExport(){
        guard let url=lastExportURL else {return}
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
    func clearExportMessage(){
        exportMessage=""
        lastExportURL=nil
    }
}

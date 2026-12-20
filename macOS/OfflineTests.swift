import Foundation

@main
struct OfflineTests {
    static func main() {
        let result = runGTDTests()
        precondition(result == 0, "Protocol test failed at line \(result)")
        resetSession()
        precondition(Radio.checkPairs())
        precondition(Radio.checkUndo())
        let points = [CGPoint.zero, CGPoint(x: 0,y: 42), CGPoint.zero]
        func drag(_ mode: GraphMode, _ point: CGPoint = .zero) -> EQDrag? {
            EQDrag(points: points, start: point, selected: 2, mode: mode) { _ in 600 }
        }
        precondition(drag(.drag, CGPoint(x:0,y:20)) == nil)
        precondition(drag(.drag, points[1])?.band == 1)
        var selection = drag(.select)!
        precondition(selection.band == 2 && selection.target(dy: 90,height: 100,span: 60) == nil)
        precondition(GraphMode.allCases == [.select, .drag])
        precondition(EQDrag.hit(points:points,start:.zero,selected:2) == 2)
        precondition(EQDrag.hit(points:points,start:CGPoint(x:12,y:42),selected:0) == 1)
        precondition(EQDrag.hit(points:points,start:CGPoint(x:13,y:42),selected:0) == nil)
        precondition(EQDrag.hit(points:[],start:.zero,selected:0) == nil)
        var normal = drag(.drag)!
        precondition(normal.target(dy: 10,height: 200,span: 40) == 580)
        precondition(normal.target(dy: 999,height: 200,span: 60) == 400)
        precondition(normal.target(dy: -999,height: 200,span: 60) == 800)
        // Keyboard, scroll and fine-drag math (0.9.0)
        precondition(EQStep.gain(600,up:true,size:.normal) == 601)
        precondition(EQStep.gain(600,up:true,size:.fine) == 605)
        precondition(EQStep.gain(600,up:false,size:.coarse) == 580)
        precondition(EQStep.gain(658,up:true,size:.coarse) == EQStep.keyboardCeiling)
        precondition(EQStep.gain(EQStep.keyboardCeiling,up:true,size:.normal) == EQStep.keyboardCeiling)
        precondition(EQStep.gain(700,up:true,size:.normal) == 700 && EQStep.gain(700,up:false,size:.normal) == 699)
        precondition(EQStep.gain(401,up:false,size:.coarse) == 400)
        precondition(EQStep.size(option:true,shift:true) == .fine && EQStep.size(option:false,shift:true) == .coarse)
        let table = qValues
        precondition(table.count == 292)
        for (i,value) in table.enumerated() {
            precondition(EQStep.nearestQCode(value,table:table) == i+4)
            if i>0 {precondition(value < table[i-1])}
        }
        precondition(parseNumber(" −1,2 ") == -1.2)
        for bad in ["", "NaN", "inf", "1..2", "1e9", "--1", "+"] {precondition(parseNumber(bad)==nil)}
        for size in [EQStep.Size.fine,.normal,.coarse] {
            var code = 295
            while true {
                let next = EQStep.qCode(code,table:table,narrower:true,size:size)
                if next == code { break }
                precondition(next < code && (4...295).contains(next))
                code = next
            }
            precondition(code == 4)
            while true {
                let next = EQStep.qCode(code,table:table,narrower:false,size:size)
                if next == code { break }
                precondition(next > code && (4...295).contains(next))
                code = next
            }
            precondition(code == 295)
        }
        precondition(EQStep.nearestQCode(16.052,table:table) == 4 && EQStep.nearestQCode(0.429,table:table) == 295)
        precondition(EQStep.nearestQCode(0,table:table) == 4 && EQStep.nearestQCode(.nan,table:table) == 4)
        var fineDrag = drag(.drag)!
        precondition(fineDrag.target(dy:40,height:200,span:40) == 520)
        precondition(fineDrag.target(dy:40,height:200,span:40,fine:true) == 520)   // no jump when Shift goes down
        precondition(fineDrag.target(dy:50,height:200,span:40,fine:true) == 516)   // 5x slower
        precondition(fineDrag.target(dy:50,height:200,span:40,fine:false) == 516)  // no jump when Shift is released
        let plot = CGRect(x:34,y:8,width:692,height:174)
        let low = CGPoint(x:400,y:124)
        let neighbors = [low,CGPoint(x:300,y:99),CGPoint(x:500,y:103)]
        let box = eqLabelBox(plot:plot,dot:low,centers:neighbors,width:246)
        precondition(plot.contains(box) && !neighbors.contains(where:box.contains))
        for x in [plot.minX,plot.midX,plot.maxX] {
            for y in stride(from:plot.minY,through:plot.maxY,by:1) {
                let dot = CGPoint(x:x,y:y)
                let label = eqLabelBox(plot:plot,dot:dot,centers:[dot],width:330)
                precondition(plot.contains(label) && !label.insetBy(dx:-8,dy:-8).contains(dot))
            }
        }
        let radio = Radio()
        radio.example()
        let initial = radio.draft
        let id=UUID()
        for i in 1...10 { radio.stageKey(0,16,gain:600+i,id:id) }
        radio.stageKey(0,16,q:120,id:id)
        precondition(radio.draft==initial && radio.canUndoTune && !radio.canManage)
        precondition(radio.pendingValue(0,16)==610 && radio.pendingValue(0,88)==120)
        precondition(radio.pendingValue(1,16)==nil && radio.pendingValue(0,17)==nil)
        radio.stageKey(1,17,gain:590,id:UUID())
        precondition(radio.field(0,16)==610 && radio.field(0,88)==120)
        radio.restoreTune()
        precondition(!radio.hasKeyEdit && radio.field(0,16)==610)
        RunLoop.main.run(until:Date().addingTimeInterval(0.32))
        precondition(radio.draft[1]==initial[1])
        radio.restoreTune()
        precondition(radio.draft==initial)
        radio.stageKey(0,16,gain:624,id:UUID())
        radio.togglePair(0)
        precondition(radio.isLinked(0) && radio.field(0,16)==624 && radio.draft[1]==initial[1])
        radio.stageKey(0,16,gain:627,id:UUID())
        RunLoop.main.run(until:Date().addingTimeInterval(0.36))
        precondition(!radio.hasKeyEdit && radio.field(0,16)==627 && radio.field(1,16)==627)
        radio.stageKey(0,16,gain:633,id:UUID())
        radio.example()
        RunLoop.main.run(until:Date().addingTimeInterval(0.32))
        precondition(!radio.hasKeyEdit && radio.draft==initial && !radio.canUndoTune)
        for ch in 0..<8 {
            for b in 0..<31 {
                let raw=radio.field(ch,b)
                radio.stageKey(ch,b,gain:raw+1,id:UUID())
                radio.flushKeys()
                precondition(radio.field(ch,b)==raw+1)
                radio.restoreTune()
                precondition(radio.draft==initial)
            }
        }
        print("Passed 292 Q codes, entry validation, delayed edits, cancellation, linking, reset and 248 keyboard targets")
        for hz in [20,57,800,1234,20000] {
            let preview=ChannelCurve(radio,0,band:16,gainRaw:630,logHz:log(Double(hz)))
            let flat=ChannelCurve(radio,0,band:16,gainRaw:600,logHz:log(Double(hz)))
            precondition(abs(preview.eq(Double(hz))-flat.eq(Double(hz))-3)<1e-6)
            precondition(radio.draft==initial && radio.livePending==0)
        }
        let hz = Double(radio.field(0,52))
        let before = ChannelCurve(radio,0)
        let raw = radio.field(0,16)
        for tap in 1...10 {
            let live = ChannelCurve(radio,0,band:16,gainRaw:Double(raw+tap))
            let delta = Double(tap)/10
            precondition(abs(live.eq(hz)-before.eq(hz)-delta)<1e-7)
            precondition(abs(live.total(hz)-before.total(hz)-delta)<1e-7)
            precondition(radio.draft == initial)
        }
        print("Passed 10 consecutive pre-commit graph updates in both modes")
        for channel in 0..<8 {
            for band in 0..<31 {
                let hz = radio.field(channel,band+36)
                for (field,lo,hi) in [(band,400,800),(band+72,4,295)] {
                    radio.set(channel,field,lo)
                    precondition(radio.field(channel,field)==lo)
                    radio.set(channel,field,lo-1)
                    precondition(radio.field(channel,field)==lo)
                    radio.set(channel,field,hi)
                    radio.set(channel,field,hi+1)
                    precondition(radio.field(channel,field)==hi && radio.field(channel,band+36)==hz)
                    radio.restoreTune()
                    precondition(radio.field(channel,field)==lo)
                    radio.restoreTune(redo:true)
                    precondition(radio.field(channel,field)==hi)
                    radio.restoreTune()
                    radio.restoreTune()
                    precondition(radio.draft==initial && radio.livePending==0)
                }
            }
        }
        resetSession()
        print("Passed label placement and all 248 Demo band checks")
        print("Passed protocol, linked pairs, undo/redo and EQ gesture checks")
        print("Passed keyboard step, Q step and fine-drag checks")
    }
}

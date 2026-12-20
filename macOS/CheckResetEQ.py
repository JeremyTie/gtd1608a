"""Offline codec regression: flat and restore all 248 EQ groups, with full readback."""
from ctypes import CDLL, c_ubyte
from pathlib import Path
import os, subprocess, tempfile, sys
from functools import reduce
from operator import xor

root = Path(__file__).resolve().parent
codec = root / "Codec.c"
if not codec.exists():
    codec = root / "App" / "Codec.c"
with tempfile.TemporaryDirectory() as tmp:
    lib = Path(tmp)/"codec.so"
    subprocess.run([os.environ.get("CC","cc"),"-shared","-fPIC","-std=c11","-Wall","-Wextra","-Werror",str(codec),"-o",str(lib)],check=True)
    c=CDLL(str(lib))
    out=(c_ubyte*312)()
    def packet(command, kind, ch, group, data=b""):
        body=bytes([command,1,0,kind,ch,group,0,0])+len(data).to_bytes(2,"little")+bytes(data)
        return bytes([162,162,162,163])+body+bytes([reduce(xor,body,0),170])
    def feed(frame,expected):
        assert [r for b in frame if (r:=c.ingest(b))]==[expected]
    def word(row,pos,value):
        row[pos:pos+2]=value.to_bytes(2,"little")
    def verify(rows):
        for ch,row in enumerate(rows):
            assert bytes(c.snapshotByte(ch,j) for j in range(296))==row
    rows=[]
    for ch in range(8):
        row=bytearray(296)
        for b in range(31):
            word(row,b*8,20+b*600+ch)
            word(row,b*8+2,585 if b%2 else 615)
            word(row,b*8+4,14+b+ch)
        row[248]=ch%2
        row[249]=(ch+1)%2
        word(row,250,520-ch)
        word(row,252,48+ch)
        word(row,256,4000 if ch in (4,5) else 80)
        row[259]=3
        word(row,260,80 if ch>=6 else 20000)
        row[263]=3
        rows.append(bytes(row))
    c.resetSession()
    assert c.request(-1,out)==16
    feed(packet(102,4,136,119,b"DG2-680-31EQ-V100"),1)
    for ch,row in enumerate(rows):
        assert c.request(ch,out)==24
        feed(packet(102,3,ch,0,row),ch+2)
    assert c.ready()
    flat=[]
    for row in rows:
        next_row=bytearray(row)
        for b in range(31): word(next_row,b*8+2,600)
        flat.append(bytes(next_row))
    def apply(source,target):
        # Queue only different groups before dispatch. All other bytes must survive.
        groups=[(ch,b) for ch in range(8) for b in range(31)
                if source[ch][b*8:b*8+8]!=target[ch][b*8:b*8+8]]
        assert len(groups)==248
        for ch,b in groups:
            assert c.markLive(ch,b)==1
        assert c.liveCount()==248
        actual=list(source)
        for ch,b in groups:
            assert c.popLive()==ch*33+b
            pos=b*8
            data=target[ch][pos:pos+8]
            buf=(c_ubyte*8).from_buffer_copy(data)
            assert c.validGroup(ch,b,buf)
            assert c.stageGroup(ch,b,buf,out)==24
            assert bytes(out[:24])==packet(179,3,ch,b,data)
            feed(packet(100,3,ch,b),10)
            actual[ch]=actual[ch][:pos]+data+actual[ch][pos+8:]
            assert c.request(ch,out)==24
            feed(packet(102,3,ch,0,actual[ch]),ch+2)
            assert c.confirmEdit()==1
        assert c.liveCount()==0
        verify(target)
    apply(rows,flat); apply(flat,rows); apply(rows,flat)
    print("Passed 248 reset + 248 undo + 248 redo verified group writes; every other byte preserved.")
    # Simulate losing BLE after a partial reset. A fresh sync must never replay the queue.
    for cutoff in (0,1,30,31,123,247):
        c.resetSession()
        assert c.request(-1,out)==16
        feed(packet(102,4,136,119,b"DG2-680-31EQ-V100"),1)
        actual=list(rows)
        for ch,row in enumerate(rows):
            assert c.request(ch,out)==24
            feed(packet(102,3,ch,0,row),ch+2)
        for k in range(248): assert c.markLive(k//31,k%31)
        for k in range(cutoff+1):
            ch,b=divmod(k,31)
            assert c.popLive()==ch*33+b
            pos=b*8
            data=flat[ch][pos:pos+8]
            assert c.stageGroup(ch,b,(c_ubyte*8).from_buffer_copy(data),out)==24
            actual[ch]=actual[ch][:pos]+data+actual[ch][pos+8:]
            if k==cutoff: break  # device changed, acknowledgement lost
            feed(packet(100,3,ch,b),10)
            assert c.request(ch,out)==24
            feed(packet(102,3,ch,0,actual[ch]),ch+2)
            assert c.confirmEdit()==1
        c.resetSession()
        assert c.liveCount()==0 and c.pendingChannel()==-1 and not c.ready()
        assert c.request(-1,out)==16
        feed(packet(102,4,136,119,b"DG2-680-31EQ-V100"),1)
        for ch,row in enumerate(actual):
            assert c.request(ch,out)==24
            feed(packet(102,3,ch,0,row),ch+2)
        assert c.ready() and c.liveCount()==0 and c.popLive()==-1
        verify(actual)
    print("Passed six interrupted batches and read-only resyncs, including lost acknowledgements.")
    block=bytes([4,7,35,0,2,42,29,11])
    assert c.masterRequest(-1,out)==24
    feed(packet(102,4,144,0,block),23)
    assert c.noiseGrade()==2
    assert c.noiseRequest(4,out)==24
    feed(packet(102,4,144,0,block),21)
    assert c.masterNext(out)==24
    assert bytes(out[:24])==packet(179,4,144,0,block[:4]+bytes([4])+block[5:])
    feed(packet(100,4,144,0),22)
    assert c.masterNext(out)==24
    feed(packet(102,4,144,0,block),-7)
    assert c.noiseGrade()==-1 and c.masterLevel()==-1
    assert c.masterRequest(-1,out)==24
    feed(packet(102,4,144,0,block),23)
    assert c.noiseRequest(1,out)==24
    c.resetSession()
    assert not c.masterNext(out) and c.noiseGrade()==-1 and c.liveCount()==0
    print("Passed Noise mismatch and interrupted global transaction.")

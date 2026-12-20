"""Offline only. Pass one or more exported session logs. No Bluetooth required."""
from pathlib import Path
import sys, ctypes as ct, json, subprocess, tempfile
from functools import reduce
from operator import xor
src=Path(__file__).resolve().parent.parent/'App'
def process(lib,path):
    log=json.loads(path.read_text())
    frames=[]
    for line in log['packets']:
        t,d,data=line.split(' ',2)
        if not frames or frames[-1][0]!=d: frames.append((d,bytearray()))
        frames[-1][1].extend(bytes.fromhex(data))
    assert len(frames)%2==0
    lib.resetSession()
    mem=None
    out=(ct.c_ubyte*312)()
    writes=saves=labels=sync=0
    levels=[]
    phase=0
    def check(n,p):
        assert bytes(out[:n])==p, (i,n,p[:14],bytes(out[:14]))
    for i in range(0,len(frames),2):
        dr,p=frames[i]
        direction,reply=frames[i+1]
        assert (dr,direction)==('TX','RX')
        for x in (p,reply):
            assert x[:4]==bytes.fromhex('a2 a2 a2 a3') and x[-1]==170
            assert len(x)==16+int.from_bytes(x[12:14],'little') and reduce(xor,x[4:-1])==0
        cmd,slot,ch,g=p[4],p[6],p[8],p[9]
        # A confirmed 0.8.2 hardware operation begins with two reads of the same name.
        if mem is None and slot and ch==134 and i+2<len(frames) and frames[i+2][1]==p:
            mem=slot
            assert lib.beginMemory(mem)
        if mem is not None:
            if lib.memoryStep()==1:
                label=bytes(frames[i+2*17][1][14:-2]).rstrip(b'\0')
                assert lib.authorizeMemory(mem,ct.c_char_p(label),len(label))
            check(lib.nextMemory(out,312),p)
            expected=20
        elif ch==144 and p[7]==4:
            if phase:
                check(lib.masterNext(out),p)
                expected=22 if phase==21 else 23
            else:
                following=frames[i+2][1] if i+2<len(frames) else b""
                writing=len(following)==24 and following[4]==179 and following[7:9]==bytes([4,144])
                if writing and following[18]!=reply[18]:
                    check(lib.noiseRequest(following[18],out),p)
                else:
                    check(lib.masterRequest(following[16] if writing else -1,out),p)
                expected=21 if writing else 23
            phase=0 if expected==23 else expected
        elif cmd==180 and ch==134:
            check(lib.presetLabelRequest(slot,out),p)
            expected=10+slot
            labels+=1
        elif cmd==180:
            if ch==136:
                lib.resetSession()
                sync+=1
            check(lib.request(-1 if ch==136 else ch,out),p)
            expected=1 if ch==136 else ch+2
        else:
            assert cmd==179 and slot==0
            payload=(ct.c_ubyte*8).from_buffer_copy(p[14:22])
            check(lib.stageGroup(ch,g,payload,out),p)
            expected=10
        results=[code for b in reply if (code:=lib.ingest(b))!=0]
        assert results==[expected],(i,results,expected)
        if expected==23:
            assert lib.masterLevel()==reply[16]
            levels.append(lib.masterLevel())
        if mem is not None:
            if lib.memoryStep()==28:
                lib.endMemory()
                mem=None
                saves+=1
        elif 2<=expected<=9 and lib.pendingChannel()>=0:
            assert lib.confirmEdit()==1
            writes+=1
    assert mem is None and not phase and lib.ready()
    assert [[lib.snapshotByte(ch,k) for k in range(296)] for ch in range(8)]==log['lastCompleteSnapshot']
    if levels:print('Verified master readings',levels)
    print(path.name, sync,'syncs,',labels,'label reads,',writes,'live writes,',saves,'save sequences, final snapshot OK')
with tempfile.TemporaryDirectory() as tmp:
    so=Path(tmp)/'codec.so'
    subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2','-DGTD_APP','-fPIC','-dynamiclib' if sys.platform=='darwin' else '-shared',str(src/'Codec.c'),str(src/'Tests.c'),'-o',str(so)],check=True)
    lib=ct.CDLL(str(so))
    assert lib.runGTDTests()==0
    print('Embedded C checks passed')
    for path in sys.argv[1:]:process(lib,Path(path))


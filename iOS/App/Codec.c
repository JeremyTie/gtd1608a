#include "Codec.h"
// Single instance, main queue only. Fields 0..30 = EQ, 31 = delay,
// 32 = output gain, 33 = polarity, 34/35 = HPF/LPF frequency.
static Byte buf[816],state[8][296],expected[296];
enum {IDLE, READ_LEVEL, RECHECK, WRITE_READY, WAIT_ACK, VERIFY_READY, VERIFY};
static int volumePhase, volumeKnown, targetLevel, targetOffset;
static Byte globalBlock[8];
static int ms=-1,slotID,authorized,inFlight;
static int pendingGroup;
static int count,mask,known,pending=-1,simulation;
static int word(const Byte *p){return p[0]+256*p[1];}
static void put(Byte *p,int v){p[0]=v&255;p[1]=v>>8;}
static Byte checksum(Byte *p,int n){Byte x=0;for(int i=0;i<n;i++)x^=p[i];return x;}
// Single-thread FIFO. Each (output, parameter group) can be queued once.
// Values stay in the editor. Read the newest group only on dispatch.
static int keys[264],head,used;
static Byte queued[264];
void clearLive(void){
 head=used=0;
 for(int i=0;i<264;i++)queued[i]=0;
}
int markLive(int ch,int group){
 if(ch<0||ch>=8||group<0||group>=33||simulation||!known||volumePhase!=IDLE||ms>=0)return 0;
 int key=ch*33+group;
 if(!queued[key]){
  if(used>=264)return 0;
  keys[(head+used)%264]=key;used++;queued[key]=1;
 }
 return 1;
}
int liveCount(void){return used;}
int popLive(void){
 if(!used||!ready())return -1;
 int key=keys[head];head=(head+1)%264;used--;queued[key]=0;return key;
}
void resetSession(void){clearMaster();endMemory();clearLive();count=mask=known=simulation=0;pending=-1;}
int ready(void){return known && mask==255 && pending<0;}
int identified(void){return known;}
int pendingChannel(void){return pending;}
int synced(int ch){return ch>=0 && ch<8 && (mask & (1<<ch));}
int snapshotByte(int ch,int i){return synced(ch)&&i>=0&&i<296?state[ch][i]:-1;}
static int frame(Byte *o,int cmd,int type,int ch,int id,Byte *p){
 int n=p?8:0;
 o[0]=o[1]=o[2]=0xa2;o[3]=0xa3;o[4]=cmd;o[5]=1;o[6]=0;
 o[7]=type;o[8]=ch;o[9]=id;o[10]=o[11]=0;put(o+12,n);
 for(int i=0;i<n;i++)o[14+i]=p[i];
 o[14+n]=checksum(o+4,10+n);o[15+n]=0xaa;return n+16;
}
int request(int ch,Byte *o){
 if(simulation||volumePhase!=IDLE||ms>=0||!o)return 0;
 if(ch==-1 && !known)return frame(o,180,4,136,119,0);
 if(!known||ch<0||ch>=8||(pending>=0&&ch!=pending))return 0;
 Byte blank[8]={0};return frame(o,180,3,ch,0,blank);
}
// LoadData reads UserGroup names separately from the active output data.
static Byte label[16];
int labelByte(int index){return index>=0 && index<16 ? label[index] : -1;}
int presetLabelRequest(int slot, Byte *out){
 if(volumePhase!=IDLE||ms>=0||!ready()||simulation||!out||slot<1||slot>6)return 0;
 int n=frame(out,180,4,134,0,0);
 out[6]=(Byte)slot;
 out[14]=checksum(out+4,10);
 return n;
}
// Reading stored outputs can recall a tune. Stored reads require explicit recall authorization.
// 0 name, 1 recheck name after consent, 2..9 live check, 10..18 write,
// 19 verify name, 20..27 recheck active rows. No claim of flash readback.
// Recall shares the name checks and live preflight, then reads the
// selected outputs (10..17) and the resulting active outputs (18..25).
static int recall;
static Byte stored[8][296],active[8][296];
int authorizeRecall(int slot){
 if(ms!=1||slot!=slotID||inFlight||authorized||!ready()||used||count)return 0;
 recall=authorized=1;return 1;
}
int recalledByte(int ch,int pos){
 return recall&&ms==26&&ch>=0&&ch<8&&pos>=0&&pos<296?stored[ch][pos]:-1;
}
static Byte oldTitle[16],newTitle[16];
void endMemory(void){ms=-1;recall=0;slotID=authorized=inFlight=0;}
int memoryStep(void){return ms;}
int beginMemory(int slot){
 if(volumePhase!=IDLE||ms!=-1||count||!ready()||simulation||used||slot<1||slot>6)return 0;
 slotID=slot;ms=0;authorized=inFlight=0;return 1;
}
int authorizeMemory(int slot,const Byte *name,int len){
 if(ms!=1||authorized||inFlight||slot!=slotID||!name||len<1||len>15||name[0]==32||name[len-1]==32)return 0;
 for(int i=0;i<len;i++)if(name[i]<32||name[i]>126)return 0;
 for(int i=0;i<16;i++)newTitle[i]=i<len?name[i]:0;
 authorized=1;return 1;
}
static int isTitle(void){return ms==0||ms==1||(!recall&&(ms==18||ms==19));}
static int isActiveRow(void){return (ms>=2&&ms<=9)||ms>=(recall?18:20);}
static int isStore(void){return !recall&&ms>=10&&ms<=18;}
static int rowID(void){
 if(isTitle())return 134;
 return ms<10?ms-2:ms<18?ms-10:ms-(recall?18:20);
}
int nextMemory(Byte *out,int capacity){
 if(ms<0||ms>=(recall?26:28)||inFlight||!ready()||used||count||!out||capacity<312||(ms>=1&&!authorized))return 0;
 int ch=rowID(),n=isStore()?(isTitle()?16:296):(isActiveRow()?8:0);
 frame(out,isStore()?179:180,isTitle()?4:3,ch,0,0);
 out[6]=isActiveRow()?0:(Byte)slotID;put(out+12,n);
 for(int i=0;i<n;i++)out[14+i]=!isStore()?0:isTitle()?newTitle[i]:state[ch][i];
 out[14+n]=checksum(out+4,10+n);out[15+n]=170;
 inFlight=1;return n+16;
}
static int memoryReply(int n){
 if(!inFlight||ms<0||ms>=(recall?26:28)||buf[5]!=1||buf[6]!=(isActiveRow()?0:slotID)||
    buf[7]!=(isTitle()?4:3)||buf[8]!=rowID()||buf[9]!=0)return -5;
 Byte *p=buf+14;
 if(isStore()){
  if(buf[4]!=100||n!=0)return -5;
 }else if(buf[4]!=102)return -5;
 else if(isTitle()){
  if(n!=15&&n!=16)return -5;
  for(int i=0;i<16;i++){
   Byte v=i<n?p[i]:0;
   if(ms==0)oldTitle[i]=v;
   else if(v!=(ms==1?oldTitle[i]:newTitle[i]))return -6;
   label[i]=v;
  }
 }else{
  if(n!=296)return -5;
  int c=rowID();
  if(recall&&ms>=10){
   Byte *row=ms<18?stored[c]:active[c];
   for(int i=0;i<296;i++)row[i]=p[i];
   if(ms==25){
    for(int k=0;k<8;k++)for(int i=0;i<296;i++)state[k][i]=active[k][i];
   }
  }else for(int i=0;i<296;i++){
   if(p[i]!=state[c][i])return -6;
  }
 }
 inFlight=0;ms++;return 20;
}
// Windows VOL is a separate global block. Never synthesize its other fields.
void clearMaster(void){volumeKnown=0;volumePhase=IDLE;}
int masterLevel(void){return volumeKnown && volumePhase==IDLE ? globalBlock[2] : -1;}
// Windows combo 0x46e1d1 stores the selection at global base + 4.
int noiseGrade(void){
 return volumeKnown && volumePhase==IDLE && globalBlock[4]<=5 ? globalBlock[4] : -1;
}
static int masterAvailable(void){
 return !simulation && ms<0 && !used && !count && ready();
}
int masterRequest(int target,Byte *out){
 if(!out || !masterAvailable() || volumePhase!=IDLE || target < -1 || target>60)return 0;
 if(target>=0 && (!volumeKnown || target==masterLevel()))return 0;
 targetOffset=2;
 targetLevel=target;
 volumePhase=target<0 ? READ_LEVEL : RECHECK;
 Byte zero[8]={0};
 return frame(out,180,4,144,0,zero);
}
int noiseRequest(int grade,Byte *out){
 if(grade<0||grade>5||noiseGrade()<0||grade==noiseGrade()||!out||!masterAvailable())return 0;
 targetOffset=4;
 targetLevel=grade;
 volumePhase=RECHECK;
 Byte zero[8]={0};
 return frame(out,180,4,144,0,zero);
}
int masterNext(Byte *out){
 if(!out || !masterAvailable())return 0;
 if(volumePhase==WRITE_READY){
  globalBlock[targetOffset]=(Byte)targetLevel;
  volumePhase=WAIT_ACK;
  return frame(out,179,4,144,0,globalBlock);
 }
 if(volumePhase!=VERIFY_READY)return 0;
 volumePhase=VERIFY;
 Byte zero[8]={0};
 return frame(out,180,4,144,0,zero);
}
static int volumeReply(int n){
 if(buf[5]!=1||buf[6]||buf[7]!=4||buf[8]!=144||buf[9]||buf[10]||buf[11])return -7;
 if(volumePhase==WAIT_ACK){
  if(buf[4]!=100||n!=0)return -7;
  volumePhase=VERIFY_READY;return 22;
 }
 if(volumePhase!=READ_LEVEL && volumePhase!=RECHECK && volumePhase!=VERIFY)return -7;
 if(buf[4]!=102||n!=8||word(buf+16)>60)return -7;
 for(int i=0;i<8;i++){
  if(volumePhase!=READ_LEVEL && globalBlock[i]!=buf[14+i])return -7;
 }
 if(volumePhase==RECHECK){volumePhase=WRITE_READY;return 21;}
 for(int i=0;i<8;i++)globalBlock[i]=buf[14+i];
 volumeKnown=1;volumePhase=IDLE;return 23;
}
// -1 malformed, -2 incorrect model, -3 negative acknowledgment,
// 1 identity, 2..9 channel updates, 10 device ACK.
int ingest(Byte b){
 if(simulation)return 0;
 if(count<3){count=b==162?count+1:0;return 0;}
 if(count==3 && b!=163){if(b!=162)count=0;return 0;}
 buf[count++]=b;
 if(count<14)return 0;
 int n=word(buf+12);
 if(n>800){count=0;return -1;}
 if(count<16+n)return 0;
 count=0;
 if(b!=170||checksum(buf+4,10+n)!=buf[14+n])return -1;
 if(buf[5]!=1 || buf[10]!=0 || buf[11]!=0)return -1;
 if(buf[4]==101)return -3;
 if(volumePhase!=IDLE){
  int result=volumeReply(n);
  if(result<0)clearMaster();
  return result;
 }
 if(ms>=0)return memoryReply(n);
 if(buf[4]==100){
  if(n!=0||buf[6]!=0)return -4;
  if(pending>=0 && (buf[7]!=3||buf[8]!=pending||buf[9]!=pendingGroup))return -4;
  return 10;
 }
 if(buf[4]!=102)return 0;
 Byte *p=buf+14;int ch=buf[8];
 if(known && buf[7]==4 && ch==134){
  if((n!=15 && n!=16)||buf[6]<1||buf[6]>6||buf[9]!=0)return -1;
  for(int i=0;i<16;i++)label[i]=i<n?p[i]:0;
  return 10+buf[6];
 }
 if(buf[7]==4 && ch==136){
  if(buf[6]!=0||buf[9]!=119)return -1;
  static const char token[]="DG2-680-31EQ-V";
  for(int i=0;i+14<=n && i<=3;i++){
   int j=0;while(j<14&&p[i+j]==token[j])j++;
   if(j==14){known=1;return 1;}
  }
  resetSession();return -2;
 }
 if(known && buf[7]==3 && ch<8){
  if(n!=296||buf[6]!=0||buf[9]!=0||(pending>=0 && ch!=pending))return -1;
  for(int i=0;i<296;i++)state[ch][i]=p[i];
  mask|=1<<ch;return 2+ch;
 }
 return 0;
}
int valueAt(int ch,int f){
 if(!synced(ch)||f<0||f>102)return -1;
 Byte *p=state[ch];
 if(f<31)return word(p+8*f+2);
 if(f>=72)return word(p+8*(f-72)+4);
 if(f==67)return p[248];
 if(f>=68){static const int pos[]={258,259,262,263};return p[pos[f-68]];}
 if(f>=36)return word(p+8*(f-36));
 return f==31?word(p+252):f==32?word(p+250):f==33?p[249]:f==34?word(p+256):word(p+260);
}
int prepareEdit(int ch,int f,int d,Byte *out){
 if(!ready()||simulation||!synced(ch)||f<0||f>33|| (d!=1&&d!=-1))return 0;
 // A group write also re-sends adjacent fields. Refuse unrecognized values.
 int maxGain = ch<6 ? 600 : 660;
 if(valueAt(ch,32)>maxGain||valueAt(ch,31)>960||valueAt(ch,33)>1)return 0;
 int old=valueAt(ch,f),v=old+d;
 if(f<31 && (old<400||old>800||v<400||v>800||valueAt(ch,f+36)<10||valueAt(ch,f+36)>24000))return 0;
 if(f==31 && (v<0||old>960||v>960))return 0;
 if(f==32 && (old>maxGain||v<0||v>maxGain))return 0;
 if(f==33 && (old>1||v<0||v>1))return 0;
 int id=f<31?f:31;
 Byte data[8];for(int i=0;i<8;i++)data[i]=state[ch][8*id+i];
 if(f==33)data[1]=v;
 else put(data+(f==31?4:2),v);
 return stageGroup(ch,id,data,out);
}
int confirmEdit(void){
 if(pending<0||!synced(pending))return 0;
 for(int i=0;i<296;i++)if(expected[i]!=state[pending][i]){resetSession();return -1;}
 pending=-1;return 1;
}
void demoSession(void){
 resetSession();simulation=known=1;mask=255;
 for(int c=0;c<8;c++){
  Byte *p=state[c];for(int i=0;i<296;i++)p[i]=0;
  static const int hz[]={20,25,31,40,50,63,80,100,125,160,200,250,315,400,500,630,800,1000,1250,1600,2000,2500,3150,4000,5000,6300,8000,10000,12500,16000,20000};
  for(int j=0;j<31;j++){put(p+8*j,hz[j]);put(p+8*j+4,112);put(p+8*j+2,600+((j+c)%9-4)*2);}
  put(p+250,470);put(p+252,6+c);put(p+256,c>=4&&c<6?5000:60);put(p+260,c>=6?90:20000);
 }
}


// Only parameters explicitly exposed in the editor may change, and values must fit the wire format.
int validGroup(int ch,int g,const Byte *data){
 // During readback only draft validation can inspect the last verified row.
 // stageGroup still requires ready() and cannot start an overlapping write.
 if(!data||ch<0||ch>=8||(!synced(ch)&&ch!=pending)||g<0||g>32)return 0;
 const Byte *p=state[ch]+8*g;
 if(g<31){
  if(p[6]!=data[6] || p[7]!=data[7])return 0;
  // Band centre is a little-endian Hz word. Leave unknown filter types untouched.
  if(word(data)!=word(p) && (p[7]!=0 || word(data)<20 || word(data)>20000
      || word(p)<20 || word(p)>20000))return 0;
  int bw=word(data+4);
  if(bw!=word(p+4) && (bw<4 || bw>295 || p[7]!=0 || word(p+4)<4 || word(p+4)>295))return 0;
  return word(p)>=10&&word(p)<=24000&&word(data+2)>=400&&word(data+2)<=800;
 }
 if(g==31){
  return data[0]<=1&&data[1]<=1&&word(data+2)<=(ch<6?600:660)
    &&word(data+4)<=960&&word(data+6)==word(p+6);
 }
 // Crossover: only the wire format is checked (frequency 20-20000, filter
 // type 0-2, slope 0-8). There is no speaker protection here.
 for(int i=0;i<=4;i+=4){
  if(word(data+i)<20||word(data+i)>20000||data[i+2]>2||data[i+3]>8)return 0;
 }
 return 1;
}
int stageGroup(int ch,int g,const Byte *data,Byte *out){
 if(volumePhase!=IDLE||ms>=0||!ready()||simulation||!validGroup(ch,g,data)||!out)return 0;
 int changed=0;
 for(int i=0;i<296;i++)expected[i]=state[ch][i];
 for(int j=0;j<8;j++){
  int k=g*8+j;
  if(data[j]!=expected[k])changed=1;
  expected[k]=data[j];
 }
 if(!changed)return 0;
 pending=ch;pendingGroup=g;mask&=~(1<<ch);
 return frame(out,179,3,ch,g,expected+g*8);
}

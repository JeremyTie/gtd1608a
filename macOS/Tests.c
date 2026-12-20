#include "Codec.h"
#define CHECK(x) do{if(!(x))return __LINE__;}while(0)
static Byte tx[24],response[312],baseline[296];
static int feed(int size,int corrupt){
 Byte check=0;
 for(int j=4;j<size-2;j++) check^=response[j];
 response[size-2]=check^corrupt;
 response[size-1]=170;
 int result=0;
 for(int j=0;j<size;j++){
   result=ingest(response[j]);
   if(result && j<size-1)return -100;
 }
 return result;
}
static int reply(int ch){
 response[7]=3;response[8]=ch;response[9]=0;response[12]=40;response[13]=1;
 for(int j=0;j<296;j++)response[j+14]=baseline[j];
 return feed(312,0);
}
int runGTDTests(void){
 for(int j=0;j<296;j++)baseline[j]=0;
 for(int j=0;j<312;j++)response[j]=0;
 resetSession();
 CHECK(!ready()&&!request(0,tx)&&!prepareEdit(0,0,1,tx));
 CHECK(request(-1,tx)==16);
 static const Byte version[]={162,162,162,163,180,1,0,4,136,119,0,0,0,0,78,170};
 for(int i=0;i<16;i++){CHECK(tx[i]==version[i]);response[i]=tx[i];}
 response[4]=102;response[12]=17;
 static const char model[]="DG2-680-31EQ-V100";
 for(int i=0;i<17;i++)response[14+i]=model[i];
 CHECK(feed(33,1)==-1&&!identified());
 response[14]='X';CHECK(feed(33,0)==-2&&!identified());response[14]='D';
 CHECK(feed(33,0)==1&&identified());
 for(int i=0;i<31;i++){
  baseline[8*i]=232;baseline[8*i+1]=3;baseline[8*i+2]=88;baseline[8*i+3]=2;
  baseline[8*i+4]=99;baseline[8*i+6]=7;
 }
 baseline[250]=94;baseline[251]=0;baseline[252]=6;baseline[256]=80;
 for(int c=0;c<8;c++){
  CHECK(!ready()&&request(c,tx)==24&&tx[4]==180&&tx[8]==c&&tx[12]==8);
  CHECK(reply(c)==2+c);
 }
 response[5]=2;CHECK(feed(312,0)==-1);response[5]=1;
 response[9]=1;CHECK(feed(312,0)==-1);response[9]=0;
 response[10]=1;CHECK(feed(312,0)==-1);response[10]=0;
 CHECK(ready()&&valueAt(7,34)==80&&valueAt(0,36)==1000);
 CHECK(!prepareEdit(0,34,1,tx)&&!prepareEdit(8,0,1,tx)&&!prepareEdit(0,2,4,tx));
 baseline[250]=88;baseline[251]=2;CHECK(reply(0)==2&&!prepareEdit(0,32,1,tx));
 baseline[250]=0;baseline[251]=0;CHECK(reply(0)==2&&!prepareEdit(0,32,-1,tx));
 baseline[250]=89;baseline[251]=2;CHECK(reply(0)==2&&!prepareEdit(0,31,1,tx)&&!prepareEdit(0,32,-1,tx));
 baseline[250]=148;CHECK(reply(6)==8&&!prepareEdit(6,32,1,tx));
 baseline[250]=149;CHECK(reply(7)==9&&!prepareEdit(7,32,-1,tx));
 baseline[250]=94;baseline[251]=0;CHECK(reply(6)==8&&reply(7)==9);
 baseline[252]=192;baseline[253]=3;
 CHECK(reply(0)==2&&!prepareEdit(0,31,1,tx));
 baseline[252]=0;baseline[253]=0;CHECK(reply(0)==2&&!prepareEdit(0,31,-1,tx));
 baseline[252]=6;baseline[249]=2;CHECK(reply(0)==2&&!prepareEdit(0,33,-1,tx));
 baseline[249]=0;baseline[2]=144;baseline[3]=1;
 CHECK(reply(0)==2&&!prepareEdit(0,0,-1,tx));
 baseline[2]=32;baseline[3]=3;CHECK(reply(0)==2&&!prepareEdit(0,0,1,tx));
 baseline[2]=88;baseline[3]=2;CHECK(reply(0)==2);
 response[4]=100;response[12]=response[13]=0;CHECK(feed(16,0)==10);
 response[4]=101;CHECK(feed(16,0)==-3);
 response[4]=102;CHECK(feed(16,0)==-1);
 CHECK(!presetLabelRequest(0,tx)&&!presetLabelRequest(7,tx));
 for(int slot=1;slot<=6;slot++){
  CHECK(presetLabelRequest(slot,tx)==16&&tx[4]==180&&tx[6]==slot&&tx[7]==4&&tx[8]==134);
  CHECK(tx[14]==(180^1^slot^4^134));
  for(int j=0;j<14;j++)response[j]=tx[j];
  response[4]=102;response[12]=16;
  for(int j=0;j<16;j++)response[14+j]=(Byte)(slot+j);
  CHECK(feed(32,0)==10+slot&&labelByte(0)==slot&&labelByte(15)==slot+15);
  response[12]=15;
  CHECK(feed(31,0)==10+slot&&labelByte(14)==slot+14&&labelByte(15)==0);
  response[12]=16;
 }
 response[6]=0;CHECK(feed(32,0)==-1);
 response[6]=1;response[12]=14;CHECK(feed(30,0)==-1);
 response[6]=0;
 CHECK(beginMemory(6)&&!beginMemory(1));
 CHECK(nextMemory(response,312)==16&&response[4]==180&&response[6]==6&&response[8]==134);
 response[4]=102;response[12]=15;
 CHECK(feed(31,0)==20);
 CHECK(memoryStep()==1&&!nextMemory(response,312)&&!authorizeMemory(5,baseline,5));
 endMemory();response[6]=0;
 // Exercise the complete recall path with distinct per-channel data.
 for(int slot=1;slot<=6;slot++){
  CHECK(beginMemory(slot)&&!authorizeRecall(slot));
  for(int step=0;step<26;step++){
   int c=step<2?134:(step-2)%8;
   int storedRow=step>=10&&step<18;
   if(step==1){
    CHECK(!nextMemory(response,312)&&!authorizeRecall(slot%6+1));
    CHECK(authorizeRecall(slot)&&!authorizeRecall(slot));
    CHECK(!authorizeMemory(slot,(const Byte*)"Name",4));
   }
   CHECK(memoryStep()==step&&recalledByte(0,0)==-1);
   int size=nextMemory(response,312);
   CHECK(size==((storedRow||step<2)?16:24));
   CHECK(response[4]==180&&response[6]==((storedRow||step<2)?slot:0));
   CHECK(response[8]==c&&response[9]==0&&response[7]==(step<2?4:3));
   CHECK(!nextMemory(response,312));
   response[4]=102;
   if(step<2){
    response[12]=15;
    for(int j=0;j<15;j++)response[14+j]=(Byte)(slot+j);
    CHECK(feed(31,0)==20);
   }else{
    response[12]=40;response[13]=1;
    for(int j=0;j<296;j++)response[14+j]=(Byte)snapshotByte(c,j);
    if(step>=10)response[16]=(Byte)(80+slot+c);
    if(step==25&&slot==6)response[16]=90;
    CHECK(feed(312,0)==20);
   }
  }
  CHECK(memoryStep()==26&&!nextMemory(response,312));
  for(int c=0;c<8;c++){
   CHECK(recalledByte(c,2)==80+slot+c);
   CHECK(snapshotByte(c,2)==((slot==6&&c==7)?90:80+slot+c));
  }
  endMemory();
  CHECK(recalledByte(0,0)==-1);
 }
 response[6]=0;response[4]=102;
 for(int c=0;c<8;c++)CHECK(reply(c)==2+c);
 // Global VOL read, fresh comparison, ACK and full block verification.
 Byte keep[8]={2,7,35,0,9,1,4,8};
 CHECK(!masterRequest(20,tx)&&!masterRequest(61,tx));
 CHECK(masterRequest(-1,tx)==24 && tx[4]==180 && tx[7]==4 && tx[8]==144);
 CHECK(!markLive(0,1)&&!beginMemory(1)&&!request(0,response)&&!presetLabelRequest(1,response));
 CHECK(!prepareEdit(0,0,1,response));
 for(int j=0;j<14;j++)response[j]=tx[j];
 response[4]=102;
 for(int j=0;j<8;j++)response[14+j]=keep[j];
 CHECK(feed(24,0)==23&&masterLevel()==35);
 CHECK(noiseGrade()==-1&&!noiseRequest(2,tx));
 response[18]=keep[4]=2;
 CHECK(masterRequest(-1,tx)==24&&feed(24,0)==23&&noiseGrade()==2);
 CHECK(!noiseRequest(-1,tx)&&!noiseRequest(6,tx)&&!noiseRequest(2,tx));
 for(int grade=0;grade<=5;grade++){
  CHECK(noiseRequest(grade,tx)==24&&tx[4]==180&&!masterRequest(1,tx));
  CHECK(feed(24,0)==21&&masterNext(tx)==24&&tx[4]==179&&tx[8]==144);
  keep[4]=grade;
  for(int j=0;j<8;j++)CHECK(tx[14+j]==keep[j]);
  response[4]=100;response[12]=0;
  CHECK(feed(16,0)==22&&masterNext(tx)==24&&tx[4]==180);
  response[4]=102;response[12]=8;
  for(int j=0;j<8;j++)response[14+j]=keep[j];
  CHECK(feed(24,0)==23&&noiseGrade()==grade&&masterLevel()==35);
 }
 CHECK(noiseRequest(0,tx)==24);
 response[16]++;
 CHECK(feed(24,0)==-7&&!masterNext(tx)&&noiseGrade()==-1);
 response[16]--;
 CHECK(masterRequest(-1,tx)==24&&feed(24,0)==23);
 CHECK(masterRequest(34,tx)==24);
 response[14]++;
 CHECK(feed(24,0)==-7&&!masterNext(tx)&&masterLevel()==-1);
 response[14]--;
 CHECK(masterRequest(-1,tx)==24&&feed(24,0)==23);
 for(int target=0;target<=60;target++){
  CHECK(masterRequest(target,tx)==24&&feed(24,0)==21);
  CHECK(masterNext(tx)==24&&tx[4]==179&&tx[7]==4&&tx[8]==144&&!masterNext(tx));
  keep[2]=target;
  for(int j=0;j<8;j++)CHECK(tx[14+j]==keep[j]);
  response[4]=100;response[12]=0;
  CHECK(feed(16,0)==22&&masterNext(tx)==24&&tx[4]==180);
  response[4]=102;response[12]=8;for(int j=0;j<8;j++)response[14+j]=keep[j];
  CHECK(feed(24,0)==23&&masterLevel()==target);
 }
 for(int c=0;c<8;c++)for(int j=0;j<296;j++)CHECK(snapshotByte(c,j)==baseline[j]);
 CHECK(masterRequest(59,tx)==24&&feed(24,0)==21&&masterNext(tx)==24);
 response[4]=100;response[12]=0;response[8]=145;
 CHECK(feed(16,0)==-7&&!masterNext(tx));
 response[4]=102;response[8]=144;response[12]=8;response[16]=61;
 CHECK(masterRequest(-1,tx)==24&&feed(24,0)==-7);
 response[16]=40;
 CHECK(masterRequest(-1,tx)==24&&feed(24,0)==23);
 CHECK(masterRequest(39,tx)==24&&feed(24,0)==21&&masterNext(tx)==24);
 response[4]=100;response[12]=0;
 CHECK(feed(16,0)==22&&masterNext(tx)==24);
 response[4]=102;response[12]=8;response[14]=keep[0];response[15]=keep[1];
 CHECK(feed(24,0)==-7&&masterLevel()==-1&&!masterNext(tx));
 response[7]=3;
 for(int c=0;c<8;c++)CHECK(reply(c)==2+c);
 for(int v=0;v<=960;v++){
  Byte row[8];for(int j=0;j<8;j++)row[j]=baseline[248+j];
  row[4]=v&255;row[5]=v>>8;
  CHECK(stageGroup(0,31,row,tx)==24&&tx[18]==row[4]&&tx[19]==row[5]);
  baseline[252]=row[4];baseline[253]=row[5];
  CHECK(reply(0)==2&&confirmEdit()==1&&valueAt(0,31)==v);
 }
 baseline[252]=6;baseline[253]=0;CHECK(reply(0)==2);
 CHECK(!markLive(-1,0)&&!markLive(0,33)&&!markLive(8,1));
 for(int cycle=0;cycle<3;cycle++){
  for(int k=0;k<264;k++){CHECK(markLive(k/33,k%33));CHECK(markLive(k/33,k%33));}
  CHECK(liveCount()==264);
  for(int k=0;k<264;k++)CHECK(popLive()==k);
  CHECK(popLive()==-1);
 }
 CHECK(markLive(2,31)&&markLive(3,31)&&markLive(2,31));
 CHECK(popLive()==97&&popLive()==130&&!liveCount());
 for(int f=0;f<34;f++){
  int c=f%8;
  CHECK(prepareEdit(c,f,1,tx)==24&&!ready()&&!confirmEdit());
  CHECK(markLive(c,31)&&popLive()==-1&&liveCount()==1);
  CHECK(validGroup(c,tx[9],tx+14));
  CHECK(tx[4]==179&&tx[7]==3&&tx[8]==c&&tx[9]==(f<31?f:31));
  Byte sum=0;for(int j=4;j<22;j++)sum^=tx[j];
  CHECK(tx[22]==sum&&tx[23]==170);
  CHECK(!prepareEdit(c,2,1,tx)&&!request((c+1)%8,tx));
  int k=f<31?8*f+2:f==31?252:f==32?250:249;
  baseline[k]++;
  for(int i=0;i<8;i++)CHECK(tx[14+i]==baseline[8*tx[9]+i]);
  CHECK(reply(c)==c+2&&confirmEdit()==1&&ready());
  CHECK(popLive()==33*c+31);
  baseline[k]--;CHECK(reply(c)==c+2);
 }
 // Edit and verify the frequency word alone, including both boundary values.
 for(int c=0;c<8;c++)for(int b=0;b<31;b++){
  Byte band[8];
  for(int j=0;j<8;j++)band[j]=baseline[8*b+j];
  const int levels[]={20,57,1234,20000,1000};
  for(int i=0;i<5;i++){
   int hz=levels[i];
   band[0]=hz&255;band[1]=hz>>8;
   CHECK(stageGroup(c,b,band,tx)==24 && tx[7]==3 && tx[8]==c && tx[9]==b);
   for(int j=0;j<8;j++)CHECK(tx[14+j]==band[j]);
   baseline[8*b]=band[0];baseline[8*b+1]=band[1];
   CHECK(reply(c)==2+c && confirmEdit()==1 && valueAt(c,36+b)==hz);
  }
  band[0]=19;band[1]=0;CHECK(!validGroup(c,b,band));
  band[0]=33;band[1]=78;CHECK(!validGroup(c,b,band));
  band[0]=57;band[1]=0;band[6]^=1;CHECK(!validGroup(c,b,band));
  band[6]^=1;band[7]=1;CHECK(!validGroup(c,b,band));
 }
 Byte bandQ[8];
 for(int j=0;j<8;j++)bandQ[j]=baseline[j];
 CHECK(valueAt(1,72)==99);
 bandQ[4]=3;CHECK(!validGroup(1,0,bandQ));
 bandQ[4]=40;bandQ[5]=1;CHECK(!validGroup(1,0,bandQ));
 bandQ[4]=39;CHECK(validGroup(1,0,bandQ));
 bandQ[7]=1;CHECK(!validGroup(1,0,bandQ));
 Byte cross[8]={90,0,0,3,160,15,0,3};
 CHECK(validGroup(4,32,cross)&&validGroup(5,32,cross));
 CHECK(validGroup(1,32,cross)&&stageGroup(1,32,cross,tx)==24&&tx[9]==32);
 response[4]=100;response[7]=3;response[8]=1;response[9]=31;
 response[12]=response[13]=0;CHECK(feed(16,0)==-4);
 response[9]=32;response[6]=1;CHECK(feed(16,0)==-4);response[6]=0;
 response[12]=8;CHECK(feed(24,0)==-4);response[12]=0;
 CHECK(feed(16,0)==10);
 response[4]=102;
 for(int i=0;i<8;i++)baseline[256+i]=cross[i];
 CHECK(reply(1)==3&&confirmEdit()==1&&valueAt(1,69)==3);
 cross[3]=8;CHECK(validGroup(1,32,cross));
 cross[3]=3;cross[2]=3;CHECK(!validGroup(1,32,cross));
 cross[2]=0;cross[4]=70;cross[5]=0;CHECK(validGroup(1,32,cross));cross[4]=10;CHECK(!validGroup(1,32,cross));
 Byte output[8];for(int i=0;i<8;i++)output[i]=baseline[248+i];
 output[0]=1;CHECK(stageGroup(1,31,output,tx)==24);
 baseline[248]=1;CHECK(reply(1)==3&&confirmEdit()==1&&valueAt(1,67)==1);
 output[6]=2;CHECK(!validGroup(1,31,output));
 CHECK(prepareEdit(3,31,-1,tx)==24&&reply(3)==5&&confirmEdit()==-1&&!ready());
 demoSession();CHECK(!liveCount()&&!markLive(0,1));CHECK(ready()&&!request(0,tx)&&!prepareEdit(0,31,1,tx));
 resetSession();CHECK(!ready());
 response[12]=33;response[13]=3;
 for(int i=0;i<13;i++)CHECK(ingest(response[i])==0);
 CHECK(ingest(response[13])==-1);
 CHECK(request(-1,tx)==16);
 for(int i=0;i<7;i++)CHECK(ingest(tx[i])==0);
 resetSession();CHECK(!identified()&&!ready());
 return 0;
}

#ifndef GTD_APP
int main(void){return runGTDTests();}
#endif

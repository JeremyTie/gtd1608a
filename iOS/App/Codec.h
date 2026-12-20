#ifndef GTDSTUDIO_CODEC_H
#define GTDSTUDIO_CODEC_H
typedef unsigned char Byte;
void resetSession(void);
int request(int channel, Byte *out);
int ingest(Byte b);
int ready(void);
int identified(void);
int synced(int ch);
int valueAt(int ch,int field);
int prepareEdit(int ch,int field,int delta,Byte *out);
int confirmEdit(void);
int pendingChannel(void);
int snapshotByte(int ch,int pos);
void demoSession(void);

int stageGroup(int ch,int group,const Byte *data,Byte *out);
int validGroup(int ch,int group,const Byte *data);

int runGTDTests(void);

int presetLabelRequest(int slot, Byte *out);
int labelByte(int index);

void clearLive(void);
int markLive(int ch,int group);
int popLive(void);
int liveCount(void);

void endMemory(void);
int memoryStep(void);
int beginMemory(int slot);
int authorizeMemory(int slot,const Byte *name,int len);
int nextMemory(Byte *out,int capacity);

int authorizeRecall(int slot);
int recalledByte(int ch,int pos);

int masterRequest(int target, Byte *out);
int masterNext(Byte *out);
int noiseGrade(void);
int noiseRequest(int grade, Byte *out);
int masterLevel(void);
void clearMaster(void);

#endif /* GTDSTUDIO_CODEC_H */

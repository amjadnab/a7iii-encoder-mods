/* flash_restore4k.c -- force the 4K PAL+NTSC record fields in /system/av-cam.bin back to STOCK 4.04.
 * Unconditional restore (writes stock where current != stock). Fixes flash-all-off's missed 4K fields
 * after a flash_4k500 baseline shift. Survives battery pull. Fallback raw /dev/nflasha3 @0x14000. */
typedef unsigned char u8; typedef unsigned int u32;
#define NR_read 3
#define NR_write 4
#define NR_open 5
#define NR_close 6
#define NR_lseek 19
static inline long sc3(long n,long a,long b,long c){
  register long r7 __asm__("r7")=n,r0 __asm__("r0")=a,r1 __asm__("r1")=b,r2 __asm__("r2")=c;
  __asm__ volatile("svc #0":"+r"(r0):"r"(r1),"r"(r2),"r"(r7):"memory"); return r0; }
static int ofd=-1; static char ob[4096]; static u32 ol=0;
static void fl(void){ if(ofd>=0&&ol){ sc3(NR_write,ofd,(long)ob,(long)ol); ol=0; } }
static void pc(char c){ if(ol>=sizeof(ob)) fl(); ob[ol++]=c; }
static void ps(const char*s){ while(*s) pc(*s++); }
static void px2(u8 v){ const char*h="0123456789abcdef"; pc(h[v>>4]); pc(h[v&15]); }
static void pd(u32 v){ char t[12]; int i=0; if(!v){pc('0');return;} while(v){t[i++]=(char)('0'+(v%10));v/=10;} while(i)pc(t[--i]); }
static int eqn(const u8*a,const u8*b,int n){ for(int i=0;i<n;i++) if(a[i]!=b[i]) return 0; return 1; }
#define BASE 0x635c6000u
#define N 12
static const u32 VA[N]={0x63e34079u,0x63e3408cu,0x63e34090u,0x63e34094u,0x63e34098u,0x63e340bcu,
                        0x63e34209u,0x63e3421cu,0x63e34220u,0x63e34224u,0x63e34228u,0x63e3424cu};
static const u8  LEN[N]={6,4,1,4,1,4,6,4,1,4,1,4};
static const u8  STK[N][6]={
 {0x64,0x33,0x01,0x00,0x05,0x07},{0x68,0x20,0x17,0x00},{0x07},{0xae,0x2f,0x00,0x00},{0x05},{0x00,0x0f,0x70,0x08},
 {0x64,0x33,0x01,0x00,0x05,0x07},{0x68,0x20,0x17,0x00},{0x07},{0xae,0x2f,0x00,0x00},{0x05},{0x00,0x0f,0x70,0x08}};
__attribute__((constructor,used)) static void mn(void){
  const char*p2[2]={"/tmp_network/m3og_result.txt","m3og_result.txt"};
  for(int i=0;i<2&&ofd<0;i++) ofd=(int)sc3(NR_open,(long)p2[i],1|64,0644);
  if(ofd<0) return;
  ps("flash_restore4k: force 4K PAL+NTSC records to STOCK\n");
  const char* tgt[2]={"/system/av-cam.bin","/dev/nflasha3"};
  long pbase[2]={0,0x14000};
  int ok=1, wrote=0;
  for(int t=0;t<2;t++){
    int fd=(int)sc3(NR_open,(long)tgt[t],2,0);
    if(fd<0){ ps("open FAIL: "); ps(tgt[t]); pc('\n'); continue; }
    ps("=== "); ps(tgt[t]); pc('\n');
    for(int i=0;i<N;i++){
      u8 cur[6]; long off=pbase[t]+(long)(VA[i]-BASE);
      sc3(NR_lseek,fd,off,0); long r=sc3(NR_read,fd,(long)cur,LEN[i]);
      ps("  0x"); pd(VA[i]); ps(" cur="); for(int j=0;j<LEN[i];j++) px2(cur[j]);
      if(r==LEN[i] && eqn(cur,STK[i],LEN[i])){ ps(" already-stock\n"); continue; }
      sc3(NR_lseek,fd,off,0); long w=sc3(NR_write,fd,(long)STK[i],LEN[i]);
      if(w!=LEN[i]){ ps(" WRITE-FAIL\n"); ok=0; continue; }
      sc3(NR_lseek,fd,off,0); sc3(NR_read,fd,(long)cur,LEN[i]);
      ps(" -> "); for(int j=0;j<LEN[i];j++) px2(cur[j]);
      if(eqn(cur,STK[i],LEN[i])){ ps(" OK\n"); wrote++; } else { ps(" VERIFY-FAIL\n"); ok=0; }
    }
    sc3(NR_close,fd,0,0);
  }
  ps(ok?"RESTORE DONE (reboot camera to load)\n":"RESTORE PARTIAL\n");
  ps("wrote "); pd(wrote); ps(" fields total\n");
  fl(); sc3(NR_close,ofd,0,0);
}

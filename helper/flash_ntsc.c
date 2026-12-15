/* flash_uhd422.c -- PERSISTENT flash patch: bake NTSC bundle (4K 24/30p + HD 24/30/60p 4:2:2 10-bit)
 * into /system/av-cam.bin (fallback raw /dev/nflasha3 @0x14000). Survives battery pull.
 * Two-pass + guard: verify ALL 13 fields == stock first; if any mismatch, write NOTHING.
 * -DPUTBACK writes stock bytes back (recovery). 20 bytes touched, FAT untouched. */
typedef unsigned char u8; typedef unsigned int u32;
#define NR_read 3
#define NR_write 4
#define NR_open 5
#define NR_close 6
#define NR_lseek 19
#define NR_fsync 118
static inline long sc3(long n,long a,long b,long c){ register long r7 __asm__("r7")=n,r0 __asm__("r0")=a,r1 __asm__("r1")=b,r2 __asm__("r2")=c; __asm__ volatile("svc #0":"+r"(r0):"r"(r1),"r"(r2),"r"(r7):"memory"); return r0; }
static int ofd=-1; static char ob[4096]; static u32 ol=0;
static void fl(void){ if(ofd>=0&&ol){ sc3(NR_write,ofd,(long)ob,(long)ol); ol=0; } }
static void pc(char c){ if(ol>=sizeof(ob)) fl(); ob[ol++]=c; }
static void ps(const char*s){ while(*s) pc(*s++); }
static void pd(u32 v){ char t[16]; int i=0; if(!v){pc('0');return;} while(v){t[i++]=(char)('0'+(v%10));v/=10;} while(i)pc(t[--i]); }
static void px2(u8 v){ const char*h="0123456789abcdef"; pc(h[v>>4]); pc(h[v&15]); }

#define BASE 0x635c6000u
#define N 13
static const u32 VA[N] ={0x63e34209u,0x63e3421cu,0x63e34220u,0x63e34224u,0x63e34228u,0x63e3424cu,0x63e394e4u,0x63e345f1u,0x63e34604u,0x63e34608u,0x63e34610u,0x63e34529u,0x63e34461u};
static const u8  LEN[N] ={6,4,1,4,1,4,6,6,4,1,1,6,6};
static const u8  STK[N][6]={{0x64,0x33,0x01,0x00,0x05,0x07},{0x68,0x20,0x17,0x00,0x00,0x00},{0x07,0x00,0x00,0x00,0x00,0x00},{0xae,0x2f,0x00,0x00,0x00,0x00},{0x05,0x00,0x00,0x00,0x00,0x00},{0x00,0x0f,0x70,0x08,0x00,0x00},{0x00,0x01,0x01,0x02,0x05,0x07},{0x64,0x29,0x01,0x00,0x05,0x07},{0xc1,0xeb,0x0b,0x00,0x00,0x00},{0x06,0x00,0x00,0x00,0x00,0x00},{0x04,0x00,0x00,0x00,0x00,0x00},{0x64,0x29,0x01,0x00,0x05,0x07},{0x64,0x2a,0x01,0x00,0x05,0x07}};
static const u8  NEW[N][6]={{0x7a,0x33,0x02,0x01,0x00,0x06},{0x0c,0x8e,0x47,0x00,0x00,0x00},{0x08,0x00,0x00,0x00,0x00,0x00},{0x0c,0x8f,0x00,0x00,0x00,0x00},{0x06,0x00,0x00,0x00,0x00,0x00},{0x80,0x07,0x38,0x04,0x00,0x00},{0x01,0x02,0x01,0x02,0x00,0x06},{0x7a,0x29,0x02,0x01,0x00,0x06},{0xd1,0x40,0x2e,0x00,0x00,0x00},{0x08,0x00,0x00,0x00,0x00,0x00},{0x06,0x00,0x00,0x00,0x00,0x00},{0x7a,0x29,0x02,0x01,0x04,0x06},{0x7a,0x2a,0x02,0x01,0x04,0x06}};

static int eqn(const u8*a,const u8*b,int n){ for(int i=0;i<n;i++) if(a[i]!=b[i]) return 0; return 1; }

__attribute__((constructor,used)) static void mn(void){
  const char*p2[2]={"/tmp_network/m3og_result.txt","m3og_result.txt"};
  for(int i=0;i<2&&ofd<0;i++) ofd=(int)sc3(NR_open,(long)p2[i],1|64,0644);
  if(ofd<0) return;
#ifdef PUTBACK
  const u8(*FROM)[6]=NEW; const u8(*TO)[6]=STK; ps("flash_ntsc PUTBACK (restore stock)\n");
#else
  const u8(*FROM)[6]=STK; const u8(*TO)[6]=NEW; ps("flash_ntsc APPLY (bake NTSC 4K+HD 4:2:2)\n");
#endif
  /* open flash file rw; fallback raw partition */
  long part_base=0;
  int fd=(int)sc3(NR_open,(long)"/system/av-cam.bin",2,0);  /* O_RDWR */
  if(fd>=0){ ps("via /system/av-cam.bin\n"); }
  else { fd=(int)sc3(NR_open,(long)"/dev/nflasha3",2,0); part_base=0x14000; ps("via /dev/nflasha3 @0x14000\n"); }
  if(fd<0){ ps("open rw FAILED (no write path)\n"); goto end; }

  /* PASS 1: verify every field reads FROM (expected source). Abort all if any mismatch. */
  int ready=1;
  for(int i=0;i<N;i++){
    u8 cur[6]; long off=part_base+(long)(VA[i]-BASE);
    sc3(NR_lseek,fd,off,0); long r=sc3(NR_read,fd,(long)cur,LEN[i]);
    ps("  chk 0x"); pd(VA[i]); ps(" = "); for(int j=0;j<LEN[i];j++) px2(cur[j]);
    if(r==LEN[i] && eqn(cur,FROM[i],LEN[i])) ps(" SRC\n");
    else if(r==LEN[i] && eqn(cur,TO[i],LEN[i])){ ps(" ALREADY\n"); }
    else { ps(" MISMATCH\n"); ready=0; }
  }
  if(!ready){ ps("ABORT: flash not in expected state, wrote NOTHING\n"); sc3(NR_close,fd,0,0); goto end; }

  /* PASS 2: write TO. */
  int ok=1;
  for(int i=0;i<N;i++){
    long off=part_base+(long)(VA[i]-BASE);
    sc3(NR_lseek,fd,off,0); long w=sc3(NR_write,fd,(long)TO[i],LEN[i]);
    if(w!=LEN[i]){ ps("  WRITE FAIL 0x"); pd(VA[i]); pc('\n'); ok=0; }
  }
  sc3(NR_fsync,fd,0,0);
  /* read-back verify */
  for(int i=0;i<N;i++){
    u8 cur[6]; long off=part_base+(long)(VA[i]-BASE);
    sc3(NR_lseek,fd,off,0); sc3(NR_read,fd,(long)cur,LEN[i]);
    ps("  aft 0x"); pd(VA[i]); ps(" = "); for(int j=0;j<LEN[i];j++) px2(cur[j]);
    if(eqn(cur,TO[i],LEN[i])) ps(" OK\n"); else { ps(" VERIFY-FAIL\n"); ok=0; }
  }
  sc3(NR_fsync,fd,0,0); sc3(NR_close,fd,0,0);
  ps(ok?"FLASH DONE (reboot camera to load)\n":"FLASH PARTIAL -- re-run or restore stock\n");
end:
  fl(); sc3(NR_close,ofd,0,0);
}

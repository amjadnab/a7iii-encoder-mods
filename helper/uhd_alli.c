/* SPDX-License-Identifier: GPL-3.0-only
 * SPDX-FileCopyrightText: 2026 amjadnab
 * SPDX-FileCopyrightText: 2026 Arcane Lantern <https://github.com/ArcaneLantern>
 */
/* uhd_alli -- a7 III (ILCE-7M3 4.04). 4K 24/25/30p ALL-INTRA (GOP 1, every frame I). EXPERIMENTAL. Pair with uhd_br300 for enough bitrate.
 * GOP N field = 1, 2N field = 2. Apply from STOCK only (not on top of hd_gop6). Guard writes only if every site reads its stock FROM value.
 * Build -DPUTBACK to revert. Raw ARM EABI, no libc. */
typedef unsigned char u8; typedef unsigned int u32;
#define O_WRONLY 1
#define O_RDWR   2
#define O_CREAT  64
#define O_EXCL   128
#define NR_write 4
#define NR_open 5
#define NR_close 6
#define NR_pread64 180
#define NR_pwrite64 181
#define PHYS_DELTA 0x60000000u

static inline long sc3(long n,long a,long b,long c){
  register long r7 __asm__("r7")=n,r0 __asm__("r0")=a,r1 __asm__("r1")=b,r2 __asm__("r2")=c;
  __asm__ volatile("svc #0":"+r"(r0):"r"(r1),"r"(r2),"r"(r7):"memory"); return r0; }
static inline long sc6(long n,long a,long b,long c,long d,long e,long f){
  register long r7 __asm__("r7")=n,r0 __asm__("r0")=a,r1 __asm__("r1")=b,r2 __asm__("r2")=c,
    r3 __asm__("r3")=d,r4 __asm__("r4")=e,r5 __asm__("r5")=f;
  __asm__ volatile("svc #0":"+r"(r0):"r"(r1),"r"(r2),"r"(r3),"r"(r4),"r"(r5),"r"(r7):"memory"); return r0; }

static int ofd=-1; static char ob[1024]; static u32 ol=0;
static void fl(void){ if(ofd>=0&&ol){ sc3(NR_write,ofd,(long)ob,(long)ol); ol=0; } }
static void pc(char c){ if(ol>=sizeof(ob)) fl(); ob[ol++]=c; }
static void ps(const char*s){ while(*s) pc(*s++); }
static void pb(const u8*b,u32 n){ static const char h[]="0123456789abcdef"; for(u32 i=0;i<n;i++){pc(h[b[i]>>4]);pc(h[b[i]&0xf]);} }

static int mf=-1;
static int rdm(u32 va,u8*bf,u32 n){ u32 g=0; while(g<n){ long r=sc6(NR_pread64,mf,(long)(bf+g),(long)(n-g),0,(long)(u32)(va-PHYS_DELTA+g),0); if(r<=0)return -1; g+=(u32)r; } return 0; }
static int wrm(u32 va,const u8*bf,u32 n){ u32 g=0; while(g<n){ long r=sc6(NR_pwrite64,mf,(long)(bf+g),(long)(n-g),0,(long)(u32)(va-PHYS_DELTA+g),0); if(r<=0)return -1; g+=(u32)r; } return 0; }
static int eq(const u8*a,const u8*b,u32 n){ for(u32 i=0;i<n;i++) if(a[i]!=b[i])return 0; return 1; }

/* 3 UHD (4K) records, params block [M,N,2N] (M @ N-2, 2N @ N+2). Stock M/N/2N = 3/15/30, 3/12/24, 3/12/24.
 * All-intra: M=1 (no B-frames; M<N required), N=1 (GOP 1), 2N=2. 9 sites. */
static const u32 VA[9]   ={0x63e34070u,0x63e34072u,0x63e34074u, 0x63e340d4u,0x63e340d6u,0x63e340d8u, 0x63e34200u,0x63e34202u,0x63e34204u};
static const u8  LEN[9]  ={1,1,1,1,1,1,1,1,1};
static const u8  STK[9][6]={{0x03},{0x0f},{0x1e},{0x03},{0x0c},{0x18},{0x03},{0x0c},{0x18}};
static const u8  NEW[9][6]={{0x01},{0x01},{0x02},{0x01},{0x01},{0x02},{0x01},{0x01},{0x02}};

__attribute__((constructor,used)) static void mn(void){
  const char*p2[2]={"/tmp_network/m3og_result.txt","m3og_result.txt"};
  for(int i=0;i<2&&ofd<0;i++) ofd=(int)sc3(NR_open,(long)p2[i],O_WRONLY|O_CREAT|O_EXCL,0644);
  if(ofd<0) return;
#ifdef PUTBACK
  ps("uhd_alli PUTBACK\n"); const u8(*FROM)[6]=NEW; const u8(*TO)[6]=STK;
#else
  ps("uhd_alli APPLY\n");   const u8(*FROM)[6]=STK; const u8(*TO)[6]=NEW;
#endif
  mf=(int)sc3(NR_open,(long)"/dev/mem",O_RDWR,0);
  if(mf<0){ ps("no /dev/mem\n"); goto d; }
  int ready=1, done=0; u8 cur[6];
  for(int i=0;i<9;i++){
    if(rdm(VA[i],cur,LEN[i])){ ps("rd fail\n"); ready=0; break; }
    ps("blk "); pb(cur,LEN[i]);
    if(eq(cur,FROM[i],LEN[i])) ps(" SRC\n");
    else if(eq(cur,TO[i],LEN[i])){ ps(" DONE\n"); done++; }
    else { ps(" BAD\n"); ready=0; }
  }
  if(!ready){ ps("VERDICT ABORT\n"); goto c; }
  if(done==9){ ps("VERDICT NOCHANGE\n"); goto c; }
  for(int i=0;i<9;i++) if(wrm(VA[i],TO[i],LEN[i])){ ps("wr fail\n"); goto c; }
  int ok=1;
  for(int i=0;i<9;i++){ rdm(VA[i],cur,LEN[i]); ps("aft "); pb(cur,LEN[i]); if(eq(cur,TO[i],LEN[i])) ps(" OK\n"); else { ps(" MISS\n"); ok=0; } }
  ps(ok?"VERDICT READY (all-intra done)\n":"VERDICT PARTIAL\n");
c: sc3(NR_close,mf,0,0);
d: ps("done\n"); fl(); sc3(NR_close,ofd,0,0);
}

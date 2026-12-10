/* SPDX-License-Identifier: GPL-3.0-only
 * SPDX-FileCopyrightText: 2026 amjadnab
 * SPDX-FileCopyrightText: 2026 Arcane Lantern <https://github.com/ArcaneLantern>
 *
 * a7 III (ILCE-7M3 fw 4.04) encoder record-map mod. RAM-only; reverts on battery pull.
 * Built on the jiritsu RAM-patch method + m3og helper framework by Arcane Lantern
 * <https://github.com/ArcaneLantern> and contributors (GPL-3.0), and Sony-PMCA-RE by
 * ma1co (MIT). Byte offsets are this project's own reverse engineering. See NOTICE.
 */
/* hd100_300m.c -- a7 III (ILCE-7M3 4.04) PAL 100p 100M -> 4:2:2 ~300M. EXPERIMENTAL.
 * Extends the proven hd100 (200M) transform on the 0x19 (100p 100M) record:
 *   bitrate value  0x172068 (97M)  -> 0x47868c (300.0M)         [value*64]
 *   highest-rate   count 7->8, value 0x2fae->0x4787 (300.0M)    [value*2^(count+6)]
 *   structural (4:2:2 class) + avc record edits: identical to hd100.
 * Rate encoding cross-confirmed against ArcaneLantern a7 IV kit (same Sony fields).
 * UNVERIFIED on hardware. Risks: (1) the +34 field (0x63e34354, 5->6) is not fully
 *   decoded; mirrors hd100's proven edit. (2) H.264 High-4:2:2 LEVEL ceiling: 300M at
 *   1080p may exceed the stock level's MaxBR and be refused/clamped. a7 IV had to raise
 *   the AVC level (5.1->6.1) for 300M; our level byte is not located in this record. If a
 *   test clip refuses or caps near ~240M, the level gate is the cause -- find and bump it.
 * Apply from a STOCK camera (battery-pull any hd100/hd120 first): the guard aborts if any
 *   site is not stock. Build -DPUTBACK to revert. Raw ARM EABI, no libc.
 */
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

/* 6 targets on the 0x19 (100p 100M) record: hd100's 5 + the highest-rate value word (0x63e34350) */
static const u32 VA[6]   ={0x63e34335u,0x63e34348u,0x63e3434cu,0x63e34350u,0x63e34354u,0x63e38b0cu};
static const u8  LEN[6]  ={6,4,1,4,1,6};
static const u8  STK[6][6]={{0x64,0x33,0x01,0x00,0x01,0x07},{0x68,0x20,0x17,0x00},{0x07},{0xae,0x2f,0x00,0x00},{0x05},{0x00,0x01,0x01,0x02,0x01,0x07}};
static const u8  NEW[6][6]={{0x7a,0x33,0x02,0x01,0x00,0x06},{0x8c,0x86,0x47,0x00},{0x08},{0x87,0x47,0x00,0x00},{0x06},{0x01,0x02,0x01,0x02,0x00,0x06}};

__attribute__((constructor,used)) static void mn(void){
  const char*p2[2]={"/tmp_network/m3og_result.txt","m3og_result.txt"};
  for(int i=0;i<2&&ofd<0;i++) ofd=(int)sc3(NR_open,(long)p2[i],O_WRONLY|O_CREAT|O_EXCL,0644);
  if(ofd<0) return;
#ifdef PUTBACK
  ps("hd100_300m PUTBACK\n"); const u8(*FROM)[6]=NEW; const u8(*TO)[6]=STK;
#else
  ps("hd100_300m APPLY\n");   const u8(*FROM)[6]=STK; const u8(*TO)[6]=NEW;
#endif
  mf=(int)sc3(NR_open,(long)"/dev/mem",O_RDWR,0);
  if(mf<0){ ps("no /dev/mem\n"); goto d; }
  int ready=1, done=0; u8 cur[6];
  for(int i=0;i<6;i++){
    if(rdm(VA[i],cur,LEN[i])){ ps("rd fail\n"); ready=0; break; }
    ps("blk "); pb(cur,LEN[i]);
    if(eq(cur,FROM[i],LEN[i])) ps(" SRC\n");
    else if(eq(cur,TO[i],LEN[i])){ ps(" DONE\n"); done++; }
    else { ps(" BAD\n"); ready=0; }
  }
  if(!ready){ ps("VERDICT ABORT\n"); goto c; }
  if(done==6){ ps("VERDICT NOCHANGE\n"); goto c; }
  for(int i=0;i<6;i++) if(wrm(VA[i],TO[i],LEN[i])){ ps("wr fail\n"); goto c; }
  int ok=1;
  for(int i=0;i<6;i++){ rdm(VA[i],cur,LEN[i]); ps("aft "); pb(cur,LEN[i]); if(eq(cur,TO[i],LEN[i])) ps(" OK\n"); else { ps(" MISS\n"); ok=0; } }
  ps(ok?"VERDICT READY (hd100_300m done)\n":"VERDICT PARTIAL\n");
c: sc3(NR_close,mf,0,0);
d: ps("done\n"); fl(); sc3(NR_close,ofd,0,0);
}

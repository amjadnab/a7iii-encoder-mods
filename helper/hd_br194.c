/* SPDX-License-Identifier: GPL-3.0-only
 * SPDX-FileCopyrightText: 2026 amjadnab
 * SPDX-FileCopyrightText: 2026 Arcane Lantern <https://github.com/ArcaneLantern>
 *
 * a7 III (ILCE-7M3 fw 4.04) encoder record-map mod. RAM-only; reverts on battery pull.
 * Built on the jiritsu RAM-patch method + m3og helper framework by Arcane Lantern
 * <https://github.com/ArcaneLantern> and contributors (GPL-3.0), and Sony-PMCA-RE by
 * ma1co (MIT). Byte offsets are this project's own reverse engineering. See NOTICE.
 */
/* hd_br194 -- a7 III (ILCE-7M3 4.04). 24/25/30/50/60p 50M -> 194M bitrate (apply after 4:2:2).
 * Generated from av-cam.bin stock bytes; guard writes only if every site reads its FROM value.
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

static const u32 VA[15]   ={0x63e34474u,0x63e34478u,0x63e34480u,0x63e344d8u,0x63e344dcu,0x63e344e4u,0x63e3453cu,0x63e34540u,0x63e34548u,0x63e345a0u,0x63e345a4u,0x63e345acu,0x63e34604u,0x63e34608u,0x63e34610u};
static const u8  LEN[15]  ={4,1,1,4,1,1,4,1,1,4,1,1,4,1,1};
static const u8  STK[15][6]={{0xc1,0xeb,0x0b,0x00},{0x06},{0x04},{0xc1,0xeb,0x0b,0x00},{0x06},{0x04},{0xc1,0xeb,0x0b,0x00},{0x06},{0x04},{0xc1,0xeb,0x0b,0x00},{0x06},{0x04},{0xc1,0xeb,0x0b,0x00},{0x06},{0x04}};
static const u8  NEW[15][6]={{0xd1,0x40,0x2e,0x00},{0x08},{0x06},{0xd1,0x40,0x2e,0x00},{0x08},{0x06},{0xd1,0x40,0x2e,0x00},{0x08},{0x06},{0xd1,0x40,0x2e,0x00},{0x08},{0x06},{0xd1,0x40,0x2e,0x00},{0x08},{0x06}};

__attribute__((constructor,used)) static void mn(void){
  const char*p2[2]={"/tmp_network/m3og_result.txt","m3og_result.txt"};
  for(int i=0;i<2&&ofd<0;i++) ofd=(int)sc3(NR_open,(long)p2[i],O_WRONLY|O_CREAT|O_EXCL,0644);
  if(ofd<0) return;
#ifdef PUTBACK
  ps("hd_br194 PUTBACK\n"); const u8(*FROM)[6]=NEW; const u8(*TO)[6]=STK;
#else
  ps("hd_br194 APPLY\n");   const u8(*FROM)[6]=STK; const u8(*TO)[6]=NEW;
#endif
  mf=(int)sc3(NR_open,(long)"/dev/mem",O_RDWR,0);
  if(mf<0){ ps("no /dev/mem\n"); goto d; }
  int ready=1, done=0; u8 cur[6];
  for(int i=0;i<15;i++){
    if(rdm(VA[i],cur,LEN[i])){ ps("rd fail\n"); ready=0; break; }
    ps("blk "); pb(cur,LEN[i]);
    if(eq(cur,FROM[i],LEN[i])) ps(" SRC\n");
    else if(eq(cur,TO[i],LEN[i])){ ps(" DONE\n"); done++; }
    else { ps(" BAD\n"); ready=0; }
  }
  if(!ready){ ps("VERDICT ABORT\n"); goto c; }
  if(done==15){ ps("VERDICT NOCHANGE\n"); goto c; }
  for(int i=0;i<15;i++) if(wrm(VA[i],TO[i],LEN[i])){ ps("wr fail\n"); goto c; }
  int ok=1;
  for(int i=0;i<15;i++){ rdm(VA[i],cur,LEN[i]); ps("aft "); pb(cur,LEN[i]); if(eq(cur,TO[i],LEN[i])) ps(" OK\n"); else { ps(" MISS\n"); ok=0; } }
  ps(ok?"VERDICT READY (br194 done)\n":"VERDICT PARTIAL\n");
c: sc3(NR_close,mf,0,0);
d: ps("done\n"); fl(); sc3(NR_close,ofd,0,0);
}

# Findings — a7 III (ILCE-7M3) firmware 4.04 encoder record map

Reverse engineering of the `av-cam.bin` video-encoder records and two negative
results. Byte offsets are interoperability facts for firmware 4.04 only; **no
Sony code or firmware is reproduced here.** Based on Arcane Lantern's framework
(see [NOTICE](NOTICE)).

## The av-cam.bin encoder record

Each AVC record begins at a class word `r`. Fields, relative to `r`:

| offset | field | meaning |
|---|---|---|
| `r+0x08` | params (8 bytes) | `[M, 0, N, 0, 2N, 0, 0, class]` — M = B-frame distance, N = GOP length |
| `r+0x11` | avc_start (6 bytes) | AVC sequence start descriptor |
| `r+0x24` | bitrate (u32) | **bps = value × 64** |
| `r+0x28` | cpb1 (1 byte) | CPB exponent (see hi-rate) |
| `r+0x2c` | hi-rate (u32) | highest rate = `value × 2^(cpb1+6)` |
| `r+0x30` | cpb2 (1 byte) | second CPB exponent |

So to raise a record's bitrate you change the u32 at `r+0x24` (÷64 for Mbps) and
bump the CPB exponents at `r+0x28`/`r+0x30` so the buffer model allows the ceiling.
GOP is the `N` / `2N` pair in the params block at `r+0x08`.

### Record IDs (4.04)

| id | mode | | id | mode |
|---|---|---|---|---|
| 0x1c | HD 50M 60p | | 0x02 | 4K 100M 30p |
| 0x1d | HD 50M 50p | | 0x03 | 4K 100M 25p |
| 0x1e | HD 50M 30p | | 0x06 | 4K 100M 24p |
| 0x1f | HD 50M 25p | | 0x04 | 4K 60M 30p |
| 0x20 | HD 50M 24p | | 0x05 | 4K 60M 25p |
| 0x18 | HD 100M 120p | | 0x07 | 4K 60M 24p |
| 0x19 | HD 100M 100p | | | |

The exact patch sites per mod are in the helper sources:
`hd_br194.c` (HD 50M rows 0x1c–0x20), `uhd_br150.c` / `uhd_br300.c` (4K rows
0x02/0x03/0x06), `hd_gop6.c` (30/25/24p rows), `hd100_300m.c` (100p/120p),
`uhd_alli.c` / `hd_alli.c` (all-intra).

### All-intra (GOP = 1)

For every frame to be an I-frame, set the params block to **M=1, N=1, 2N=2** —
not just `N`. `M` is the B-frame distance; leaving it at the stock 3 while N=1
gives `M > N`, which the encoder rejects. The params bytes sit **0x1a before the
record's bitrate field** (handy when you have the bitrate address but not the
record base): 4K bitrate `0x63e3408c`/`0x40f0`/`0x421c` → params M at
`0x4070`/`0x40d4`/`0x4200`, with N at +2 and 2N at +4. All-intra is bitrate-hungry
— pair it with the 300M (4K) or 194M (HD) mod or the picture falls apart.

## 4K 4:2:2 10-bit internal — unlocked

Stock 4K on the a7 III is 8-bit 4:2:0. But the BIONZ X **does** carry a 10-bit
4:2:2 H.264 encoder — the firmware just never routes a 4K record to it. Proof
came from the HD side first: applying the 4:2:2 descriptor transform to the
100p 100M record and shooting 1080p100 produced `yuv422p10le`, 10-bit, 210M
(C0117). So the encoder exists; the only question was routing a 4K record through
it.

**The transform (4K 25p record, base `0x63e34074`):**

| field | offset | stock | 4:2:2 | meaning |
|---|---|---|---|---|
| descriptor | `0x63e34079` | `64 33 01 00 05 07` | `7a 33 02 01 00 06` | class `64`→`7a`, chroma `01`→`02` |
| bitrate | `0x63e3408c` | 97M | 300M | 4:2:2 is data-heavy |
| cpb1 | `0x63e34090` | `07` | `08` | |
| hi-rate | `0x63e34094` | `0x2fae` | `0x8f0c` | |
| cpb2 | `0x63e34098` | `05` | `06` | |
| sub-descriptor | `0x63e39494` | `00 01 01 02 05 07` | `01 02 01 02 00 06` | paired 4:2:2 descriptor (id `0x21`=25p) |
| **buffer geometry** | **`0x63e340bc`** | `00 0f 70 08` | `80 07 38 04` | **the key — see below** |

The descriptor change alone is **not enough**: with only the codec fields
rewritten, the camera silently rejects the record and falls back to stock 8-bit
4:2:0 100M (even the 300M bitrate is ignored). The missing piece is the buffer-
geometry field at `+0x48` (`0x63e340bc`). Writing it to the 1080-record's value
makes the 4:2:2 engine accept the 4K record. Output stays true 4K — the capture
resolution comes from the sensor-readout geometry elsewhere, not this field — so
`+0x48` is an encoder buffer/slice descriptor the 4:2:2 path validates, not the
output size. Verified: **C0120 = 3840×2160 25p `yuv422p10le` 10-bit 248M**, 105
frames decode clean, a 1:1 center crop resolves 1–2px detail (true 4K, not
upscaled).

**Framerate coverage — 4K 24p, 25p AND 30p all record 4:2:2 10-bit.** A full
measured 10-bit test campaign (see `tests/10bit/`) corrected the earlier
"4K 30p → 8-bit throughput wall" conclusion:

| mode | 4:2:2 10-bit | measured |
|---|---|---|
| 4K 24p | ✅ | 294M, 746 luma levels |
| 4K 25p | ✅ | 167–248M, up to 1024 levels |
| 4K 30p (29.97) | ✅ | **290M, 958 levels, clean** (C0002, 29.95 fps) |

The earlier negative was a **wrong-record** error, not a rate limit. `uhd_422_ntsc`
patches the 4K NTSC record at `0x63e34204` ("rec C") and its comment claims 30p is
"omitted (over ~207 Mpix/s)". But **4K 24p and 30p share rec C** — fps is a separate
selector — so patching it for 24p enables 30p too. The old 4K-30p test instead
patched record `0x02` (a different 4K-30p bitrate variant), which stayed 8-bit and
looked like a gate. With rec C patched, 4K 30p records real 10-bit 4:2:2.

**The ~207 Mpix/s "throughput law" is therefore wrong, and there are no holdouts
left — every framerate records 4:2:2 10-bit, including 1080p120** (see the 120p
crack below). 4K 30p is 248 Mpix/s and works; 1080p120 is 249 Mpix/s and also
works once its HFR record gets the full 5-field treatment. No pixel-throughput
ceiling exists.
`uhd-422` does 25p (PAL); `uhd-422-ntsc` does 24p **and 30p** (switch the body to
NTSC first, Setup → NTSC/PAL Selector, which reformats the card). This is
independent of the 4K **50p** readout wall (Negative result 3): 50p is gated at the
sensor.

**HD (1080p) 4:2:2 10-bit** works the same way, with one simplification: the HD
records' `+0x48` buffer field is already 1080-correct, so only the descriptor,
bitrate (→194M) and CPB need rewriting. Verified at **1080p24** (C0007 =
`yuv422p10le` 10-bit 114M). The HD descriptor's byte1 is `0x29` (24/25/30p) or
`0x2a` (50/60p) rather than 4K's `0x33`, but the class/chroma transform is
identical.

**Correction (2026-12-15): HD 4:2:2 works at every framerate — the earlier
"30p/60p disabled" conclusion was wrong.** It was a descriptor-byte bug, not a
slot gate. The HD 4:2:2 descriptor must use `byte4`=`04` (`7a 29 02 01 04 06`),
matching the **factory 4:2:2 descriptors already in the firmware table**
(`0x63e351a4` etc.). The earlier tests wrote `byte4`=`00`, which is malformed — the
record is silently ignored and the camera falls back to stock 8-bit 4:2:0, which
*looked* like a capability gate. With `byte4`=`04` on the correct per-framerate
record (descriptor-only, stock bitrate, no sub-descriptor), 25p, 30p and 60p all
record real 10-bit 4:2:2, clean, in S-Log3:

| rate | record (descriptor) | class | verified |
|---|---|---|---|
| 25p PAL | `0x63e3458d` (fps `0x12c0`) | `0x29` | ✅ C0006 25p 55M, 168f clean |
| 30p NTSC | `0x63e34529` (fps `0x0fa4`) | `0x29` | ✅ C0001 29.97p 51M, 168f clean |
| 60p NTSC | `0x63e34461` (fps `0x07d2`) | `0x2a` | ✅ C0003 59.94p 56M, 360f clean |

Transform: `64 29 01 00 05 07` → `7a 29 02 01 04 06` (`0x29`), or `64 2a 01 00 05
07` → `7a 2a 02 01 04 06` (`0x2a`, 50/60p). 30p/60p need the body in NTSC mode.
**Correction (2026-12-15): 1080p120 records 4:2:2 10-bit too — it was never a
throughput wall.** The earlier 120p attempt flipped *only* the descriptor
(`64 33 01 00 01 07` → `7a 33 02 01 00 06`) and fell back to 8-bit, which looked
like a hardware limit. The fix is the same 5-field treatment `hd100` uses on 100p:
descriptor **+ bitrate (→200M) + two CPB bytes + the HFR `create_ch` field** in the
`0x63e38xxx` region. The `create_ch` entries pair with the HFR records in table
order (`000101020107` → `010201020006`): 120p's record `0x63e342d1` is the 1st HFR
record → `create_ch` `0x63e38ae4`; 100p's `0x63e34335` is the 2nd → `0x63e38b0c`
(what `hd100` already used). With all five fields, 1080p120 records **real 10-bit
4:2:2** — C0007 = 1920×1080 119.88 fps `yuv422p10le` 10-bit 205M, clean (normal
movie mode, not S&Q; a7III has a straight 120p record on NTSC). `hd-422-120p-v2`.
This `create_ch` pipeline field is the HFR (and 50/60p) analogue of 4K's `+0x48`
geometry field: the descriptor alone is not enough; the matching pipeline/channel
field must move with it. The earlier "byte-identical 30p record stayed 8-bit"
result is explained: that record carried `byte4`=`00`.

**fps-code caution (why the 25p record was easy to miss).** The record fps field
(`+0x2e`) is a timebase code, and the NTSC rates carry the `×1.001` factor:
`0x138d`=23.976 (24p), `0x0fa4`=29.97 (**30p**, not 25p), `0x07d2`=59.94 (60p),
`0x12c0`=25.0 (**25p PAL**, `120000/4800`). The real 1080 **25p PAL** record is at
head `0x63e34588` (descriptor `0x63e3458d`). `hd-422-pal` flips only that
descriptor, `64 29 01 00 05 07` → `7a 29 02 01 04 06` (`byte4`=`04`, matching the
**factory 4:2:2 descriptors** already baked in the table at `0x63e351a4` etc.) —
descriptor-only, stock ~50M, no sub-descriptor and no bitrate write. Verified
C0006 = 1920×1080 25p `yuv422p10le` 10-bit 55M, 168 frames clean, shot in S-Log3.
Note HD uses `byte4`=`04` while the 4K `uhd-422` family uses `byte4`=`00` — they
are different record classes; do not cross the values. `hdcomp0` red-garbaged the
S-Log3 HD preview because it writes the descriptor on several records *plus* their
sub-descriptors; the single-record descriptor-only path is clean.

### 4K 4:2:2 encoder stability (corruption on extreme detail)

4K 4:2:2 10-bit records reliably on normal subjects, but **extreme
high-frequency detail** (e.g. a dense repetitive wood-slat wall) intermittently
corrupts individual frames — fine uniform stripe garbage, not real image.
Isolated with a controlled same-scene test:

| config | corrupt frames (dense-detail scene) |
|---|---|
| all-intra 300M (`uhd-max` = `uhd-422` + `uhd-alli`) | 5 / 14 |
| Long-GOP 300M (`uhd-422` alone) | 1 / 14 |
| descriptor-only / ~200M (falls back to 8-bit) | 0 / 14 (but not 4:2:2) |

**It is not the SD card.** The corrupt frames are *full-size* (≈1.2 MB, same as
clean frames) — a card buffer underrun truncates frames, these aren't truncated —
and the old slow card recorded 297M clean. Root cause is the encoder's
rate-control/buffer overrunning on extreme spatial complexity at the ~300M that
4K 4:2:2 requires; GOP=1 (all-intra) makes every frame a heavy I-frame, so more
overrun. The mitigation is **prefer `uhd-422` (Long-GOP) over `uhd-max`
(all-intra) for 4K 4:2:2** (5× fewer corrupt frames), and avoid extreme
fine-repetitive detail on the all-intra path. Normal scenes (C0001 office) record
273/273 frames clean.

**Bitrate is tunable (within ~300–400M) — raising it does not fix the
corruption.** The 4:2:2 path engages at any bitrate value *as long as the `+0x48`
buffer-geometry field is written*; it is that geometry field, not a specific
bitrate, that routes the record to the 10-bit 4:2:2 encoder. (A variant that
rewrote only the descriptor/bitrate/CPB and omitted `+0x48` fell back to stock
8-bit — that is the missing geometry field, not a bitrate gate.) Full sweep (Long-GOP, same
dense-detail scene, `+0x48` kept in every case):

| setting | measured | 4:2:2 10-bit | corrupt frames |
|---|---|---|---|
| `uhd-422-200m` | 167M | ✅ | 2 / 16 |
| `uhd-422` (300M) | 249M | ✅ | 1 / 14 |
| `uhd-422-400m` | 326M | ✅ | 1 / 14 |
| `uhd-max` (all-intra 300M) | 250M | ✅ | 5 / 14 |

So 4K 4:2:2 engages at any bitrate from ~200M to ~400M, and the corruption rate
is **roughly bitrate-independent** (~1–2 frames in ~15 on a torture scene) — a
higher ceiling buys image quality, a lower one buys smaller files and longer
record time, but neither changes stability. The only lever that moves corruption
is **GOP: Long-GOP is ~5× cleaner than all-intra.** The overrun is driven by
per-frame spatial-complexity peaks inherent to this encoder path, so extreme
fine-repetitive detail will still drop the occasional frame at any bitrate. A V30
card sustains all three bitrates (the corruption is not the card). `uhd-422-200m`
ships as the efficient option (167M 10-bit 4:2:2 — still well above stock 8-bit
100M), `uhd-422-400m` as the quality option.

To retune bitrate on an already-4:2:2 record, flip only the two bitrate fields
(`0x63e3408c`, `0x63e34094`); the descriptor, CPB, sub-descriptor and `+0x48`
stay put.

The clip is genuine 10-bit 4:2:2, measured from raw pixels: 753 distinct luma
levels (564 not divisible by 4, so true 10-bit not upscaled — 3.9× the tonal
steps of 8-bit), chroma plane 1920×2160 (half width, *full* height = 4:2:2, not
4:2:0's 1920×1080), S-Log3 range correct (median 441, 0% clipped), ~249 Mbps
mean across 273 all-I frames.

## Negative result 1 — 25p 6K oversample tiles 3×

**Goal:** route PAL 25p through the 6K sensor readout (as the a7 III's 24p
"full-pixel readout" path does) for a sharper, oversampled 1080.

**What happened:** `helper/m3pipe1_25p.c` flips the sensor-mode id to the 6K mode
(`0x1f`) and retargets the 25p encoder rows. On camera it applies clean and
records a valid 25p 4:2:2 10-bit ~102M file — **but the frame is the scene tiled
3× horizontally.**

**Why:** 6016 ÷ 1920 ≈ **3.1**. The sensor readout *does* switch to 6K width —
that part works — but the 25p encoder pipeline has no downscaler to resize the
6K-wide line to 1080, so it wraps the wide line into 3 tiles. The telltale was a
horizontal-line anisotropy ratio of ~18 on every oversample clip (the tile
seams) vs ~1.0 on plain 25p.

This matches [NFT-Ai's a7R III analysis](https://github.com/NFT-Ai/sony-a7r3-open-gate):
forcing a wider sensor readout is useless unless the video size/aspect pipeline
(`GetPictureSize`, `GetPictureAspectForCodecDrv`, the encoder input) is patched
too — the block is architectural, not a single switch. To make 25p oversample
work you'd need the a7 III 4.04 analogs of the pipeline resize blocks, not just
the mode id. Kept here as a dead end so others don't repeat it.

## Negative result 2 — uncompressed 4:2:2 (yc reset)

Zeroing the `yc_mode`/comp blocks enables an uncompressed ~1.2 Gbps 1080p 4:2:2
path. A UHS-I card (~800 Mbps sustained) cannot record it, so it never writes to
SD. The compressed 4:2:2 path (from the chroma rows) is the usable one. Dead end
on this card class.

## Negative result 3 — 4K 50p: traced to the sensor-readout layer (not an encoder gate)

The encoder-record view is settled: the UHD record table holds **only ≤30p
records** (24/25/30p, `M=3`); the `M=2` N=60/48 entries in the same region are the
**HD** 120p/100p records, not 4K. There is no 4K 50p encoder record to patch.
**Re-confirmed 2026-12-15** by a full scan of the record table: every 4K (3840-wide)
record is 24/25/30p — zero entries above 30p. So 4K 50p is not a firmware unlock at
all; it is **silicon-locked** (the 24MP sensor cannot read 4K, oversampled from 6K,
at 50fps — the bandwidth Sony reserved for the a7S III / FX3 sensors). Closed:
fabricating a record cannot produce frames the sensor does not deliver.

A later deep pass (sensor-readout layer, not just the encoder records) pinned down
*why* and *where* 4K 50p is gated. Summary of what was established on camera and
by static analysis of `av-cam.bin` (firmware 4.04):

- **The imaging core runs on a separate instruction cache.** RAM exec patches via
  the jiritsu claim-race *do* take effect there — but only after a `cacheflush`
  syscall on the patched range, and they are volatile (code reloads across
  shooting transitions). Earlier "exec patches don't work" readings were off-path
  sites, not a cross-core wall.
- **4K uses a single sensor-readout mode.** A convergence hook on the readout
  dispatcher logged the same readout id (`0x89`) on every sample during 4K record
  (64/64). Forcing it to other ids read as stock or hung the imaging core
  (recovered by battery pull). There is no second, faster 4K readout id to select.
- **Frame rate is not chosen at readout dispatch.** It is the sensor **VTS**
  (frame-length-lines) set downstream. The record-format fps field is
  **metadata only** — patching it (25→50) left the real capture at 25 fps in both
  full-width *and* APS-C/Super35 crop (confirmed by frame count on the clip).
- **The sensor is programmed through a register-descriptor system behind vtable
  method dispatch.** A fixed 12-entry descriptor list (packed `reg_index<<8|flags`)
  is written per cycle through a property setter and consumed by an
  indirectly-called sensor programmer. The descriptor list is identical at 25p and
  100p.
- **Rate-diff localisation (1080p 25 / 50 / 100, same resolution):** every
  persistent config block read cold is rate-flat (no register scales inversely
  with rate as a frame-length VTS must), and the property setter writes the same
  bytes at 25p and 100p. So the rate-dependent VTS value lives in **neither
  persistent memory nor the property layer** — it is generated at the lowest
  sensor-bus-write layer, behind method dispatch, and written straight to sensor
  MMIO.

**Conclusion:** 4K 50p is gated at the sensor-readout timing layer, consistent
with the ILCE-7M3 sensor reading full-width 4K only at ≤30p (oversampled). The
encoder is not the limit; the readout is. A firmware VTS change would be the only
software lever, and it sits behind vtable dispatch at the sensor-bus layer (see
Work in progress). Even reached, the full-width readout bandwidth likely caps it.

### Flash-patch route — implemented, verified persistent, recoverable

`av-cam.bin` is a plain file in the FAT12 partition `nflasha3`, mounted read-write
at `/system`, reachable from the jiritsu service-mode shell both as
`/system/av-cam.bin` and raw `/dev/nflasha3` (av-cam at raw offset `0x14000`); the
on-flash copy is byte-identical to the extracted image, so a record field at VA
lives at file offset `VA - 0x635c6000`. The updater "hash" (`hash_check.sh`) is an
md5 **update-skip cache**, not a signature gate, and the official `.dat` updater
rewrites `nflasha3` — a recovery path. av-cam is a post-boot imaging firmware, so a
bad image crashes only the imaging core and leaves main Linux + USB + update mode
alive.

These **data** record patches (unlike the unlocated exec/VTS work) persist cleanly
when baked into the file, because the encoder re-reads the record table at boot.
`flash_bundle.c` / `flash_uhd422.c` rewrite only the changed bytes in place (≈80 for
the full bundle, 20 for 4K-only) with a two-pass guard (verify-all-then-write, or
write nothing) and read-back verification. **Verified:** after `flash-bundle` + a
battery pull with no RAM mod applied, the camera records 4K 25p and 1080 25p in real
10-bit 4:2:2, clean decode, straight from flash. Recovery: `flash-bundle-off` writes
the stock bytes back, or the Sony `.dat` updater restores the partition. (The 4K
**50p** readout change is still not flashable — that is an exec/VTS path, not a
record-table data field, and remains unlocated.)

## The VTS write site — chased and closed

Sony CMOS sensors follow the SMIA register convention: `0x0340/0x0341` =
frame-length-lines (**VTS**), `0x0342/0x0343` = line-length (**HTS**). A scan of
`av-cam.bin` found a consecutive cluster — `0x341`, `0x342`, `0x343` loaded at
`0x63653ab4`, `0x63653af0`, `0x63653b2c` — one routine writing VTS and HTS back to
back, each register's byte sourced from a field accessor (`0x63c229d8` = `ldr
r0,[r0,#4]`) off a per-mode struct, all funnelling to the sensor-bus primitive
(`0x63d60c70` → `0x639fd180`).

A non-tail capture hook was placed at `0x63653ab4` (log the value + struct pointer,
then continue). It came back **all-zero for 4K 25p, a fresh 4K re-select, and 1080p
25p** — the stub never ran. So this SMIA register-write routine does **not** fire
during normal record: it is cold-init (sensor power-on, before the jiritsu claim
attaches) or dead for this sensor config, and is unreachable by claim-race hooking.

That closes the last reachable lead. Taken with the rate-diff result above, the
live per-mode VTS is computed and written through the sensor-bus **command
dispatcher** (`0x639fd180`, object + 0x1900, args marshalled through indirect
`0x63ad313c` / `0x639fd130`), a function-pointer-dispatched path that static tracing
can't follow and attach-after-boot hooking can't cleanly intercept. With this
RAM/jiritsu toolchain the 4K-50p VTS lever is out of reach; reaching it would need
full function-recovery disassembly of the sensor driver, and the ILCE-7M3's
full-width 4K readout limit (≤30p) likely makes any such patch moot regardless.
Every reachable angle is now exhausted.

## Negative result 4 — HFR all-intra is a proven throughput wall (but short-GOP ships)

Full all-intra works on the 24/25/30p records (`hd_alli`, `uhd_alli`) but **not
on the high-framerate records**. A helper (`hfr_alli`) flips the HFR GOP params
(120p `2/60/120`, 100p `2/48/96`, 60p `3/30/60`, 50p `3/24/48`) to
`M=1/N=1/2N=2` cleanly in RAM, but recording aborts after **<1 second** with the
*"Recovering data"* card-rebuild screen.

**The cause is the BIONZ X encoder's intra throughput — measured, not guessed.**
Sweeping the GOP length per rate gives a hard ceiling in I-frames per second:

| rate | N=1 (all-I) | N=2 | N=3 |
|---|---|---|---|
| 25p | 25 I/s ✅ | — | — |
| 50p | 50 I/s ❌ | **25 I/s ✅** (C0059) | 17 I/s ✅ (C0058) |
| 100p | ❌ | 50 I/s ❌ (C0060–63) | **33 I/s ✅** (C0057) |

Recording holds up to **~33 I/s** and aborts at **50 I/s**. That is the whole
story — not a buffer, not a settable field.

**The cpb theory is dead, proven.** A decimal scan of the record structs
(`scan_cpb_dec`) shows the 50p and 25p records carry **identical** bitrate and
cpb/VBV fields (`i10=6, i11=14647, i12=4`, bitrate `781249`). 25p all-I records
fine; 50p all-I aborts — at the *same* buffer config. The only fields that differ
are the frame-rate period (`i2`, `i14`). So no cpb/VBV field gates all-intra, and
raising cpb cannot help: the encoder already runs all-I at that buffer value, and
only frame rate breaks it. Long-GOP HFR records fine because its P/B frames are
cheap.

**What ships instead:** `hfr-sgop-pal` sets each PAL HFR rate to the densest
I-frame spacing it sustains — 50p N=2 (every other frame I), 100p N=3 (every
third). Both camera-verified. Full all-I HFR stays a hardware wall, same class as
4K 50p; the `hfr_alli` scan addresses and helper are kept for reference.

## Negative result 5 — in-camera movie NR is dispatch-locked (sharpening is menu-owned)

Goal: reach the baked-in movie **noise reduction** that smears fine detail in
S-Log3 (no menu control in movie mode), to recover cleaner cine footage.

**Sharpening is already menu-controlled — not worth patching.** Matched 3 s
frames at Picture-Profile **Detail −7 vs +7** (1080p25 4:2:2, same subject):
acutance (Laplacian variance) 22.2 → 100.2 (4.5×), edge-halo p99.5 16 → 36. The
menu Detail slider owns edge-enhancement across a wide range; **Detail −7 is the
cine setting** and pushing below it is marginal. The reachable half of
image-params is already solved in the menu.

**The NR engine exists and is a separate movie engine — but it is dispatch-locked.**
`av-cam.bin` strings expose a dedicated **NrEe** (Noise-Reduction + Edge-Enhance)
processor with its own **STILL/MOVIE** switch and a loadable coefficient table:

```
[ADF]ProcMsgSetZoomNrEeProc::SetConfig:NOISE TABLE ADR %x SIZE %x
No Read. cause:ready to change NR STL/MOV engine.
filter mode:0x%02x, filter[x,y], chromaFilter[x,y]   (+ coring threshold)
```

So the lever exists in principle (flatten the NOISE TABLE → kill NR). But the
NrEe config is driven by `ProcMsg…SetConfig` — the **same function-pointer /
message-dispatch architecture** that put the 4K-50p VTS write out of reach. The
log/config strings have **no literal-pool pointer and no movw/movt reference** in
the main code region: the NrEe code is a separate sub-core addressed PIC-style
(base register + offset), so static tracing cannot reach the config site and
attach-after-boot hooking cannot intercept the dispatch.

**Live-diff came back negative (the cheap shot).** Scanning the mapped
sensor-config objects at **ISO 800 vs 25600** (NR scales with ISO) changed only
three fields — all **analog-gain / sensor-config**, upstream of the digital NrEe:
`0x640e09bc` 21→26 (gain index), `0x640e09c0` 1→0 (a gain-range flag),
`0x64339f5c` 48911→51829 (sensor value-store gain). No digital-NR strength field
is in the regions we can address. The NrEe config object is unmapped, and
reaching it is a VTS-class problem, not a record-map one.

**Closed.** Movie NR stays out of reach with the RAM/jiritsu toolchain; menu
Detail −7 is the recommended low-sharpening cine setting. The NrEe strings and
the ISO-diff addresses are recorded here for anyone who later cracks the
sub-core dispatch.

## Audio — already uncompressed (no upgrade needed)

Stock a7 III XAVC S audio is already **LPCM 16-bit 48 kHz 2-ch** (`pcm_s16be`,
1536 kbps) — not AAC. There is nothing to "upgrade" to internally. The firmware
carries 4-ch / 6-ch sample paths (`GetFrameSampleNum4ch/6ch`) and an LPCM index
calculator (`CalcLpcmIdxNo`), but 4/6-ch needs the XLR-K-series hardware unit and
24-bit/96 kHz are not in the ADC path. Audio codec selection is also behind the
`ProcAudioInfoEntryCreater` / `AipCmdCb` dispatch (no byte in the video record
struct). No reachable lever, and none needed.

## Negative result 6 — open-gate (3:2 full-height video) has no record, readout-locked

Goal: full-sensor **3:2 open-gate** video (more vertical resolution for reframing),
as shipped on the a7C II / a7 IV hacks.

**No 3:2 video record exists in the table.** A full scan of the record region
returns only 16:9 entries — `1920x1080`, `1280x720`, `3840x2160`. A full-image
scan finds 53 distinct 3:2 dimension pairs (incl. `6000x4000` full sensor and
`3840x2560`), but these are **still-capture / sensor-geometry / scaler
constants**, not video records: the one in record-table range (`3840x2560`
@ `0x63e31848`) is surrounded by `0x33` scaler-ratio bytes and lacks the
`… 01 00 05 07` record-descriptor tail that every real video record carries
(cf. the 3840x2160 record at `0x63e33e78`).

So open-gate is not a disabled record we can flip (the way 4:2:2 / higher
framerates were) — it would require **fabricating a new 3:2 sensor-readout window
plus its record**, which is the sensor-readout layer behind the function-pointer
dispatch. Same class as 4K 50p (negative result 3) and movie NR (negative result
5): out of reach with the RAM/jiritsu toolchain. Consistent with a7 III open-gate
not shipping publicly while the a7C II and a7 IV (different readout paths) do.


### Correction (2026-12-16): open-gate is NOT readout-locked — Arcane Lantern cracked the readout

The "readout wall" call above is **wrong for open-gate** and is left only to show the
dead end the av-cam-only scan reached. Arcane Lantern's a7 III open-gate test kit
(kit 2, v17-v19) gets a **live full-frame 3:2 picture on the LCD** — the sensor
readout window, camera-core composite and per-frame encoder size are all solved.
Open-gate is spread across **four** places, not just av-cam:

- **av-cam** — the encoder's channel/AVC record size (our wheelhouse; ~100 bytes).
- **camera core** — a register-level composite of the crop mode (front end, timing,
  post-scaler lines per strip).
- **`libmpr.so`** (recorder library, mapped in the helper's own process, patched via
  `mprotect` — RAM only) — this is the real last blocker: an **18-row XAVC size
  table** (width/height/flag/id, looked up before a file is created) plus a second
  width compare `cmp.w r2,#0xf00` at `0x7bbf12`. Stock refuses any non-4K size, so
  record aborts with "Recovering data" before a file exists. v19 patches both.
- **`dmm.ko`** (kernel memory-manager frame table, via a read-only `/dev/mem` page
  walk) — needed for 3840x2560 (tests 26/27).

As of v18 (run on one 25p PAL camera) the 3:2 picture showed but recording still
aborted — because the `libmpr.so` size checks were not yet patched. v19 adds them.

### v19 tested on a 25p PAL a7 III (2026-12-16): applies cleanly, still does not record

Ran the v19 kit on an ILCE-7M3, fw 4.04, PAL 25p. Every path **applies** — av-cam,
camera-core, `libmpr.so` size table and `dmm.ko` frame table all reachable, each byte
read back. **No test produced a file.** The remaining blocker is the sensor/camera-core
readout, *upstream* of the `libmpr.so` record path the v19 fix targets:

| Test | Target | Apply | Movie-entry picture | Record |
|------|--------|-------|---------------------|--------|
| 25 | full frame 3456x2304 | DONE (0x20c B) | 16:9, mildly damaged → **hang** | — (hung first) |
| 23 | 1.185x crop 3456x2304 | DONE (0x2ed B) | **stripes**, 16:9 → **freeze** (USB died) | — |
| 27 | full frame 3840x2560 | DONE (0x2be B); dmm.ko reachable | **live**, 16:9, stable ~15s | **Record won't start**, camera locks |

Test 27 is the closest — the only path with a live, stable preview — but pressing
Record changes nothing and the camera then locks (battery pull to recover). So the
readout survives at 3840x2560, yet the record pipeline never engages. `dmm.ko` page
walk matched expected; `libmpr.so` reported reachable on every apply; refresh-loop read
STOCK after each putback (no residual state). Dump-before-record could not be captured
on any test — with a test applied, switching to Movie left libusb seeing 0 Sony
devices (USB did not re-enumerate on the modified movie path); only the stock baseline
dumped cleanly. Tester package (report + captured dumps) sent to Arcane Lantern privately.

So open-gate on the a7 III remains a WIP: the readout is solved, but recording still
fails somewhere between the readout and `libmpr.so` on this body. Not a confirmed
hardware wall, not yet a working mod.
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

### Flash-patch route — mechanically viable, recoverable, but no target yet

For the record (read-only recon, nothing written): `av-cam.bin` is a plain file in
the FAT12 partition `nflasha3`, mounted read-write at `/system`, reachable from the
jiritsu service-mode shell both as `/system/av-cam.bin` and raw `/dev/nflasha3`;
the on-flash head is byte-identical to the extracted image. The updater "hash"
(`hash_check.sh`) is an md5 **update-skip cache**, not a signature gate, and the
official `.dat` updater rewrites `nflasha3` — a recovery path. Because av-cam is a
post-boot imaging-subsystem firmware, a bad av-cam should crash only the imaging
core and leave main Linux + USB + update mode alive. So a persistent flash patch is
*possible and recoverable* — but flashing only makes an exec patch permanent, and
there is no known exec patch that produces 50p (single readout mode; VTS unlocated).
Not written.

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

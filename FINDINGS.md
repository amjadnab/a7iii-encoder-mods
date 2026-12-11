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

## Negative result 3 — 4K 50p is not possible

A read-only dump of the whole UHD record block and the sensor-mode dispatcher
shows the record table holds **only 97M records at ≤30p** (24/25/30p, `M=3`). The
higher-framerate entries in the same region (`M=2`, N=60/48) are the **HD**
120p/100p records, not 4K. There is no 4K 50p record to patch.

Even synthesizing one wouldn't help: the a7 III reads the full 4K sensor area at
≤30p, and 50/60p only via a reduced readout that this sensor doesn't offer for
4K. So 4K 50p is blocked at the hardware level, same class as 4K HFR and true
open-gate. Not pursued.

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

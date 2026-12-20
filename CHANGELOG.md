# Changelog

All notable changes to this project are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com). Every mod listed under **Added**
was verified on camera (ILCE-7M3, firmware 4.04) before shipping.

## [0.4.1] — 2026-12-20

### Fixed
- **Desktop app now runs on any Mac, not just the build machine (issue #2).** v0.4.0
  baked an absolute `run.sh` path at compile time, so the prebuilt app pointed at a
  dead path on anyone else's machine. The app now resolves `run.sh` at runtime —
  saved choice → `~/a7iii-encoder-mods/run.sh` → `~/sony-a7iii/re/run.sh` → a one-time
  file picker (remembered) — and the shipped binary no longer embeds a home path.
- **README `hdcomp0` prerequisite was wrong and unobtainable (issues #1, #2).** The
  docs told users to "apply 4:2:2 first (`hdcomp0`, from Arcane Lantern's kit)", but
  that component isn't shipped and isn't in ArcaneLantern. HD 4:2:2 is **self-contained
  in this repo** via the `hd-422-*` commands (descriptor-only flips) — no external
  component needed. Corrected the prereq note, the prerequisites list, and the 4K-status
  line. (4K 4:2:2 remains broken regardless — it is not an `hdcomp0` dependency.)

## [Unreleased]

### Fixed (documentation correction)
- **4K 4:2:2 10-bit was wrongly listed as working — it is BROKEN.** Frame inspection
  (17 Dec) shows modded 4K 4:2:2 is corrupt (magenta chroma + row tearing, worsening
  through the clip) on every bitrate and card. Prior "clean" claims relied on `ffmpeg`
  decode-error count, which reads 0 even on visibly corrupt footage — the 4K clips were
  never frame-checked until now. **HD 4:2:2 (all PAL rates) is frame-verified clean** and
  unaffected — the fault is specific to the 4K record. README/CHANGELOG corrected; added
  a "4K 4:2:2 status" section. 4K 4:2:2 needs more RE (there's a way, not found yet). For
  4K now: stock or 8-bit 4:2:0 bitrate mods. Reliable flash config: `flash-bundle` +
  `restore4k` = HD 4:2:2 + 4K stock.

## [0.4.0] — 2026-12-16

### Added
- **Open-gate (3:2 full-sensor video): Arcane Lantern kit 2 v19 tested on a 25p PAL a7 III — applies cleanly, still does not record.** All paths apply (av-cam, camera-core, `libmpr.so` size table, `dmm.ko` frame table; bytes read back), but no PAL test produced a file. Test 27 (full 3840x2560) is closest — live stable preview — yet Record won't engage and the camera locks; tests 25/23 hang/freeze at the readout. Blocker is upstream of the `libmpr.so` fix v19 targets. Full matrix + per-path detail in FINDINGS.md (Negative result 6 → v19 tester section). Not a confirmed hardware wall, not yet a working mod.
- **Sustained-record validation: no framerate corrupts files.** Pure-flash (no RAM mod) ~30s dense-detail decode checks pass `ffmpeg -v error` with 0 errors on the three highest-rate / HFR worst cases: 4K 25p 300M (31s), 1080p100 299M (3168 frames / 31.68s), 1080p120 201M (3780 frames / 31.5s), all `yuv422p10le`. Every framerate was already short-clip decode-clean; HD 24-60p run lower data rates than these, so they are covered. The only corruption seen was 4K-specific (500M buffer overrun — reverted to 300M; extreme fine-repetitive detail at all-intra — fixed by the Long-GOP default). The permanent flash set ships clean across the board. Note: in-camera playback of 10-bit 4:2:2 stutters (LCD decode limit) but files are intact — not corruption.
- **4K 500M flagged unstable for sustained/30p record; 300M is the stable ceiling.** Flashing 4K to 500M overruns the buffer on 4K 30p (~440M actual: stops ~9s with "recovering data") and is only safe for short 4K 25p clips. uhd-422-500m / flash-4k500 remain available but are NOT recommended; 300M (uhd-422, ~249M actual) is the proven sustained ceiling, 400M short-clip-only. Note: 10-bit 4:2:2 plays back stuttery in-camera (LCD decode limit) but files are intact — not corruption.
- **4K 4:2:2 scales past 400M (no HFR-style cap); 4K 50p confirmed hardware-locked.** 4K 25p 4:2:2 at the 500M setting records ~357M actual on dense detail (clean 10-bit), up from 326M at 400M — 4K has no artificial bitrate cap, unlike HFR (120p hard-capped ~206M). New `uhd-422-500m` max-quality option. 4K 50p: the entire av-cam record table has zero 4K records above 30p, so it is not a firmware unlock — the mode does not exist, and the 24MP sensor cannot read 4K (oversampled from 6K) at 50fps. Silicon-locked, closed.
- **One-command `flash-all` + "Make permanent" app button + HFR bitrate ceilings mapped.** `flash-all` bakes every framerate (52 fields: PAL 4K25/HD25/50/100p + NTSC 4K24/30/HD24/30/60/120p) into av-cam flash in one claim; the Desktop one-click app gains a "Make PERMANENT" option (and "Revert FLASH"). HFR bitrate is pipeline-capped per framerate: 120p 4:2:2 maxes ~206M (setting both avg 0x63e342e4 and peak/hi-rate 0x63e342ec to 300M still yields 206M on dense detail), 100p ~292M (hd100_300m); the ceiling scales inversely with framerate, so both already ship at their max. The hi-rate/peak field is a 2nd bitrate field at record+0x1b (hd100_300m = 6 fields vs hd100's 5).
- **1080p120 4:2:2 10-bit cracked + every framerate now flash-permanent.** The last holdout falls: 1080p120 records real 10-bit 4:2:2 (C0007/C0008 = 119.88fps yuv422p10le 205M, clean) once its HFR record gets the full 5-field treatment (descriptor + bitrate 200M + 2 CPB + the create_ch pipeline field 0x63e38ae4), the same recipe hd100 uses on 100p. The create_ch field is the HFR/50-60p analogue of 4K's +0x48 geometry field. The earlier "120p = throughput wall" was a 1-field attempt. hd-422-120p-v2. Flash persistence extended to ALL framerates: flash-ntsc bakes NTSC 4K24/30p + HD24/30/60p, flash-120p bakes 1080p120 (both cold-boot verified, no RAM mod). The "50p flash gap" was a false alarm (flashread50/scan50ram proved the flash loads 50p into RAM at cold boot). Full permanent coverage: PAL 4K25/HD25/50/100p + NTSC 4K24/30/HD24/30/60/120p.
- **Flash persistence (permanent mods).** `flash-bundle` / `flash-uhd422` bake record-table patches into `/system/av-cam.bin` so they survive battery pull — no re-apply. In-place rewrite of only the changed bytes (~80 for the full bundle) with a two-pass verify-then-write guard and read-back check; FAT structures untouched. Verified: after flashing + a battery pull with no RAM mod, the camera records 4K 25p and 1080 25p in real 10-bit 4:2:2 from flash. Recoverable via `flash-bundle-off` or the Sony `.dat` updater. **Writes camera firmware flash — brick risk; see README "Flash persistence".**

### Added
- **10-bit 4:2:2 verified on every framerate + 4K 30p correction.** Full measured test (tests/10bit/): 4K 24/25/30p and HD 24/25/30/50/60/100p all record real 10-bit 4:2:2 (740-1024 distinct luma levels, ~4x the tonal steps of 8-bit, true 4:2:2 chroma geometry); only 1080p120 stays 8-bit. **4K 30p works** (290M, 958 levels) - corrects the earlier "4K 30p -> 8-bit throughput wall" (it was a wrong-record error; 4K 24p and 30p share NTSC rec C, so uhd-422-ntsc enables both). The ~207 Mpix/s "ceiling" is disproven (4K 30p=248 works, 1080p120=249 doesn't). Confirmed end-to-end in DaVinci Resolve.

### Investigated
- **4K 4:2:2 encoder stability isolated.** Extreme high-frequency detail intermittently corrupts individual frames at the ~300M that 4K 4:2:2 requires — **not the SD card** (corrupt frames are full-size, not truncated; the old slow card recorded 297M clean). Controlled same-scene test: all-intra 300M (`uhd-max`) = 5/14 corrupt, Long-GOP 300M (`uhd-422`) = 1/14 (5× better). Mitigation: prefer `uhd-422` (Long-GOP) over `uhd-max` (all-intra) for 4K 4:2:2, and avoid extreme fine-repetitive detail. **Bitrate is tunable ~200–400M (all engage 4:2:2 10-bit with `+0x48` kept): `uhd-422-200m` (167M, efficient), `uhd-422` (249M), `uhd-422-400m` (326M). Corruption is roughly bitrate-independent (200M 2/16, 300M 1/14, 400M 1/14) — only GOP moves it (Long-GOP ~5× cleaner than all-intra). A V30 sustains all three.** It is the `+0x48` buffer-geometry field, not the bitrate, that routes a record to the 4:2:2 encoder (a variant that omitted `+0x48` fell back to 8-bit — the missing geometry field, not a bitrate gate). Added raw-pixel verification of the clean path: true 10-bit (753 luma levels, 564 not ÷4 → 3.9× the tonal steps of 8-bit), chroma 1920×2160 (full height = real 4:2:2), S-Log3 range correct, 273/273 all-I frames at 249 Mbps mean.

### Added
- **HD 4:2:2 10-bit internal, 50p (PAL)** (`hd-422-50p`) — real 10-bit 4:2:2 at 1080p 50p, descriptor-only on the 50p record (`0x63e344c5`, class 0x2a, same transform as 60p). Verified: C0002 = 50p `yuv422p10le` 58M, 288 frames clean, S-Log3.
- **HD 4:2:2 10-bit internal, 30p + 60p** (`hd-422-30p`, `hd-422-60p`; needs NTSC mode) — real 10-bit 4:2:2 (`yuv422p10le`) at 1080p 30p and 60p. **Corrects the earlier "30p/60p 4:2:2-disabled above av-cam" finding**, which was a descriptor-byte bug (`byte4`=`00` is malformed → silent 8-bit fallback), not a slot gate. Fix: descriptor-only `byte4`=`04` on each framerate's own record (`0x63e34529` 30p class 0x29; `0x63e34461` 60p class 0x2a), matching the firmware's factory 4:2:2 descriptors. Verified: C0001 = 29.97p `yuv422p10le` 51M 168f clean; C0003 = 59.94p `yuv422p10le` 56M 360f clean, both S-Log3.
- **HD 4:2:2 10-bit internal, PAL 25p** (`hd-422-pal`, 1080p25) — real 10-bit 4:2:2 (`yuv422p10le`) at 1080p **25p** with no mode switch, clean under S-Log3. Flips only the real 25p PAL record's codec descriptor (`0x63e3458d`, `64 29 01 00 05 07` → `7a 29 02 01 04 06`, `byte4`=`04` matching the firmware's own factory 4:2:2 descriptors) — descriptor-only, stock ~50M bitrate, no sub-descriptor write. The earlier fps-map misread `0x0fa4` (29.97/30p) as 25p; the real 25p code is `0x12c0`. Verified: C0006 = 1920×1080 25p `yuv422p10le` 10-bit 55M, 168 frames clean decode. Supersedes Arcane Lantern's `hdcomp0` for 25p, which writes extra records + sub-descriptors and corrupts the S-Log3 HD preview (red striped live view).
- **HD 4:2:2 10-bit internal** (`hd-422-ntsc`, 1080p24) — real 10-bit 4:2:2 (`yuv422p10le`) at 1080p24, same transform as the 4K mod (the HD record's `+0x48` is already 1080-correct, so no geometry write needed). Verified: C0007 = 1920×1080 24p `yuv422p10le` 10-bit 114M, clean decode. Switch the body to NTSC to select 24p.
- **4K 4:2:2 10-bit internal** (`uhd-422`, PAL 25p; `uhd-422-ntsc`, 24p) — real 10-bit 4:2:2 (`yuv422p10le`) H.264 recording in-camera, a mode the ILCE-7M3 never exposes in its menu (stock 4K is 8-bit 4:2:0). The a7 III silicon *does* carry a 10-bit 4:2:2 encoder — stock firmware simply never routes a 4K record to it. The mod rewrites the 4K record's codec descriptor (class `0x64`→`0x7a`, chroma `01`→`02`), its paired sub-descriptor, bitrate/CPB to 300M, **and** a buffer-geometry field (`+0x48`) that must be written for the 4:2:2 engine to accept the record — without it the camera silently falls back to stock 8-bit 4:2:0. Verified: C0120 = 3840×2160 25p `yuv422p10le` 10-bit 248M, 105 frames decode clean, 1:1 crop shows true 4K detail; C0002 = 3840×2160 24p `yuv422p10le` 10-bit 290M, 144 frames clean. To shoot 24p, switch the body to NTSC (Setup → NTSC/PAL Selector; reformats the card).
- **Why it works, and the ceiling:** the 4:2:2 10-bit encoder sustains ~207–210 Mpix/s. 1080p100, 4K 25p and 4K 24p are all 207 Mpix/s — all record. 4K **30p** (29.97) is 248 Mpix/s, over the rate — it rejects and falls back to stock 8-bit 4:2:0 (C0001 = 420 104M). So 4K 4:2:2 10-bit is available at **24p and 25p only**; 30p is an encoder-throughput limit, not a config gap.

### Changed
- **Negative result 3 (4K 50p)** rewritten from the shallow encoder-record view to a sensor-readout-layer investigation. Established on camera: the imaging core runs on a separate I-cache (exec patches work after `cacheflush`, but are volatile); 4K uses a single readout id `0x89` (convergence hook, 64/64 samples); the record-format fps field is metadata only (25→50 patch left real capture at 25 fps in full-width *and* APS-C crop); the sensor is programmed through a vtable-dispatched register-descriptor system whose writes are byte-identical at 25p vs 100p. Rate-diff at 1080p 25/50/100 shows the VTS value is in neither persistent memory nor the property layer — it is written at the sensor-bus layer behind method dispatch. 4K 50p is a sensor-readout gate, not an encoder gate. See [FINDINGS.md](FINDINGS.md).

### Documented (recon only — nothing written)
- **Flash-patch route** — `av-cam.bin` is a plain file in FAT12 `nflasha3`, mounted rw at `/system`, writable from the jiritsu service shell; updater "hash" is an md5 update-skip cache (not a signature gate); official `.dat` updater rewrites the partition (recovery path). Persistent flash patching is viable and recoverable, but has no 50p target yet. Not written.

### Investigated and closed
- **VTS write site** — SMIA sensor registers `0x0340`–`0x0343` (VTS/HTS) are written in a consecutive routine at `0x63653ab4`/`af0`/`b2c` in `av-cam.bin`, values from a per-mode struct via `0x63c229d8`, funnelling to the sensor-bus primitive `0x63d60c70`→`0x639fd180`. A capture hook at `0x63653ab4` came back all-zero for 4K 25p, a fresh 4K re-select, and 1080p 25p — the routine never fires during record (cold-init or dead for this config), unreachable by claim-race hooking. Live per-mode VTS goes through the function-pointer-dispatched command path `0x639fd180`, which static tracing can't follow and attach-after-boot hooking can't intercept. The 4K-50p VTS lever is out of reach with this toolchain; see [FINDINGS.md](FINDINGS.md).

## [0.3.0] — 2026-12-11

### Added
- **HFR short-GOP (PAL)** (`hfr-sgop-pal`) — 50p → I-frame every 2nd frame (N=2), 100p → every 3rd (N=3), M=1 (no B-frames). The densest I-frame spacing each PAL high-framerate sustains in real time. Verified: C0059 = 50p `I P I P` (25 I/s), C0057 = 100p `I P P` (33 I/s), both at stock bitrate. Far better for grading/editing than stock N=24/48.

### Changed
- **Negative result 4 (HFR all-intra)** promoted from "probable" to **proven impossible**. New per-rate data: the encoder records clean up to 33 I/s (100p N=3) but aborts at 50 I/s (100p N=2, 50p N=1). The cpb theory is now definitively dead — a decimal scan shows the 50p and 25p records carry **identical** bitrate/cpb/VBV fields, yet 25p all-I works and 50p all-I aborts. Only frame rate differs, so no buffer field gates it. See [FINDINGS.md](FINDINGS.md).

## [0.2.1] — 2026-12-10

### Changed
- **HD all-intra** (`hd-alli`) promoted to verified — C0047 = 1920×1080 25p, 100% I-frames. Was shipped unverified in 0.2.0.

## [0.2.0] — 2026-12-10

### Added
- **4K 300M** (`uhd-br300`) — 4K 97M → 300M (stays 8-bit 4:2:0; needs a fast UHS-I card). Verified: C0045 = 297M.
- **4K all-intra** (`uhd-alli`) — 4K 24/25/30p GOP=1, every frame an I-frame. `uhd-alli-300` applies it with 300M in one go. Verified: C0045 = 100% I-frames (3840×2160 25p, 297M). First time this body shoots 4K all-intra.
- **av-cam record map**: all-intra needs M=1/N=1/2N=2 (not just N); params block sits 0x1a before the bitrate field ([FINDINGS.md](FINDINGS.md)).

### Documented (built, not yet camera-verified)
- **HD all-intra** (`hd-alli`, pair with `hd-br194` via `hd-alli-194`) — same transform as the verified 4K all-intra, on the HD records. Compiles; unshot.

### Documented (does not work)
- **4K 50p** — no firmware record exists and the sensor can't read 4K at 50fps. Hardware-blocked, like 4K HFR / open-gate.

## [0.1.0] — 2026-12-10

First public release.

### Added
- **194M 4:2:2** (`hd-br194`) — HD 50M → 194M bitrate ceiling across 24/25/30/50/60p. Verified: C0020 = 109M VBR.
- **4K 150M** (`uhd-br150`) — 4K 97M → 150M (stays 8-bit 4:2:0). Verified: C0024 = 149M.
- **Short GOP** (`hd-gop6`) — I-frame every 6 on 24/25/30p for cleaner grading/editing. Verified: I every 6.
- **100p 300M** (`hd100-300m`) — 100p/120p raised to 300M (needs 4:2:2 first). Verified: 292M 4:2:2.
- **HD 50M base** (`hd50`) — restores HD 50M record rows.
- **100p enable** (`hd100`) — enable 100p/120p HFR.
- `run.sh` launcher with the jiritsu claim-race, `build.sh` (ziglang cross-compile), `scripts/jiritsu.py` transport.
- **FINDINGS.md** — the `av-cam.bin` encoder record map (bitrate/CPB/GOP/chroma offsets) and record-ID table for firmware 4.04.
- GPL-3.0-only license and NOTICE with Arcane Lantern's section-7 terms.

### Documented (does not work — kept so others don't repeat it)
- **25p 6K oversample** (`helper/m3pipe1_25p.c`) — sensor mode flips to 6K but the 25p pipeline has no downscaler, so the frame tiles 3× (6016 ÷ 1920 ≈ 3). Not usable.
- **Uncompressed 4:2:2 (yc reset)** — enables a ~1.2 Gbps path a UHS-I card can't record. Dead end on SD.

### Credits
Based on [Arcane Lantern](https://github.com/ArcaneLantern)'s a7 III open-gate test kit (jiritsu method, m3og framework, `hdcomp0`/`hd120` components). Uses [Sony-PMCA-RE](https://github.com/ma1co/Sony-PMCA-RE) by ma1co.

[0.4.1]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.4.1
[0.4.0]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.4.0
[0.3.0]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.3.0
[0.2.1]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.2.1
[0.2.0]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.2.0
[0.1.0]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.1.0

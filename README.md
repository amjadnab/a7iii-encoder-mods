# a7 III encoder mods (ILCE-7M3, firmware 4.04)

[![build helpers](https://github.com/amjadnab/a7iii-encoder-mods/actions/workflows/build.yml/badge.svg)](https://github.com/amjadnab/a7iii-encoder-mods/actions/workflows/build.yml)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3--only-blue.svg)](LICENSE)
![Firmware 4.04](https://img.shields.io/badge/firmware-4.04-informational)
![apply RAM or flash](https://img.shields.io/badge/apply-RAM%20(revertible)%20or%20flash%20(permanent)-success)

Video-encoder upgrades for the Sony a7 III: higher bitrate, 4:2:2 at higher
rates, and short-GOP, applied over USB in service mode. Apply them two ways:
**RAM-only** (default — reverts on a battery pull) or **flashed to av-cam**
(permanent — survives a battery pull; see [Flash persistence](#flash-persistence) below).
4:2:2 10-bit is **frame-verified clean on HD** (1080 24/25/30/50/60/100/120p). **4K
4:2:2 is NOT working** — it produces corrupt frames (magenta-chroma + row-tear,
worsening through the clip) on every bitrate and card tested. Earlier "clean"
claims were a validation error: `ffmpeg` decode-error count reads 0 even on
visually corrupt footage, so 4K 4:2:2 was never actually frame-checked until it
was — and it fails. 4K 4:2:2 needs more work (see [4K 4:2:2 status](#4k-422-status)).
For 4K, use the 8-bit 4:2:0 bitrate mods (those are fine) or shoot stock.

See [CHANGELOG.md](CHANGELOG.md) for what's shipped.

> **Based on [Arcane Lantern](https://github.com/ArcaneLantern)'s a7 III
> open-gate test kit.** This project reuses Arcane Lantern's jiritsu claim-race
> method, their m3og helper framework, and their 4:2:2 (`hdcomp0`) and 120p
> (`hd120`) components. What is new here is the reverse engineering of the
> `av-cam.bin` encoder **record map** (bitrate / CPB / GOP / chroma fields) and
> the helper sources that apply it. GPL-3.0-only, with Arcane Lantern's section-7
> terms — see [NOTICE](NOTICE). Uses [Sony-PMCA-RE](https://github.com/ma1co/Sony-PMCA-RE)
> by ma1co (MIT).

## ⚠️ Risk

Patching a running camera's memory is at your own risk. Applied RAM-only (the
default), a 10-second battery pull reverts everything — but a bad patch can hang
the camera until you pull the battery, and no one but you is responsible for your
hardware. Flashing to av-cam (opt-in) is permanent and carries real brick risk —
see [Flash persistence](#flash-persistence) below. Only ever apply from a stock camera. Verified on one body (fw 4.04,
PAL 25p). Other bodies/firmware are untested — **the byte offsets are specific
to firmware 4.04 and must not be used on any other version.**

## What works (verified on camera)

![Mods table — verified encoder mods for the a7 III](docs/mods-table.png)

| Mod | command | effect | verified |
|---|---|---|---|
| **4K 4:2:2 10-bit** | `uhd-422` | ⚠️ **BROKEN — do not use.** Writes a `yuv422p10le` 4K stream but the frames are corrupt (magenta-chroma + row-tear, worsens through clip) on every bitrate (125/250/300M) and card. The earlier ✅ was decode-error-only (reads 0 on garbage); frame inspection fails. Needs more RE — see [4K 4:2:2 status](#4k-422-status) | ❌ corrupt frames (C0006/09/10/11, 17 Dec, frame-checked) |
| **HD 4:2:2 10-bit (25p)** | `hd-422-pal` | 1080p **real 10-bit 4:2:2** at **25p (PAL)** — descriptor-only on the real 25p record (fps `0x12c0`), stock ~50M VBR. Clean with S-Log3 | ✅ C0006 25p 55M `yuv422p10le`, 168 frames clean |
| **HD 4:2:2 10-bit (30p)** | `hd-422-30p` | 1080p **real 10-bit 4:2:2** at 30p (needs NTSC mode), descriptor-only | ✅ C0001 29.97p 51M `yuv422p10le`, 168 frames clean |
| **HD 4:2:2 10-bit (50p)** | `hd-422-50p` | 1080p **real 10-bit 4:2:2** at **50p (PAL)**, descriptor-only (class `0x2a`) | ✅ C0002 50p 58M `yuv422p10le`, 288 frames clean |
| **HD 4:2:2 10-bit (60p)** | `hd-422-60p` | 1080p **real 10-bit 4:2:2** at 60p (needs NTSC mode), descriptor-only (class `0x2a`) | ✅ C0003 59.94p 56M `yuv422p10le`, 360 frames clean |
| **HD 4:2:2 10-bit (24p)** | `hd-422-ntsc` | 1080p **real 10-bit 4:2:2** at 24p (needs NTSC mode) | ✅ C0007 24p 114M, clean decode |
| **194M 4:2:2** | `hd-br194` | HD 50M → 194M ceiling, all of 24/25/30/50/60p | ✅ C0020 = 109M VBR |
| **4K 150M** | `uhd-br150` | 4K 97M → 150M (stays 8-bit 4:2:0) | ✅ C0024 = 149M |
| **4K 300M** | `uhd-br300` | 4K 97M → 300M (needs a fast UHS-I card) | ✅ C0045 = 297M |
| **4K all-intra** | `uhd-alli` | 4K 24/25/30p GOP=1, every frame I (use `uhd-alli-300` to pair with 300M) | ✅ C0045 = 100% I |
| **HD all-intra** | `hd-alli` | HD 24/25/30p GOP=1, every frame I (use `hd-alli-194` to pair with 194M) | ✅ C0047 = 100% I |
| **Short GOP** | `hd-gop6` | I-frame every 6 on 24/25/30p (cleaner grades/edits) | ✅ I every 6 |
| **HFR short-GOP (PAL)** | `hfr-sgop-pal` | 50p → I every 2nd frame, 100p → I every 3rd (M=1, no B). Max I-frame density HFR sustains; true all-I overruns the encoder | ✅ C0059 50p N=2, C0057 100p N=3 |
| **100p 300M** | `hd100-300m` | 100p/120p to 300M (needs 4:2:2 first) | ✅ 292M 4:2:2 |
| HD 50M base | `hd50` | restores HD 50M record rows if needed | ✅ |
| 100p enable | `hd100` | enable 100p/120p HFR | ✅ |
| 1080p120 4:2:2 | `hd-422-120p-v2` | 1080p120 10-bit 4:2:2 (5-field) | ✅ C0007 205M |

Apply **4:2:2 first** with the matching `hd-422-*` command from the table above —
the bitrate mods only raise the ceiling; the 4:2:2 chroma is the descriptor flip
those commands do themselves. **No external component (no `hdcomp0`) is needed** —
HD 4:2:2 is self-contained in this repo. Each `-off` reverts.

> **S-Log3 note:** a *broad* 4:2:2 flip that rewrites several records plus their
> sub-descriptors (the early ArcaneLantern `hdcomp0` approach) corrupts the HD
> preview under a log profile (red striped live view). The `hd-422-*` commands here
> avoid that — each flips only one real record's descriptor (e.g. `hd-422-pal`: the
> 25p record `0x63e3458d`, `64 29 01 00 05 07` → `7a 29 02 01 04 06`, no
> sub-descriptor), so they stay clean under S-Log3.

All-intra needs enough bitrate to hold up: pair HD with `hd-br194` and 4K with
`uhd-br300` — the `hd-alli-194` and `uhd-alli-300` commands apply both at once.

**HFR all-intra is not possible** — the BIONZ X encoder tops out around 33–49
I-frames/sec, so full all-I at 50p (50 I/s) or 100p aborts the recording. The
densest you can run is `hfr-sgop-pal` (50p N=2, 100p N=3) — still a big step up
from the stock N=24/48 for grading and editing. **4K 50p** has been traced to the
sensor-readout timing layer (not an encoder gate): a single 4K readout id, fps set
by the sensor VTS behind vtable dispatch, record-format fps field is metadata only.
The VTS write site at `0x63653ab4` was chased and closed (cold-init, never fires) — see
Work in progress in [FINDINGS.md](FINDINGS.md). Both limits are documented there.

## What doesn't work (documented so you don't repeat it)

See **[FINDINGS.md](FINDINGS.md)**:

- **25p 6K oversample** (`helper/m3pipe1_25p.c`): the sensor mode *does* flip to
  6K, but the 25p pipeline has no downscaler, so the frame tiles **3×** across
  the width (6016 ÷ 1920 ≈ 3). Not usable without the pipeline resize blocks.
- **Uncompressed 4:2:2 (yc reset):** enables a ~1.2 Gbps path a UHS-I card can't
  record. Dead end on SD.

## Requirements

- Sony a7 III (ILCE-7M3) on **firmware 4.04**.
- macOS or Linux, Python 3, `libusb`.
- [Sony-PMCA-RE](https://github.com/ma1co/Sony-PMCA-RE) cloned to `tools/Sony-PMCA-RE`.
- `pip install ziglang` to build the helpers (bare-metal ARM, no libc).
No external encoder component is required — HD 4:2:2 (all framerates, incl. 120p
via `hd-422-120p-v2`) ships in this repo as the `hd-422-*` commands.

## Install

```sh
# 1. Get the kit
git clone https://github.com/amjadnab/a7iii-encoder-mods
cd a7iii-encoder-mods

# 2. Dependencies
pip install ziglang                                        # ARM cross-compiler
git clone https://github.com/ma1co/Sony-PMCA-RE tools/Sony-PMCA-RE   # USB transport
#   macOS: brew install libusb        Linux: sudo apt install libusb-1.0-0

# 3. Build the helpers (see Build below for one-mod builds)
cd helper
for m in hd_br194 uhd_br150 uhd_br300 uhd_alli hd_alli hd_gop6 hd100_300m hd50 hd100; do
  ./build.sh $m.c libJit_${m}_apply.so
  ./build.sh $m.c libJit_${m}_putback.so -DPUTBACK
done
cd ..
```

That's it — no system install, nothing written to your machine's config. Run mods
straight from the repo folder with `sudo ./run.sh <mod>` (see [Use](#use)). To
remove, delete the folder; nothing persists.

## Build

The helpers are bare-metal ARM (EABI, no libc), cross-compiled with
[ziglang](https://ziglang.org) so they build on any host without an ARM toolchain.

**Prerequisites**

```sh
pip install ziglang                                         # the cross-compiler
git clone https://github.com/ma1co/Sony-PMCA-RE tools/Sony-PMCA-RE   # USB transport
# macOS: brew install libusb   |   Linux: apt install libusb-1.0-0
```

**Build one mod** (each source builds two `.so` — apply and putback):

```sh
cd helper
./build.sh hd_br194.c libJit_hd_br194_apply.so              # apply (no flag)
./build.sh hd_br194.c libJit_hd_br194_putback.so -DPUTBACK  # putback
```

**Build everything** (apply + putback for every mod):

```sh
cd helper
for m in hd_br194 uhd_br150 uhd_br300 uhd_alli hd_alli hd_gop6 hd100_300m hd50 hd100; do
  ./build.sh $m.c libJit_${m}_apply.so
  ./build.sh $m.c libJit_${m}_putback.so -DPUTBACK
done
```

`build.sh` invokes `python3 -m ziglang cc` with the a7 III target flags
(`arm-linux-gnueabi`, `cortex_a5`, `-nostdlib -ffreestanding`). The `.so` files are
build artifacts — they're git-ignored, never committed.

Every push builds all helpers in CI ([`build.yml`](.github/workflows/build.yml)):

![CI build passing — all helpers compiled to ARM ELF](docs/ci-passing.png)

## Use

1. Camera in **Mass Storage** USB mode, connected.
2. Run the mod. It starts a claim race — flip the camera **power OFF→ON every
   ~2s** until it prints `CLAIMED`, then leave it on:

   ```sh
   sudo ./run.sh hd-br194
   ```

3. Shoot. **Battery-pull to revert** (or run `hd-br194-off`).

### One-click bundle (PAL)

`sudo ./run.sh all` applies a PAL-coherent cinema set in one claim. **Note: the
4K 4:2:2 part of this bundle is currently broken (corrupt frames — see
[4K 4:2:2 status](#4k-422-status)); shoot 4K stock or 8-bit-4:2:0 bitrate mods
until it's fixed.** The HD 4:2:2 10-bit (25p), HD 194M (24–60p), 100p 300M and
short-GOP parts are frame-verified clean. `all-off` reverts them.
4K 4:2:2 bitrate variants (`uhd-422-200m`, `uhd-422`, `uhd-422-400m`) inherit the
same 4K 4:2:2 corruption — do not rely on them yet.

### 4K 4:2:2 status

4K 4:2:2 10-bit does **not** work yet. The record writes a `yuv422p10le` 3840×2160
stream, but every frame is corrupt (magenta chroma blocks + horizontal row tearing,
worsening through the clip) — reproduced on multiple bitrates (125/250/300M), both
Long-GOP and all-intra, a slow card and a fast card, and across cold boots.

**HD 4:2:2 uses the same descriptor transform (the in-repo `hd-422-*` commands) and is clean**, so the fault
is specific to the 4K record.

**Progress (17 Dec) — root bug found, half-fixed:** diffing the descriptor transforms,
every working record sets descriptor **byte 4 = stock − 1** (HD `05→04`, HD120 `01→00`).
The 4K transform instead **zeros** it (`05→00`) on both 4K descriptors — a copy error.
Fixing byte 4 to `04` (`uhd-422-fix` / `force-fix`, descriptor becomes `7a 33 02 01 04 06`)
**fixes the luma and the left half of the frame** — structure is correct across the
whole image and the left 1920px is fully clean. What remains is a **chroma-width fault
on the right half** (x ≥ 1920 reads magenta): the chroma plane is valid only for the
left 1920 columns of the 3840-wide image. This is a separate field — **not** the
`0x63e340bc` geometry/mode field (swept `80073804` / `80077008` / `000f3804` /
`000f7008` — the stock value forces 8-bit 4:2:0, the others leave the split unchanged)
and not in the 7 record fields patched today. The split is at exactly x=1920 and the
right-half chroma is **noise that tracks the luma texture** — i.e. chroma for x≥1920 is
being read from the wrong memory (luma bytes interpreted as chroma), which points to a
wrong **chroma-plane base/stride in the imaging-pipe DMA**, not a format field in the
encoder record.

Ruled out along the way: the geometry field (above); and the "two 1920-wide slices"
theory — the class-0x33 records come in byte-identical pairs (`0x63e34079` / `0x63e340dd`),
but applying the full byte-4 fix to both of a pair changed nothing. Every reachable
encoder-record field has been patched; the chroma stride is not among them. It almost
certainly lives behind the same param-sequencer / imaging-pipe **dispatch wall** as the
color matrix and sensor-readout timing (VTS, 4K50) — registers that are idle during the
USB mass-storage claim window, so the claim-race toolchain can't reach them.

**Status: root cause (byte 4) found and fixed; the remaining chroma-stride field is
dispatch-walled and not reachable with the claim-race method.** Fixing it likely needs a
different foothold (a persistent on-camera agent, or JTAG). Byte-4 fix lives in
`helper/uhd_422_fix.c`. Contributions welcome. Until then: 4K = stock or 8-bit 4:2:0
bitrate mods; HD = full 4:2:2.

### Desktop app (native SwiftUI)

`app/` is a dependency-free native macOS app — a clean Apple-style window with the
four actions (Apply all · Make permanent · Revert RAM · Revert flash) and the
claim-race streamed **live inside the app** (no Terminal window).

**Prebuilt (Apple Silicon):** grab `a7-III-Cine-v0.4.1-macos-arm64.zip` from the
[latest release](https://github.com/amjadnab/a7iii-encoder-mods/releases/latest),
unzip, move to `/Applications`. It looks for `run.sh` at `~/a7iii-encoder-mods/run.sh`
(or `~/sony-a7iii/re/run.sh`); if it's elsewhere, the app prompts you to pick it once
and remembers the choice. (v0.4.0 had a hardcoded build path that only worked on the
machine it was compiled on — fixed in v0.4.1.)
Ad-hoc signed → first launch: right-click → Open (or `xattr -cr "a7 III Cine.app"`).

**Build your own** (points it at any `run.sh`):

```sh
sh app/build.sh "$HOME/a7iii-encoder-mods/run.sh"   # point it at your clone's run.sh
```

That compiles `a7 III Cine.app` with `swiftc` (Xcode Command Line Tools; macOS 14+)
and drops it next to the script — move it to `/Applications` or the Desktop. The app
calls `sudo run.sh <cmd>`, so install the NOPASSWD rule (`/etc/sudoers.d/a7iii-race`
matching your exact `run.sh` path) or it will prompt for a password it can't show.
The older `a7III-Cine.applescript` (opens a Terminal) stays as a fallback.

## Flash persistence

**Permanent — ⚠️ higher risk (writes camera firmware flash).**

Every mod above is RAM-only and reverts on battery pull. To make a mod **permanent**
(survive power cycles, no re-apply), you can bake it into the camera's `av-cam`
firmware partition:

```sh
sudo ./run.sh flash-bundle     # bake the PAL set into /system/av-cam.bin (HD 4:2:2 works; 4K 4:2:2 part is broken — see 4K 4:2:2 status)
sudo ./run.sh flash-uhd422     # 4K 4:2:2 25p — ⚠️ BROKEN, produces corrupt frames, don't flash this
sudo ./run.sh restore4k        # force the 4K record back to stock (clean 4:2:0) in flash
```

> **Reliable flash config today:** HD 4:2:2 10-bit (all PAL rates) + 4K stock. Run
> `flash-bundle` then `restore4k` to leave 4K as clean stock while keeping HD 4:2:2.

Then **power-cycle** the camera; the patched firmware loads at boot and the mod is
live with nothing applied.

**How it's done safely:** the flash already holds the stock `av-cam.bin`, so the
helper only rewrites the handful of changed bytes in place (≈80 bytes for the full
bundle) via `/system/av-cam.bin`. It runs a two-pass guard — it reads every target
first and **writes nothing** unless each one is exactly the stock (or already-patched)
value — then `fsync`s and reads every byte back to verify. FAT structures are
untouched (same size, same offsets).

**⚠️ This writes your camera's firmware flash. Risks:**
- A bad/interrupted write can leave the imaging core unable to boot — **no recording**.
- `av-cam` loads *after* the main Linux + USB + update mode, so those stay alive and
  the camera is **recoverable**, two ways:
  - `sudo ./run.sh flash-bundle-off` (or `flash-uhd422-off`) writes the stock bytes back, or
  - re-run Sony's official firmware updater (`FirmwareData_ILCE7M3V404.dat`), which
    rewrites the partition.
- After flashing, **a battery pull no longer reverts** — use the `-off` command or a
  Sony update.
- Verify the RAM version of a mod records cleanly **before** you flash it — and
  **check actual frames**, not just `ffmpeg` decode-error count (it reads 0 on
  visibly corrupt footage; that blind spot is exactly how the broken 4K 4:2:2 was
  mistaken for working). Extract frames and look.

Verified (frame-checked, 17 Dec): after `flash-bundle` + `restore4k` + cold boot, the
camera records **1080 25/50/100p in real 10-bit 4:2:2 (clean)** and **4K 25p in stock
8-bit 4:2:0 (clean)** straight from flash. 4K 4:2:2 from flash is corrupt — see
[4K 4:2:2 status](#4k-422-status).

## How it works

The camera dlopens a helper `.so` from its RAM disk; the helper patches
`av-cam.bin` in `/dev/mem` at the encoder record fields, reads back every write,
and never touches the flash-persisted bytes. The record map (which byte is
bitrate ×64, CPB shift, GOP N/2N, chroma) is documented in
[FINDINGS.md](FINDINGS.md). The claim race and helper transport are Arcane
Lantern's method.

## Contributing

Mods and fixes welcome. By the GPL-3.0 §7 terms in [NOTICE](NOTICE), a few rules
are non-negotiable:

- **Stay GPL-3.0-only.** This is a derivative of Arcane Lantern's work — it can't
  be relicensed (no MIT/Apache/closed), and neither can your contribution.
- **Keep the attribution.** Don't strip the `Copyright (C) 2026 Arcane Lantern`
  lines, LICENSE, NOTICE, or the credit banner `run.sh` prints. New files carry an
  SPDX header: `SPDX-License-Identifier: GPL-3.0-only`, your copyright line, and
  the Arcane Lantern line if the file builds on their framework.
- **Credit truthfully, promote never.** State what's based on Arcane Lantern's
  work; don't present their parts as your own, and don't use the "Arcane Lantern"
  name to promote anything or in a fork name.
- **Mark your changes** and say they're based on Arcane Lantern's work.

Technical bar:

- **Verify on camera before claiming a mod works.** "Built" ≠ "tested". Put the
  proof (clip, bitrate readout, frame) in the PR; unverified mods go under
  *Documented* in [CHANGELOG.md](CHANGELOG.md), not the working table.
- **Never commit firmware, dumps, `.so`/`.bin`, or anything with a camera serial.**
  The `.gitignore` blocks these — don't override it. Byte offsets are fine (facts).
- **Offsets are firmware-4.04-specific.** A mod for another firmware/body is a new
  table, not an edit to these — say which firmware you verified on.

## Credits

- **[Arcane Lantern](https://github.com/ArcaneLantern)** and contributors
  (incl. slicey64) — jiritsu method, m3og framework, hdcomp0, hd120, the
  hd_6k_native test. This work is based on theirs.
- **[Sony-PMCA-RE](https://github.com/ma1co/Sony-PMCA-RE)** (ma1co) — USB service transport.

Licensed **GPL-3.0-only** with the section-7 terms in [NOTICE](NOTICE).

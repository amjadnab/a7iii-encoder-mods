# Changelog

All notable changes to this project are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com). Every mod listed under **Added**
was verified on camera (ILCE-7M3, firmware 4.04) before shipping.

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

[0.1.0]: https://github.com/amjadnab/a7iii-encoder-mods/releases/tag/v0.1.0

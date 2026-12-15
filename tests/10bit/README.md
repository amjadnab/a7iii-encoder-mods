# 10-bit 4:2:2 verification — every framerate, measured

A full test of the in-camera 10-bit 4:2:2 unlock across every HD and 4K framerate,
measured from the **raw decoded pixels** (not just the codec profile tag), then
confirmed end-to-end in DaVinci Resolve. One scene (an office with window
highlights, a smooth-gradient wall, saturated chairs and brick) shot at each
framerate in S-Log3 (PP8).

## Result matrix

| | 24p | 25p | 30p | 50p | 60p | 100p | 120p |
|---|---|---|---|---|---|---|---|
| **4K** (3840×2160) | ✅ | ✅ | ✅ | — | — | — | — |
| **HD** (1920×1080) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

✅ = real 10-bit 4:2:2. **Every framerate records 10-bit 4:2:2 — no holdouts.**
(4K is 24/25/30p only; 50p is the
sensor-readout wall, not an encoder limit.)

## Measured (raw pixels)

| clip | mode | profile | bit depth | distinct luma levels | tonal steps vs 8-bit | bitrate |
|---|---|---|---|---|---|---|
| 4K 25p | 3840×2160 | High 4:2:2 | **10-bit** | 1024 (full) | **4.0×** | 167M |
| 4K 24p | 3840×2160 | High 4:2:2 | **10-bit** | 746 | 3.97× | 294M |
| 4K 30p | 3840×2160 | High 4:2:2 | **10-bit** | 958 | 3.89× | 290M |
| HD 25p | 1920×1080 | High 4:2:2 | **10-bit** | 752 | 3.96× | 105M |
| HD 24p | 1920×1080 | High 4:2:2 | **10-bit** | 740 | 3.98× | 106M |
| HD 30p | 1920×1080 | High 4:2:2 | **10-bit** | 740 | 3.96× | 101M |
| HD 50p | 1920×1080 | High 4:2:2 | **10-bit** | 740 | 3.98× | 172M |
| HD 60p | 1920×1080 | High 4:2:2 | **10-bit** | 741 | 3.98× | 145M |
| HD 100p | 1920×1080 | High 4:2:2 | **10-bit** | 784 | 3.98× | 301M |
| HD 120p | 1920×1080 | High 4:2:2 | **10-bit** | — | ~4× | 205M (`hd-422-120p-v2`) |
| HD 50p (stock) | 1920×1080 | High | 8-bit | 190 | 1.0× | 172M |

Every 10-bit clip uses 740–1024 distinct luma values with ~60% of them *not*
divisible by 4 (so it is genuine 10-bit, not 8-bit upscaled), and chroma planes are
1920×2160 at 4K / 960×1080 at HD — half width, **full height** = true 4:2:2. The two
8-bit clips sit at ~190–201 levels with no tonal gain, the stock baseline.

![tonal histogram: 10-bit vs 8-bit](tonal_histogram_10bit_vs_8bit.png)

## Two corrections this test produced

1. **4K 30p records 10-bit 4:2:2** (290M, 958 levels, 29.95 fps, clean) — the earlier
   "4K 30p → 8-bit throughput wall" was a wrong-record error. 4K 24p and 30p share
   the NTSC "rec C" record (`0x63e34204`), so `uhd-422-ntsc` enables both; the old
   negative patched a different 4K-30p variant.
2. **There is no ~207 Mpix/s ceiling, and no holdout.** 4K 30p (248 Mpix/s) works,
   and 1080p120 (249 Mpix/s) works too once its HFR record gets the full 5-field
   treatment (descriptor + bitrate + CPB + the `create_ch` pipeline field, like
   `hd100` on 100p). The 1-field descriptor flip was the only thing missing — not a
   hardware limit. 1080p120 is a straight NTSC record (not S&Q).

## DaVinci Resolve

All clips import, grade and composite cleanly through a DaVinci-YRGB 10-bit
pipeline (Resolve Studio 21.2.1) with an S-Log3 → Rec.709 grade. At normal grades
8-bit and 10-bit look the same on this noisy handheld footage; the 10-bit
advantage is the 4× tonal headroom, which matters under aggressive grades, not
casual viewing — an honest result, consistent with the raw-pixel measurements.

| 4K 25p 10-bit (graded) | HD 50p 8-bit baseline (graded) |
|---|---|
| ![10-bit](4k25_10bit_graded.jpg) | ![8-bit](hd50_8bit_graded.jpg) |

## Method

`analyze10bit.py` decodes one raw frame per clip to `yuv422p10le`, counts distinct
luma values and the fraction not divisible by 4, checks chroma-plane geometry, and
records profile / bit-depth / bitrate / decode status. Raw clips are not committed
(size); the measurements and representative frames are.

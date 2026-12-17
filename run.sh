#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# SPDX-FileCopyrightText: 2026 amjadnab
# SPDX-FileCopyrightText: 2026 Arcane Lantern <https://github.com/ArcaneLantern>
#
# a7 III (ILCE-7M3 fw 4.04) encoder-mod launcher. RAM-only; reverts on battery pull.
# Based on Arcane Lantern's a7 III open-gate test kit <https://github.com/ArcaneLantern>.
# Uses Sony-PMCA-RE by ma1co (MIT). See NOTICE.
#
# Service mode needs raw USB (libusb) -> run with sudo.
#   sudo ./run.sh hd-br194       # HD 50M -> 194M (apply 4:2:2 first; see README)
#   sudo ./run.sh jrun helper/libJit_X.so

# ---- Appropriate Legal Notice (GPL-3.0 §7 term 1): keep this banner. ----
echo "a7 III encoder mods  (C) 2026 amjadnab  GPL-3.0-only"
echo "Based on Arcane Lantern's work: https://github.com/ArcaneLantern"
echo "Uses Sony-PMCA-RE (ma1co, MIT).  Memory patching is at your own risk."
echo

RE="$(cd "$(dirname "$0")" && pwd)"
PY="python3"                                   # needs: pip install ziglang (build) + Sony-PMCA-RE
H="$RE/helper"
[ "$(uname)" = "Darwin" ] && export DYLD_LIBRARY_PATH="/opt/homebrew/lib:$DYLD_LIBRARY_PATH"

# macOS holds the camera's USB interface while its volume is mounted; eject Sony disks
# so libusb can claim it (the camera stays on USB). Linux: udev usually leaves it free.
if [ "$(uname)" = "Darwin" ]; then
  for d in $(diskutil list 2>/dev/null | awk '/^\/dev\/disk[0-9]+ /{print $1}'); do
    info=$(diskutil info "$d" 2>/dev/null)
    echo "$info" | grep -q "Protocol:.*USB" || continue
    echo "$info" | grep -q "Removable Media:.*Removable" || continue
    echo "$info" | grep -qiE "Device / Media Name:.*(DSC|MassStorageClass)" || continue
    diskutil eject "$d" >/dev/null 2>&1 && echo "ejected camera disk $d"
  done
fi

# Claim race: the window opens when the camera re-enumerates, so flip power OFF->ON during it.
run_race() { exec env JIT_RACE=1 JIT_RACE_SECS="${JIT_RACE_SECS:-240}" "$PY" -I "$RE/scripts/jiritsu.py" "$@"; }

case "$1" in
  jrun)          shift; run_race "$@" ;;
  hd-br194)      run_race "$H/libJit_hd_br194_apply.so" ;;
  hd-br194-off)  run_race "$H/libJit_hd_br194_putback.so" ;;
  uhd-br150)     run_race "$H/libJit_uhd_br150_apply.so" ;;
  uhd-br150-off) run_race "$H/libJit_uhd_br150_putback.so" ;;
  uhd-br300)     run_race "$H/libJit_uhd_br300_apply.so" ;;
  uhd-br300-off) run_race "$H/libJit_uhd_br300_putback.so" ;;
  uhd-alli)      run_race "$H/libJit_uhd_alli_apply.so" ;;
  uhd-alli-off)  run_race "$H/libJit_uhd_alli_putback.so" ;;
  uhd-alli-300)  run_race "$H/libJit_uhd_br300_apply.so" "$H/libJit_uhd_alli_apply.so" ;;
  uhd-alli-300-off)run_race "$H/libJit_uhd_alli_putback.so" "$H/libJit_uhd_br300_putback.so" ;;
  hd-alli)       run_race "$H/libJit_hd_alli_apply.so" ;;
  hd-alli-off)   run_race "$H/libJit_hd_alli_putback.so" ;;
  hd-alli-194)   run_race "$H/libJit_hd_br194_apply.so" "$H/libJit_hd_alli_apply.so" ;;
  hd-alli-194-off)run_race "$H/libJit_hd_alli_putback.so" "$H/libJit_hd_br194_putback.so" ;;
  hd-gop6)       run_race "$H/libJit_hd_gop6_apply.so" ;;
  hd-gop6-off)   run_race "$H/libJit_hd_gop6_putback.so" ;;
  hfr-sgop-pal)      run_race "$H/libJit_hfr_sgop_pal_apply.so" ;;
  hfr-sgop-pal-off)  run_race "$H/libJit_hfr_sgop_pal_putback.so" ;;
  hd100-300m)    run_race "$H/libJit_hd100_300m_apply.so" ;;
  hd100-300m-off)run_race "$H/libJit_hd100_300m_putback.so" ;;
  hd50)          run_race "$H/libJit_hd50_apply.so" ;;
  hd50-off)      run_race "$H/libJit_hd50_putback.so" ;;
  hd100)         run_race "$H/libJit_hd100_apply.so" ;;
  hd100-off)     run_race "$H/libJit_hd100_putback.so" ;;
  hd-422-pal)       run_race "$H/libJit_hd_422_pal_apply.so" ;;
  hd-422-60p)       run_race "$H/libJit_hd_422_60p_apply.so" ;;
  hd-422-50p)       run_race "$H/libJit_hd_422_50p_apply.so" ;;
  hd-422-50p-off)       run_race "$H/libJit_hd_422_50p_putback.so" ;;
  hd-422-60p-off)       run_race "$H/libJit_hd_422_60p_putback.so" ;;
  hd-422-30p)       run_race "$H/libJit_hd_422_30p_apply.so" ;;
  hd-422-30p-off)       run_race "$H/libJit_hd_422_30p_putback.so" ;;
  hd-422-pal-off)       run_race "$H/libJit_hd_422_pal_putback.so" ;;
  uhd-422)       run_race "$H/libJit_uhd_422_apply.so" ;;
  uhd-422-400m)       run_race "$H/libJit_uhd_422_400m_apply.so" ;;
  uhd-422-500m)       run_race "$H/libJit_uhd_422_500m_apply.so" ;;
  flash-4k500)        run_race "$H/libJit_flash_4k500_apply.so" ;;
  flash-4k500-ntsc)     run_race "$H/libJit_flash_4k500_ntsc_apply.so" ;;
  flash-4k500-ntsc-off) run_race "$H/libJit_flash_4k500_ntsc_putback.so" ;;
  flash-4k500-off)    run_race "$H/libJit_flash_4k500_putback.so" ;;
  uhd-422-500m-off)   run_race "$H/libJit_uhd_422_500m_putback.so" ;;
  uhd-422-200m)       run_race "$H/libJit_uhd_422_200m_apply.so" ;;
  uhd-422-off)   run_race "$H/libJit_uhd_422_putback.so" ;;
  uhd-422-ntsc)      run_race "$H/libJit_uhd_422_ntsc_apply.so" ;;
  uhd-422-ntsc-off)  run_race "$H/libJit_uhd_422_ntsc_putback.so" ;;
  hd-422-ntsc)       run_race "$H/libJit_hd_422_ntsc_apply.so" ;;
  hd-422-ntsc-off)   run_race "$H/libJit_hd_422_ntsc_putback.so" ;;
  # One-click PAL bundle: 4K 4:2:2 10-bit (25p, Long-GOP) + HD 4:2:2 10-bit (25p)
  # + HD 194M (24-60p) + 100p 300M + short GOP. Long-GOP uhd_422 (not all-intra)
  # for stability — see FINDINGS "4K 4:2:2 encoder stability".
  trip)    run_race "$H/libJit_hd_422_pal_apply.so" "$H/libJit_hd50_apply.so" "$H/libJit_hd100_300m_apply.so" "$H/libJit_hd_br194_apply.so" "$H/libJit_hd_gop6_apply.so" ;;
  flash-trip) run_race "$H/libJit_flash_bundle_apply.so" "$H/libJit_flash_restore4k.so" ;;
  all)     run_race "$H/libJit_hd_422_pal_apply.so" "$H/libJit_hd50_apply.so" "$H/libJit_hd_br194_apply.so" "$H/libJit_hd_gop6_apply.so" "$H/libJit_hd100_300m_apply.so" "$H/libJit_uhd_422_apply.so" ;;
  all-off) run_race "$H/libJit_uhd_422_putback.so" "$H/libJit_hd_gop6_putback.so" "$H/libJit_hd_br194_putback.so" "$H/libJit_hd50_putback.so" "$H/libJit_hd100_300m_putback.so" "$H/libJit_hd_422_pal_putback.so" ;;
  # --- PERSISTENT flash (survives battery pull). BRICK RISK. See README "Flash". ---
  flash-uhd422)     run_race "$H/libJit_flash_uhd422_apply.so" ;;
  restore4k)          run_race "$H/libJit_flash_restore4k.so" ;;
  flash-uhd422-off) run_race "$H/libJit_flash_uhd422_putback.so" ;;
  flash-bundle)     run_race "$H/libJit_flash_bundle_apply.so" ;;
  hd-422-120p-v2)     run_race "$H/libJit_hd_422_120p_v2_apply.so" ;;
  hd-422-120p-v2-off) run_race "$H/libJit_hd_422_120p_v2_putback.so" ;;
  flash-ntsc)         run_race "$H/libJit_flash_ntsc_apply.so" ;;
  flash-ntsc-off)     run_race "$H/libJit_flash_ntsc_putback.so" ;;
  flash-120p)         run_race "$H/libJit_flash_120p_apply.so" ;;
  flash-all)          run_race "$H/libJit_flash_all_apply.so" ;;
  flash-all-off)      run_race "$H/libJit_flash_all_putback.so" ;;
  flash-120p-off)     run_race "$H/libJit_flash_120p_putback.so" ;;
  flash-bundle-off) run_race "$H/libJit_flash_bundle_putback.so" ;;

  *) echo "usage: sudo $0 {all|flash-bundle|flash-uhd422|hd-br194|uhd-br150|uhd-br300|uhd-422|uhd-422-200m|uhd-422-400m|uhd-422-ntsc|hd-422-pal|hd-422-ntsc|hd-422-30p|hd-422-50p|hd-422-60p|uhd-alli|uhd-alli-300|hd-gop6|hfr-sgop-pal|hd-alli|hd-alli-194|hd100-300m|hd50|hd100}[-off] | jrun <helper.so>"
     echo "4:2:2 enable (hdcomp0) and 120p (hd120) come from Arcane Lantern's kit; see README."
     exit 2 ;;
esac

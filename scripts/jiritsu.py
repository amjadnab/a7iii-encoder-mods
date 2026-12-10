#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# SPDX-FileCopyrightText: 2026 amjadnab
# SPDX-FileCopyrightText: 2026 Arcane Lantern <https://github.com/ArcaneLantern>
# Based on Arcane Lantern's a7 III open-gate test kit (jiritsu claim-race + helper session).
# Uses Sony-PMCA-RE by ma1co (MIT). See NOTICE.
# My own Jiritsu transport for the a7 III (ILCE-7M3 4.04).
# Mounts the service work area, writes a helper .so to /tmp/jiritsu/libJit.so
# (the camera dlopens it once), reads the helper's result file, then deletes
# the library and result and unmounts. RAM-only; a battery pull reverts anything
# a WRITE helper did. This default run carries the READ-ONLY memread helper.
#   sudo ./run.sh jrun                       # default: libJit_memread.so
#   sudo ./run.sh jrun helper/libJit_X.so
import sys, os, struct, time, subprocess, re as _re
RE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # repo root
sys.path.insert(0, RE + '/tools/Sony-PMCA-RE')
os.environ.setdefault('DYLD_LIBRARY_PATH', '/opt/homebrew/lib')
import pmca.commands.usb as _pmcausb
from pmca.commands.usb import senserShellCommand

# --- macOS claim-race workaround -------------------------------------------
# On macOS, `diskutil unmountDisk` unmounts the filesystem but leaves Apple's
# IOUSBMassStorageDriver bound to the USB interface, so libusb_claim_interface
# keeps returning "Other error" (the driver never let go -- retrying is futile).
# `diskutil eject` makes the storage driver fully detach from the disk, freeing
# the interface while the camera stays enumerated on USB. We target the a7 III
# body: USB + Removable with media name "DSC"/"MassStorageClass" (never the
# Fixed Extreme Pro SSD, never a generic card reader). Returns ejected nodes.
def _eject_camera_disks():
    ejected = []
    try:
        out = subprocess.run(['diskutil', 'list'], capture_output=True, text=True).stdout
    except Exception:
        return ejected
    for node in _re.findall(r'^(/dev/disk\d+) ', out, _re.M):
        try:
            info = subprocess.run(['diskutil', 'info', node],
                                  capture_output=True, text=True).stdout
        except Exception:
            continue
        if 'Protocol:' not in info or 'USB' not in info:
            continue
        if not _re.search(r'Removable Media:.*Removable', info):
            continue
        if not _re.search(r'Device / Media Name:.*(DSC|MassStorageClass)', info, _re.I):
            continue
        subprocess.run(['diskutil', 'eject', node], capture_output=True, text=True)
        ejected.append(node)
    return ejected

_orig_getDevice = _pmcausb.getDevice
def _getDevice_retry(driver, _tries=3):
    # RACE mode: Apple's IOUSBMassStorageDriver owns interface 0 once bound, and
    # macOS won't let libusb take it ("out of resources" / "Other error"). The
    # only Mac route is to claim in the brief window right after the camera
    # re-enumerates, before the driver binds. Hammer getDevice with no delay for
    # JIT_RACE_SECS while the user flips the camera power OFF->ON repeatedly;
    # one attempt lands in the window.
    if os.environ.get('JIT_RACE'):
        secs = int(os.environ.get('JIT_RACE_SECS', '120'))
        deadline = time.time() + secs
        print('RACING for %ds: flip the camera POWER SWITCH off->on every ~2s now.' % secs)
        print('(each power cycle re-enumerates USB; a claim can win the window)')
        n = 0
        last = None
        while time.time() < deadline:
            n += 1
            try:
                dev = _orig_getDevice(driver)
                if dev is not None:
                    print('\nCLAIMED after %d attempts — switching to service mode...' % n)
                    return dev
            except Exception as e:
                last = e
            if n % 50 == 0:
                print('  ...%d attempts, %ds left' % (n, int(deadline - time.time())))
            time.sleep(0.02)
        print('\nRACE timed out after %d attempts.' % n)
        raise last if last else RuntimeError('race timed out, no device')
    last = None
    for i in range(_tries):
        try:
            return _orig_getDevice(driver)
        except Exception as e:          # USBError / GenericUsbException on claim
            last = e
            print('  claim attempt %d/%d failed (%s); ejecting storage + retrying'
                  % (i + 1, _tries, type(e).__name__))
            _eject_camera_disks()
            time.sleep(1.0)             # let the storage driver fully detach
    raise last
_pmcausb.getDevice = _getDevice_retry
# ---------------------------------------------------------------------------

CAT = 0x1001
MOUNT, SET_FILE_PATH, SET_FILE2, GET_FILE2, FILE_DELETE2 = 0x4002, 0x400F, 0x4010, 0x4011, 0x4012
MOUNT_WORK, UNMOUNT_WORK = b'\x00\x00', b'\x00\x01'
LIB_PATH = b'/tmp/jiritsu/libJit.so'
RESULT_PATHS = (b'../../tmp_network/m3og_result.txt', b'm3og_result.txt')
ST_OK, ST_NO_FILE = 0x00000000, 0x10000006
STATUS = {0: 'ok', 0x10000000: 'load-failed', 0x10000004: 'unmounted',
          0x10000006: 'no-file', 0x10000011: 'busy'}

def cmd(cam, code, payload=b''):
    a = cam._sendAdjustControlPacket(CAT, code, payload)
    if len(a) < 4:
        return None, b''
    return struct.unpack_from('<I', a)[0], a[4:]

def st(s):
    return STATUS.get(s, hex(s) if s is not None else 'none')

def select(cam, path):
    s, _ = cmd(cam, SET_FILE_PATH, b'\x00' + path)
    if s not in (None, ST_OK):
        raise RuntimeError('select %s -> %s' % (path.decode(), st(s)))

def read_file(cam, path):
    select(cam, path)
    s, d = cmd(cam, GET_FILE2, b'\x00\xff\x00')
    if s == ST_OK:
        return True, d
    if s == ST_NO_FILE:
        return False, b''
    raise RuntimeError('read %s -> %s' % (path.decode(), st(s)))

def delete_file(cam, path):
    try:
        select(cam, path)
        cmd(cam, FILE_DELETE2, b'\x00\xff')
        return read_file(cam, path)[0] is False
    except Exception:
        return False

def run_helper(cam, so_bytes, log=print):
    """Full Jiritsu session. Returns the helper's result text (or raises)."""
    cam.readHasp()
    log('MOUNT work area ...')
    cmd(cam, MOUNT, MOUNT_WORK)
    try:
        # clear any stale library / result from an interrupted run
        if read_file(cam, LIB_PATH)[0]:
            log('  stale libJit.so present -> deleting'); delete_file(cam, LIB_PATH)
        for p in RESULT_PATHS:
            if read_file(cam, p)[0]:
                log('  stale result %s -> deleting' % p.decode()); delete_file(cam, p)
        # send + load
        select(cam, LIB_PATH)
        log('  sending helper (%d bytes); camera writes + dlopens it' % len(so_bytes))
        s, _ = cmd(cam, SET_FILE2, b'\x00\xff\x00' + so_bytes)
        log('  SET_FILE2 status: %s' % st(s))
        gone = delete_file(cam, LIB_PATH)
        log('  library deleted: %s' % gone)
        # read result
        result = None
        for p in RESULT_PATHS:
            there, data = read_file(cam, p)
            if there:
                result = data
                delete_file(cam, p)
                break
        if result is None:
            raise RuntimeError('no result file (SET_FILE2 status %s)' % st(s))
        return result
    finally:
        log('UNMOUNT work area ...')
        cmd(cam, MOUNT, UNMOUNT_WORK)

def work_factory(so_paths):
    # Several helpers run back to back in ONE service session (one claim/race).
    # Each is a full mount/push/run/read cycle; a failure is reported and the
    # rest still run, since each helper guards its own sites.
    def work(cam):
        import hashlib
        failed = []
        for so_path in so_paths:
            so = open(so_path, 'rb').read()
            print('helper: %s (%d bytes, sha256 %s)' % (
                os.path.basename(so_path), len(so), hashlib.sha256(so).hexdigest()[:16]))
            try:
                out = run_helper(cam, so)
            except Exception as e:
                print('  FAILED: %s' % e); failed.append(os.path.basename(so_path)); continue
            print('----- helper result -----')
            print(out.decode('latin1', 'replace').rstrip())
            print('-------------------------')
        if len(so_paths) > 1:
            print('ALL DONE: %d helpers, %d failed %s' % (len(so_paths), len(failed), failed or ''))
    return work

if __name__ == '__main__':
    rels = sys.argv[1:] or ['helper/libJit_memread.so']
    so_paths = [r if os.path.isabs(r) else os.path.join(RE, r) for r in rels]
    for p in so_paths:
        if not os.path.isfile(p):
            print('helper not found:', p); sys.exit(2)
    print('Jiritsu run with', ', '.join(so_paths))
    senserShellCommand(complete=work_factory(so_paths))

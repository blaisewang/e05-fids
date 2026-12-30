#!/usr/bin/env python3
"""Offline only: wrap one release build into the 16 MiB container the rescue assistant flashes.

Without options the image is built on a backup of the badge at hand, for trying a build.
With --release VERSION it becomes an update package for any E05 that has R2: the rescue
area and the header come from the published Lighthouse package and everything after the
application is 0xFF, which the assistant replaces with the target badge's own data. No
byte of a local backup goes into it. The backups only serve to rehearse the update.
The Lighthouse package is not in the published DevKit, everything else is."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
REFERENCE = Path(os.environ.get('E05_REFERENCE', HERE.parent.parent / 'e05-rescue-assistant'))
OPERATIONS = Path.home() / 'Library/Application Support/E05 Rescue Assistant/operations'
LIGHTHOUSE = REFERENCE / 'releases/lighthouse-i0.3/E05-Lighthouse-I0.3-R2-AppOnly.bin'
# e05-safe-flash of assistant 1.2.5, which leaves a copy next to every backup.
HELPER_SHA = '223242f56607fc575c87cd4fc661ac97a0e260527944732990761721c64e2012'
sys.dont_write_bytecode = True
sys.path.insert(0, str(REFERENCE / 'firmware'))
from package import verified_app  # noqa: E402
from package_application import BOOT_SHA, DATA, N, SIZE, START, build, crc, crypt, plan, sha  # noqa: E402


def r2(path):
    with path.open('rb') as f:
        return path.stat().st_size == SIZE and sha(f.read(START)) == BOOT_SHA


def newest(name, good):
    for run in sorted(OPERATIONS.glob('*'), reverse=True):
        if (run / name).is_file() and good(run / name):
            return run / name
    raise SystemExit(f'no usable {name} under {OPERATIONS}')


def unit_value(image):
    blob = image[0x1200:0x1222]
    if crc(blob[:32]) != int.from_bytes(blob[32:34], 'little'):
        raise SystemExit('the boot area of the backup is damaged')
    total = sum(blob[:16]) & 255
    limit = 0xaa if total >= 0xe0 else 0x55 if total <= 0x10 else total
    return sum(1 << i for i in range(16) if (blob[16 + i] ^ blob[15 - i]) < limit)


def merge(before, package):
    """What the assistant leaves on a badge: only the application area is taken from the package."""
    if unit_value(before) != unit_value(package):
        raise SystemExit('the scramble value differs, the assistant would refuse this badge')
    return before[:START] + package[START:DATA + N] + before[DATA + N:]


def flash(disk, target):
    disk = bytearray(disk)
    sectors = plan(bytes(disk), target)
    for at in sectors:
        disk[at:at + 4096] = target[at:at + 4096]
    return bytes(disk), len(sectors)


def rehearse(package):
    """Update, repeat and roll back on every distinct R2 backup on this Mac."""
    seen = set()
    for path in sorted(OPERATIONS.glob('*/*.bin')):
        if path.name not in ('before.bin', 'after.bin') or not r2(path):
            continue
        before = path.read_bytes()
        if sha(before) in seen:
            continue
        seen.add(sha(before))
        updated, count = flash(before, merge(before, package))
        again, repeated = flash(updated, merge(updated, package))
        restored, _ = flash(updated, before)
        if updated[:START] != before[:START] or updated[DATA + N:] != before[DATA + N:] or repeated or again != updated or restored != before:
            raise SystemExit(f'rehearsal failed on {path}')
        print(f'rehearsed on {path.parent.name}/{path.name}: {count} sectors, repeat 0, rollback exact')
    if not seen:
        raise SystemExit('no R2 backup to rehearse the update on')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path, help='FIDS_RUN printed by build.sh')
    parser.add_argument('--reference', type=Path, help='16 MiB backup with R2, default: the newest one')
    parser.add_argument('--release', metavar='VERSION', help='make the update package for every R2 badge')
    args = parser.parse_args()
    if args.release and not LIGHTHOUSE.is_file():
        raise SystemExit('--release needs the Lighthouse package, leave it out to build for the badge at hand')
    helper = newest('resources/e05-safe-flash', lambda p: sha(p.read_bytes()) == HELPER_SHA)
    if args.release:
        reference = LIGHTHOUSE
        if (reference.parent / 'SHA256SUMS').read_text().split()[0] != sha(reference.read_bytes()):
            raise SystemExit('the published Lighthouse package is damaged')
    else:
        reference = args.reference or newest('before.bin', r2)
    if not r2(reference):
        raise SystemExit('the backup must be 16 MiB and start with the R2 rescue area')
    base = reference.read_bytes()
    out = HERE.parent / f'releases/v{args.release}' if args.release else HERE / 'out'
    out.mkdir(mode=0o755 if args.release else 0o700, parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as temp:
        app = verified_app(args.run.resolve(), Path(temp))
        image, sectors = build(base, app, unit_value(base))
        digest = sha(image)
        candidate = Path(temp) / (f'E05-FIDS-{args.release}-R2-AppOnly.bin' if args.release else f'E05-FIDS-{digest[:12]}-R2.bin')
        candidate.write_bytes(image)
        check = subprocess.run([helper, '--validate-image', candidate, digest, 'E05-R2-APP-ONLY'], capture_output=True, text=True,
                               env={'PATH': '/usr/bin:/bin', 'HOME': temp, 'E05_RESOURCE_DIR': str(helper.parent)})
        if check.returncode or 'IMAGE_PREFLIGHT_PASSED' not in check.stdout:
            raise SystemExit(f'the assistant refused the image: {check.stdout.strip()}')
        if args.release:
            if image[DATA + N:].strip(b'\xff') or crypt(image, unit_value(image))[DATA:DATA + len(app)] != app:
                raise SystemExit('unexpected content in the package')
            if f'E05-FIDS {args.release} charges to '.encode() not in app:
                raise SystemExit('this build is another version or has no charging')
            if Path.home().name.encode() in app:
                raise SystemExit('the application contains the local user name')
            rehearse(image)
            candidate.chmod(0o644)
            (out / 'SHA256SUMS').write_text(f'{digest}  {candidate.name}\n')
        final = out / candidate.name
        candidate.replace(final)
    assert image[:START] == base[:START] and image[DATA + N:] == base[DATA + N:]
    print(f'base    {reference}\nimage   {final}\nsha256  {digest}\napp     {len(app)} bytes, {len(sectors)} sectors differ\npreflight passed, nothing was written to the badge')


if __name__ == '__main__':
    os.umask(0o077)
    main()

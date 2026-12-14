#!/usr/bin/env python3
"""hfsread.py NAME... : files of that name off HakiOS's /var (HFS+/HFSX in darwin's data area), read-only from Android
root over adb (dd of /dev/block/sda). Writes each found file to ./hfs-<fileID>-<NAME>."""
import struct
import subprocess
import sys

DATA_LBA = 27001344          # darwin's block 4194304, in 4 KiB blocks of LUN 0


def rd(lba, count):
    cmd = ['adb', 'exec-out', "su -c 'dd if=/dev/block/sda bs=4096 skip=%d count=%d 2>/dev/null'" % (lba, count)]
    out = subprocess.run(cmd, capture_output=True, check=True).stdout
    if len(out) != count * 4096:
        sys.exit('hfsread: short read at %d (%d bytes)' % (lba, len(out)))
    return out


vh = rd(DATA_LBA, 1)[1024:1536]
sig = vh[:2]
bs, total = struct.unpack('>II', vh[0x28:0x30])
print('hfsread: %r, block size %d, %d blocks, attributes %#x' % (sig, bs, total, struct.unpack('>I', vh[4:8])[0]))
assert sig in (b'H+', b'HX') and bs == 4096


def fork_bytes(fork):
    size = struct.unpack('>Q', fork[:8])[0]
    data = b''
    for i in range(8):
        start, count = struct.unpack('>II', fork[16 + 8 * i:24 + 8 * i])
        if count == 0:
            break
        data += rd(DATA_LBA + start, count)
    if len(data) < size:
        print('hfsread: only %d of %d bytes in the first 8 extents' % (len(data), size))
    return data[:size]


cat = fork_bytes(vh[0x110:0x160])
node_size = struct.unpack('>H', cat[14 + 18:14 + 20])[0]
first_leaf = struct.unpack('>I', cat[14 + 10:14 + 14])[0]
print('hfsread: catalog %d bytes, nodes of %d, first leaf %d' % (len(cat), node_size, first_leaf))
want = set(sys.argv[1:])
node, seen = first_leaf, 0
while node:
    n = cat[node * node_size:(node + 1) * node_size]
    flink, _, kind, _, nrec = struct.unpack('>IIbBH', n[:12])
    offs = [struct.unpack('>H', n[node_size - 2 * (i + 1):node_size - 2 * i])[0] for i in range(nrec)]
    for o in offs:
        klen, parent, nlen = struct.unpack('>HIH', n[o:o + 8])
        name = n[o + 8:o + 8 + 2 * nlen].decode('utf-16-be', 'replace')
        r = o + 2 + klen
        rtype = struct.unpack('>h', n[r:r + 2])[0]
        seen += 1
        if rtype == 2 and (name in want or any(w.endswith('*') and name.startswith(w[:-1]) for w in want)):
            fid = struct.unpack('>I', n[r + 8:r + 12])[0]
            mod = struct.unpack('>I', n[r + 16:r + 20])[0]
            data = fork_bytes(n[r + 88:r + 168])
            out = 'hfs-%d-%s' % (fid, name)
            open(out, 'wb').write(data)
            print('hfsread: %s (parent %d, file %d, modified %d): %d bytes -> %s' % (name, parent, fid, mod, len(data), out))
    node = flink
print('hfsread: %d catalog records' % seen)

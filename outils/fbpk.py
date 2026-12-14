"""List an FBPK v2 bootloader pack's entries; dump one entry's bytes (read only)."""
import struct
import sys
import zlib

data = open(sys.argv[1], 'rb').read()
magic, ver, hsize, esize = struct.unpack_from('<4sIII', data, 0)
assert magic == b'FBPK' and ver == 2, (magic, ver)
count = struct.unpack_from('<I', data, 0x68)[0]
entries = []
for i in range(count):
    o = hsize + i * esize
    typ = struct.unpack_from('<I', data, o)[0]
    name = data[o + 4:o + 80].split(b'\0')[0].decode()
    off, size, slotted, crc = struct.unpack_from('<QQII', data, o + 80)
    entries.append((name, typ, off, size, slotted, crc))
    ok = (zlib.crc32(data[off:off + size]) & 0xffffffff) == crc
    print(f'{i:2} {name:20} type {typ} off {off:#x} size {size} slotted {slotted} crc {"ok" if ok else "BAD"}')
if len(sys.argv) > 3:
    for name, typ, off, size, slotted, crc in entries:
        if name == sys.argv[2]:
            open(sys.argv[3], 'wb').write(data[off:off + size])
            print('wrote', sys.argv[3], size)

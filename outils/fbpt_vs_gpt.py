"""Compare Google's FBPT (a bootloader pack's partition:N, what `fastboot flash bootloader` lays a LUN out from)
with a LUN's GPT as backed up off the phone (its first 8 blocks of 4096 bytes). Read only.

usage: fbpt_vs_gpt.py FBPT.bin GPT-HEAD.bin [BLOCK]
"""
import struct
import sys
import uuid

fbpt = open(sys.argv[1], 'rb').read()
head = open(sys.argv[2], 'rb').read()
BS = int(sys.argv[3]) if len(sys.argv) > 3 else 4096

assert fbpt[:4] == b'FBPT', fbpt[:4]
count = struct.unpack_from('<I', fbpt, 0x10)[0]
ES = 0x88
assert 0x40 + count * ES == len(fbpt), (count, len(fbpt))


def cstr(b):
    return b.split(b'\0')[0].decode()


fb = []
for i in range(count):
    e = fbpt[0x40 + i * ES:0x40 + (i + 1) * ES]
    size, flags = struct.unpack_from('<QI', e, 0)
    fb.append({'name': cstr(e[0x0c:0x30]), 'type': cstr(e[0x30:0x55]).lower(), 'guid': cstr(e[0x55:0x7a]).lower(),
               'size': size, 'flags': flags, 'fs': cstr(e[0x7a:0x88])})

h = head[BS:2 * BS]
assert h[:8] == b'EFI PART'
lba, n, es = struct.unpack_from('<QII', h, 72)
first_usable, last_usable = struct.unpack_from('<QQ', h, 40)
gpt = []
for i in range(n):
    e = head[lba * BS + i * es:lba * BS + (i + 1) * es]
    t = uuid.UUID(bytes_le=e[:16])
    if t.int == 0:
        continue
    first, last = struct.unpack_from('<QQ', e, 32)
    gpt.append({'name': e[56:128].decode('utf-16le').split('\0')[0], 'type': str(t),
                'guid': str(uuid.UUID(bytes_le=e[16:32])), 'first': first, 'last': last,
                'size': (last - first + 1) * BS})

print(f'FBPT: {count} entries; GPT: {len(gpt)} used of {n}, usable LBA {first_usable}..{last_usable}')
bad = 0
for i in range(max(len(fb), len(gpt))):
    f = fb[i] if i < len(fb) else None
    g = gpt[i] if i < len(gpt) else None
    if not f or not g:
        print(f'{i + 1:2} MISSING fbpt={f and f["name"]} gpt={g and g["name"]}')
        bad += 1
        continue
    notes = []
    if f['name'] != g['name']:
        notes.append('name')
    if f['type'] != g['type']:
        notes.append('type')
    if f['guid'] != g['guid']:
        notes.append('unique guid')
    # sizes: FBPT bytes, rounded up to whole blocks on the unit; 0 = fills the rest of the unit
    if f['size'] == 0:
        size_note = f'fills the unit (GPT {g["size"]} bytes, ends at {g["last"]})'
        if g['last'] != last_usable:
            notes.append('does not end at the last usable block')
    else:
        want = -(-f['size'] // BS) * BS
        size_note = f'{f["size"]} bytes'
        if want != g['size']:
            notes.append(f'size (fbpt {want} gpt {g["size"]})')
    print(f'{i + 1:2} {f["name"]:22} {"SAME" if not notes else "DIFF: " + ", ".join(notes)}   {size_note}  flags {f["flags"]:#x}')
    bad += bool(notes)
print('RESULT:', 'every entry the same' if not bad else f'{bad} entries differ')

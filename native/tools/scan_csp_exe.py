"""Find the native helper's functions in a game exe file, offline and read-only, and print a build table entry.

    python -I native/tools/scan_csp_exe.py <path to ff7rebirth_.exe> <label>

It finds, with every call and rip displacement left open: the exec thunk of EndChapterSelectMenu:OnChapterListPressedItem
(through its name/exec pair), the press it calls, the menu's key handler (unique by its code; the exe has no RTTI) and
the one vtable entry pointing at it (slot 118), and from the handler's own calls FKeyEvent::GetKey, FReply::Handled and
the Virtual_Back global. It prints the addresses and the exact bytes for main.cpp's Builds table. It writes nothing.
The image is laid out as the loader would, at the preferred base, without relocations (Simulator Stages'
tools/scan_game_exe.py, whose Image class is copied below).
"""
import hashlib
import json
import struct
import sys

IMAGE_BASE = 0x140000000

class Image:
    def __init__(self, data):
        pe = struct.unpack_from("<I", data, 0x3C)[0]
        assert data[pe:pe + 4] == b"PE\0\0", "not a PE file"
        sections = struct.unpack_from("<H", data, pe + 6)[0]
        optional = pe + 24
        optional_size = struct.unpack_from("<H", data, pe + 20)[0]
        self.base = struct.unpack_from("<Q", data, optional + 24)[0]
        size = struct.unpack_from("<I", data, optional + 56)[0]
        self.pdata = struct.unpack_from("<II", data, optional + 112 + 3 * 8)   # IMAGE_DIRECTORY_ENTRY_EXCEPTION
        self.mem = bytearray(size)
        self.sections = []
        at = optional + optional_size
        for i in range(sections):
            name = data[at:at + 8].rstrip(b"\0").decode("ascii", "replace")
            vsize, rva, raw_size, raw_at = struct.unpack_from("<IIII", data, at + 8)
            flags = struct.unpack_from("<I", data, at + 36)[0]
            n = min(raw_size, vsize)
            self.mem[rva:rva + n] = data[raw_at:raw_at + n]
            self.sections.append((name, rva, vsize, flags))
            at += 40
        self.text = next((rva, vsize) for name, rva, vsize, _ in self.sections if name == ".text")

    @staticmethod
    def parse(pattern):
        return [None if t.startswith("?") else int(t, 16) for t in pattern.split()]

    def all_in(self, pattern, start, size):
        want = self.parse(pattern)
        fixed = max((i for i, b in enumerate(want) if b is not None), key=lambda i: 0)
        head = bytes(want[:next((i for i, b in enumerate(want) if b is None), len(want))])
        out, mem, end = [], self.mem, start + size - len(want)
        i = mem.find(head, start, start + size)
        while 0 <= i <= end:
            if all(b is None or mem[i + k] == b for k, b in enumerate(want)):
                out.append(i)
            i = mem.find(head, i + 1, start + size)
        return out

    def unique_in_text(self, pattern):
        hits = self.all_in(pattern, *self.text)
        return (hits[0] if len(hits) == 1 else 0), len(hits)

    def unique_in_code(self, pattern):  # Custom Training searches every executable section
        hits = []
        for name, rva, vsize, flags in self.sections:
            if flags & 0x20000000:
                hits += self.all_in(pattern, rva, vsize)
        return (hits[0] if len(hits) == 1 else 0), len(hits)

    def function_of(self, rva):
        at, size = self.pdata
        low, high = 0, size // 12
        while low < high:
            mid = (low + high) // 2
            if struct.unpack_from("<I", self.mem, at + mid * 12)[0] <= rva:
                low = mid + 1
            else:
                high = mid
        if not low:
            return 0
        begin, end = struct.unpack_from("<II", self.mem, at + (low - 1) * 12)[:2]
        return begin if begin <= rva < end else 0

    def rip(self, rva, disp_at, length):
        return rva + length + struct.unpack_from("<i", self.mem, rva + disp_at)[0]

    def reads_loader_slot(self, fn, want):
        m = self.mem
        return m[fn + 0xAC] == 0x8B and m[fn + 0xAD] == 0x0D and self.rip(fn + 0xAC, 2, 6) == want

    def qwords_equal(self, value):
        needle, out = struct.pack("<Q", value), []
        for name, rva, vsize, flags in self.sections:
            if flags & 0x40000000:   # readable
                i = self.mem.find(needle, rva, rva + vsize)
                while i >= 0:
                    out.append(i)
                    i = self.mem.find(needle, i + 1, rva + vsize)
        return out

    def matches(self, va, pattern):
        rva = va - IMAGE_BASE
        return all(b is None or self.mem[rva + k] == b for k, b in enumerate(self.parse(pattern)))


THUNK_HEAD = "48 89 5C 24 08 48 89 74 24 10 57 B8 30 00 00 00"
THUNK_TAIL = "48 39 7B 20 48 8B CE 8B 54 24 20 40 0F 95 C7 48 01 7B 20 E8 ?? ?? ?? ??"
PRESS = "B8 28 00 00 00 E8 ?? ?? ?? ?? 48 2B E0 80 B9 C8 03 00 00 02 74 05 E8 ?? ?? ?? ?? 48 83 C4 28 C3"
KEYDOWN = ("48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 48 89 78 20 41 56 B8 60 00 00 00 E8 ?? ?? ?? ?? 48 2B E0 48 8B F2 "
    "48 8B F9 48 8D 54 24 48 49 8B C9 4D 8B F1 33 DB E8 ?? ?? ?? ?? 4C 8B 05 ?? ?? ?? ?? 4C 39 00 75 09 40 B5 01 41 "
    "38 59 0A 74 03 40 8A EB 48 8D 4C 24 48 E8 ?? ?? ?? ?? 40 84 ED 74 7B 80 BF C8 03 00 00 01 0F 85 85 00 00 00 48 "
    "8D 8F E8 03 00 00 E8 ?? ?? ?? ?? 48 8B 15 ?? ?? ?? ?? 48 8B CF E8 ?? ?? ?? ?? 48 8B CF 48 85 C0 74 32 C5 FA 10 "
    "05 ?? ?? ?? ?? C5 FA 11 44 24 30 C5 FA 11 44 24 28 41 B9 01 00 00 00 C7 44 24 20 01 00 00 00 C5 E8 57 D2 48 8B "
    "D0 E8 ?? ?? ?? ?? B3 02 EB 09 48 8B 07 FF 90 98 02 00 00 48 8B CE 88 9F C8 03 00 00 E8 ?? ?? ?? ?? EB 1F 48 8D "
    "54 24 48 49 8B CE E8 ?? ?? ?? ?? 48 8D 4C 24 48 E8 ?? ?? ?? ?? 48 8B CE E8 ?? ?? ?? ?? 4C 8D 5C 24 60 48 8B C6 "
    "49 8B 5B 10 49 8B 6B 18 49 8B 73 20 49 8B 7B 28 49 8B E3 41 5E C3")
GETKEY = "48 8B 41 18 48 89 02 48 8B 41 20 48 89 42 08 48 8B 41 28 48 89 42 10 48 85 C0 74 03 FF 40 08 48 8B C2 C3"
HANDLED = ("33 C0 C6 01 01 48 89 41 08 48 89 41 10 88 41 20 48 89 41 28 48 89 41 30 48 89 41 38 48 89 41 40 48 89 41 48 48 "
    "89 41 50 48 89 41 58 48 89 41 60 48 89 41 68 48 89 41 70 48 89 41 78 48 89 81 80 00 00 00 48 89 81 88 00 00 00 "
    "48 89 81 90 00 00 00 48 89 81 98 00 00 00 48 89 81 A0 00 00 00 48 89 81 A8 00 00 00 48 8B C1 81 A1 B4 00 00 00 "
    "00 FF FF FF C7 81 B0 00 00 00 02 07 02 00 C3")
SLOT = 118


def main():
    path, label = sys.argv[1], sys.argv[2]
    data = open(path, "rb").read()
    img = Image(data)
    m = img.mem
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    stamp = struct.unpack_from("<I", data, pe + 8)[0]
    size = struct.unpack_from("<I", data, pe + 24 + 56)[0]
    out = {"label": label, "sha256": hashlib.sha256(data).hexdigest().upper(), "stamp": stamp, "size": size}
    def q(rva): return struct.unpack_from("<Q", m, rva)[0]
    def call(rva): return img.rip(rva, 1, 5)
    def hexat(rva, n): return m[rva:rva + n].hex(" ").upper()
    # the UFunction registration: {name ptr, exec ptr} pairs; the exec whose head is the thunk's
    name = m.find(b"\0OnChapterListPressedItem\0") + 1
    thunks = []
    for r in img.qwords_equal(IMAGE_BASE + name):
        f = q(r + 8) - IMAGE_BASE
        if 0 < f < len(m) and img.matches(IMAGE_BASE + f, THUNK_HEAD): thunks.append(f)
    assert len(thunks) == 1, f"thunks {thunks}"
    thunk = thunks[0]
    tails = img.all_in(THUNK_TAIL, thunk, 0x200)
    assert len(tails) == 1, tails
    tail = tails[0]; press = call(tail + 0x13)
    assert img.matches(IMAGE_BASE + press, PRESS), "press"
    presses = img.all_in(PRESS, *img.text)
    # no RTTI in this exe: the key handler by its pattern, then the one vtable entry pointing at it (slot 118; the
    # helper's runtime check that the class default object's vtable pointer equals slot - 118*8 confirms the index)
    kd_hits = img.all_in(KEYDOWN, *img.text)
    assert len(kd_hits) == 1, f"keydown hits {kd_hits}"
    key = kd_hits[0]
    slots = img.qwords_equal(IMAGE_BASE + key)
    assert len(slots) == 1, f"slots {slots}"
    vt = slots[0] - SLOT * 8
    assert img.matches(IMAGE_BASE + key, KEYDOWN), "keydown pattern"
    getkey, handled, unhandled = call(key + 0x35), call(key + 0xD5), call(key + 0xF6)
    assert call(key + 0xE4) == getkey
    vback = img.rip(key + 0x3A, 3, 7)
    assert img.matches(IMAGE_BASE + getkey, GETKEY), "getkey"
    assert img.matches(IMAGE_BASE + handled, HANDLED), "handled"
    va = lambda r: hex(IMAGE_BASE + r)
    out.update(thunk=va(thunk), tail=va(tail), press_call=va(tail + 0x13), press=va(press), press_pattern_hits=len(presses),
        vtable=va(vt), keydown=va(key), keydown_pattern_hits=len(kd_hits), getkey=va(getkey), handled=va(handled),
        unhandled=va(unhandled), virtual_back=va(vback),
        bytes_tail=hexat(tail, 0x18), bytes_press=hexat(press, 0x20), bytes_keydown=hexat(key, 0x119),
        bytes_thunk_head=hexat(thunk, 16), loader_steam=img.reads_loader_slot(0x872A58, 0x870E42C),
        loader_epic=img.reads_loader_slot(0x795590, 0x8640BBC))
    print(json.dumps(out, indent=1))


main()

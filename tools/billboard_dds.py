"""Read and write the pixels of a cooked BC7 billboard texture (a retoc to-legacy .uexp), as DDS files texconv reads.

    python -I tools/billboard_dds.py extract <texture.uexp> <out.dds>

The .uexp keeps one mip inline: FTexturePlatformData (SizeX, SizeY, PackedData, the "PF_BC7" FString, ...) then the bulk
data header (flags, ElementCount, SizeOnDisk, Offset) and the BC7 blocks. Used by tools/make_billboards.py; no game file
is written into the repository.
"""
import struct
import sys

DXGI_BC7_UNORM = 98


def platform(uexp: bytes):
    i = uexp.find(b"PF_")
    if i < 0:
        raise ValueError("no PF_ pixel format string")
    n = struct.unpack_from("<i", uexp, i - 4)[0]
    fmt = uexp[i:i + n - 1].decode("ascii")
    sx, sy = struct.unpack_from("<ii", uexp, i - 4 - 12)
    return fmt, sx, sy, i + n


def bc7_data(uexp: bytes):
    """(width, height, offset of the BC7 blocks, their size)."""
    fmt, sx, sy, after = platform(uexp)
    if fmt != "PF_BC7":
        raise ValueError(f"not BC7: {fmt}")
    size = ((sx + 3) // 4) * ((sy + 3) // 4) * 16
    for i in range(after, len(uexp) - 24):
        a, b = struct.unpack_from("<ii", uexp, i)
        if a == size and b == size:
            start = i + 8 + 8  # ElementCount, SizeOnDisk, then the int64 Offset
            if start + size <= len(uexp):
                return sx, sy, start, size
    raise ValueError("BC7 bulk data not found")


def dds_bc7(width: int, height: int, blocks: bytes) -> bytes:
    flags = 0x1 | 0x2 | 0x4 | 0x1000 | 0x80000  # caps, height, width, pixelformat, linearsize
    header = struct.pack("<4sI", b"DDS ", 124)
    header += struct.pack("<IIIIII", flags, height, width, len(blocks), 0, 1)
    header += b"\0" * 44
    header += struct.pack("<II4sIIIII", 32, 0x4, b"DX10", 0, 0, 0, 0, 0)
    header += struct.pack("<IIIII", 0x1000, 0, 0, 0, 0)
    header += struct.pack("<IIIII", DXGI_BC7_UNORM, 3, 0, 1, 0)
    return header + blocks


def main():
    if sys.argv[1] == "extract":
        uexp = open(sys.argv[2], "rb").read()
        sx, sy, start, size = bc7_data(uexp)
        open(sys.argv[3], "wb").write(dds_bc7(sx, sy, uexp[start:start + size]))
        print(sx, sy, start, size)


if __name__ == "__main__":
    main()

"""Writes outlook.msg, the Outlook fixture for the email specs.

Built from Microsoft's published layouts ([MS-CFB], [MS-OXMSG]) with invented
people, so no real email is kept in the repository. Python's standard library
only:  python3 make_msg.py outlook.msg
"""
import datetime
import struct
import sys

FREE, END, FATSECT = 0xFFFFFFFF, 0xFFFFFFFE, 0xFFFFFFFD
UNI, BIN, INT, TIME, BOOL = 0x001F, 0x0102, 0x0003, 0x0040, 0x000B


def filetime(when):
    delta = when - datetime.datetime(1601, 1, 1)
    return (delta.days * 86400 + delta.seconds) * 10_000_000


def storage(props, header, children=()):
    """A message, recipient or attachment: its streams, and its property table."""
    table, nodes = bytearray(header), []
    for number, kind, value in props:
        if kind in (UNI, BIN):
            raw = value.encode("utf-16-le") if kind == UNI else value
            nodes.append((f"__substg1.0_{number:04X}{kind:04X}", raw))
            fixed = struct.pack("<II", len(raw) + (2 if kind == UNI else 0), 0)
        elif kind == TIME:
            fixed = struct.pack("<Q", value)
        else:
            fixed = struct.pack("<II", value, 0)
        table += struct.pack("<HHI", kind, number, 6) + fixed
    nodes.append(("__properties_version1.0", bytes(table)))
    return nodes + list(children)


def compound(tree):
    entries = [["Root Entry", 5, FREE, FREE, FREE, END, 0]]
    mini, minifat, big = bytearray(), [], []

    def add(nodes):
        # A right-leaning list is a legal sibling tree, if an unbalanced one.
        first, previous = FREE, None
        for name, content in sorted(nodes, key=lambda n: (len(n[0]), n[0].upper())):
            index = len(entries)
            entries.append([name, 1 if isinstance(content, list) else 2, FREE, FREE, FREE, 0, 0])
            if previous is None:
                first = index
            else:
                entries[previous][3] = index
            previous = index
            if isinstance(content, list):
                entries[index][4] = add(content)
            elif len(content) >= 4096:
                big.append((index, content))
            elif content:
                start, count = len(mini) // 64, -(-len(content) // 64)
                minifat.extend([start + i + 1 for i in range(count - 1)] + [END])
                mini.extend(content + b"\0" * (count * 64 - len(content)))
                entries[index][5:7] = [start, len(content)]
            else:
                entries[index][5] = END
        return first

    entries[0][4] = add(tree)
    sectors, fat = [], []

    def put(raw):
        start, count = len(sectors), -(-len(raw) // 512)
        raw = raw + b"\0" * (count * 512 - len(raw))
        sectors.extend(raw[i * 512:(i + 1) * 512] for i in range(count))
        fat.extend([start + i + 1 for i in range(count - 1)] + [END])
        return start

    for index, content in big:
        entries[index][5:7] = [put(content), len(content)]
    entries[0][5:7] = [put(bytes(mini)), len(mini)]
    minifat_raw = b"".join(struct.pack("<I", n) for n in minifat)
    minifat_raw += b"\xff" * (-len(minifat_raw) % 512)
    minifat_start = put(minifat_raw)

    directory = b""
    for name, kind, left, right, child, start, size in entries:
        raw = name.encode("utf-16-le") + b"\0\0"
        directory += raw.ljust(64, b"\0") + struct.pack("<HBBIII", len(raw), kind, 1, left, right, child)
        directory += b"\0" * 36 + struct.pack("<IQ", start, size)
    while len(directory) % 512:
        directory += b"\0" * 68 + struct.pack("<III", FREE, FREE, FREE) + b"\0" * 48
    directory_start = put(directory)

    count = 1
    while (len(sectors) + count) * 4 > count * 512:
        count += 1
    fat_start = len(sectors)
    fat.extend([FATSECT] * count)
    fat.extend([FREE] * (count * 128 - len(fat)))
    raw = struct.pack(f"<{len(fat)}I", *fat)
    sectors.extend(raw[i * 512:(i + 1) * 512] for i in range(count))

    header = bytes.fromhex("D0CF11E0A1B11AE1") + b"\0" * 16
    header += struct.pack("<HHHHH", 0x3E, 3, 0xFFFE, 9, 6) + b"\0" * 6
    header += struct.pack("<IIIIIIIII", 0, count, directory_start, 0, 4096, minifat_start, len(minifat_raw) // 512, END, 0)
    difat = [fat_start + i for i in range(count)]
    header += struct.pack("<109I", *(difat + [FREE] * (109 - count)))
    return header + b"".join(sectors)


def recipient(number, role, name, address):
    return (f"__recip_version1.0_#{number:08X}", storage(
        [(0x0C15, INT, role), (0x3001, UNI, name), (0x3002, UNI, "SMTP"), (0x3003, UNI, address), (0x39FE, UNI, address)], b"\0" * 8))


def attachment(number, name, content, extra=()):
    return (f"__attach_version1.0_#{number:08X}", storage(
        [(0x3705, INT, 1), (0x3707, UNI, name), (0x3701, BIN, content), *extra], b"\0" * 8))


def message():
    pdf = b"%PDF-1.4\n% invented survey\n" + b"x" * 9000 + b"\n%%EOF\n"
    logo = bytes.fromhex("89504E470D0A1A0A") + b"logo"
    return storage(
        [
            (0x001A, UNI, "IPM.Note"),
            (0x0037, UNI, "Café lease – survey attached"),
            (0x0039, TIME, filetime(datetime.datetime(2026, 11, 3, 22, 15, 30))),
            (0x0E07, INT, 1),
            (0x1000, UNI, "Hello Ann,\r\n\r\nThe survey is attached.\r\n\r\nOscar"),
            (0x1013, BIN, b'<html><body><p>Hello Ann,</p><img src="cid:logo@example.test"></body></html>'),
            (0x1035, UNI, "<outlook-1@example.test>"),
            (0x0C1A, UNI, "Oscar Outlook"),
            (0x0C1E, UNI, "EX"),
            (0x0C1F, UNI, "/O=EXAMPLE/OU=GROUP/CN=RECIPIENTS/CN=OSCAR"),
            (0x5D01, UNI, "oscar@example.test"),
            (0x3FFD, INT, 1252),
        ],
        b"\0" * 32,
        [
            recipient(0, 1, "Ann Example", "ann@example.test"),
            recipient(1, 2, "'carl@example.test'", "carl@example.test"),
            recipient(2, 3, "Bea Blind", "bea@example.test"),
            attachment(0, "Boundary survey.pdf", pdf),
            attachment(1, "logo.png", logo, [(0x3712, UNI, "logo@example.test")]),
        ],
    )


if __name__ == "__main__":
    with open(sys.argv[1], "wb") as out:
        out.write(compound(message()))

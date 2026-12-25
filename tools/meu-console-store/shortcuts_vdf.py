"""Binary Steam shortcuts.vdf reader/writer and non-Steam app-id helpers.

The binary VDF used by Steam for ``shortcuts.vdf`` is a tree of maps. Every
node is encoded as a type byte followed by a NUL-terminated key:

* ``0x00`` nested map: children, then a ``0x08`` terminator.
* ``0x01`` string: a NUL-terminated value.
* ``0x02`` int32: four little-endian bytes.
* ``0x08`` end of the current map.

The whole file is one root map (its single key is ``shortcuts``) followed by a
final ``0x08``. :func:`load` and :func:`dump` are exact inverses, so a caller
can assert a byte-for-byte round-trip before overwriting the live file.

A map is represented as a list of ``[type, key_bytes, value]`` fields, in file
order. For ``0x00`` the value is a child list; for ``0x01`` it is ``bytes``;
for ``0x02`` it is a Python ``int`` (signed).
"""

from __future__ import annotations

import binascii
import struct

MAP = 0x00
STR = 0x01
INT = 0x02
END = 0x08


def _read_cstr(buf, i):
    j = buf.index(b"\x00", i)
    return buf[i:j], j + 1


def _read_map(buf, i):
    items = []
    while True:
        t = buf[i]
        i += 1
        if t == END:
            return items, i
        key, i = _read_cstr(buf, i)
        if t == MAP:
            value, i = _read_map(buf, i)
        elif t == STR:
            value, i = _read_cstr(buf, i)
        elif t == INT:
            value = struct.unpack("<i", buf[i:i + 4])[0]
            i += 4
        else:
            raise ValueError("unknown VDF type %d at offset %d" % (t, i - 1))
        items.append([t, key, value])


def load(raw):
    """Parse ``raw`` bytes into the root map (a list of fields)."""
    root, _ = _read_map(raw, 0)
    return root


def _write_map(items):
    out = bytearray()
    for t, key, value in items:
        out.append(t)
        out += key
        out.append(0)
        if t == MAP:
            out += _write_map(value)
            out.append(END)
        elif t == STR:
            out += value
            out.append(0)
        elif t == INT:
            out += struct.pack("<i", value)
        else:
            raise ValueError("unknown VDF type %d" % t)
    return out


def dump(root):
    """Serialize a root map back to bytes (inverse of :func:`load`)."""
    return bytes(_write_map(root)) + bytes([END])


def shortcuts_map(root):
    """Return the inner map that holds the numbered entries."""
    for t, key, value in root:
        if t == MAP and key.lower() == b"shortcuts":
            return value
    raise KeyError("no 'shortcuts' key in root map")


def entries(root):
    """Yield ``(key_bytes, entry_map)`` for each numbered shortcut."""
    for t, key, value in shortcuts_map(root):
        if t == MAP:
            yield key, value


def get_field(entry, name):
    """Return a field value from an entry map, matched case-insensitively."""
    low = name.lower()
    for t, key, value in entry:
        if key.lower() == low:
            return value
    return None


def set_field(entry, name, value):
    """Set an existing field in place, matched case-insensitively.

    Returns ``True`` when a field was updated, ``False`` when none matched.
    """
    low = name.lower()
    for field in entry:
        if field[1].lower() == low:
            field[2] = value
            return True
    return False


def find_entry(root, appname):
    """Return the entry map whose AppName equals ``appname``, or ``None``."""
    target = appname.encode("utf-8") if isinstance(appname, str) else appname
    for _key, entry in entries(root):
        if get_field(entry, b"appname") == target:
            return entry
    return None


def shortcut_ids(exe, appname):
    """Return ``(signed, unsigned)`` 32-bit app ids for a non-Steam shortcut.

    This mirrors the id Steam derives for grid-art lookup: the CRC-32 of the
    executable string concatenated with the app name, with the high bit set.
    The unsigned form names grid files (``<unsigned>p.png`` is the cover); the
    signed form is what ``shortcuts.vdf`` stores in its int32 ``appid`` field.
    """
    crc = binascii.crc32((exe + appname).encode("utf-8")) & 0xFFFFFFFF
    unsigned = crc | 0x80000000
    signed = unsigned - 0x100000000
    return signed, unsigned


def run_game_id(unsigned_appid):
    """Return the 64-bit id for ``steam://rungameid/<id>`` of a shortcut."""
    return (unsigned_appid << 32) | 0x02000000

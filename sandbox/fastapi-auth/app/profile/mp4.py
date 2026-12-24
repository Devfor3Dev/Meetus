"""Lecture de la durée d'un fichier MP4 ou MOV, sans dépendance.

La durée est dans la boîte `mvhd`, à l'intérieur de `moov`. On parcourt les boîtes par leur taille,
sans rien décoder d'autre. En production, `ffprobe` fait ce travail pour tous les formats.
"""

import struct


def _boxes(data: bytes, start: int, end: int):
    pos = start
    while pos + 8 <= end:
        size, kind = struct.unpack(">I4s", data[pos : pos + 8])
        header = 8
        if size == 1:  # taille sur 64 bits
            if pos + 16 > end:
                return
            size = struct.unpack(">Q", data[pos + 8 : pos + 16])[0]
            header = 16
        elif size == 0:  # jusqu'à la fin du fichier
            size = end - pos
        if size < header or pos + size > end:
            return
        yield kind, pos + header, pos + size
        pos += size


def has_ftyp(data: bytes) -> bool:
    return len(data) >= 12 and data[4:8] == b"ftyp"


def duration_seconds(data: bytes) -> float | None:
    """Durée en secondes, ou None si le fichier n'est pas lisible."""
    for kind, start, end in _boxes(data, 0, len(data)):
        if kind != b"moov":
            continue
        for child, c_start, c_end in _boxes(data, start, end):
            if child != b"mvhd":
                continue
            version = data[c_start]
            if version == 1 and c_end - c_start >= 32:
                timescale, duration = struct.unpack(">IQ", data[c_start + 20 : c_start + 32])
            elif c_end - c_start >= 20:
                timescale, duration = struct.unpack(">II", data[c_start + 12 : c_start + 20])
            else:
                return None
            return duration / timescale if timescale else None
    return None

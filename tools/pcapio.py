#!/usr/bin/env python3
"""Minimal pcap / pcapng reader, classic pcap writer and packet dissection.

Standard library only. Used by ``redact.py`` and ``pcap2fixture.py``.

Supported capture formats (read):
  * classic pcap: little/big endian, microsecond/nanosecond timestamps
  * pcapng: SHB / IDB / EPB / SPB / obsolete Packet Block (first interface set)

Supported link layers for dissection: Ethernet (with 802.1Q/QinQ tags),
Linux SLL (113), Linux SLL2 (276), raw IP (101, 228), BSD loopback (0, 108).
IPv4 + TCP only; everything else is left untouched.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass
from typing import Iterable, Optional, Sequence

# Link-layer types (tcpdump.org LINKTYPE_* / DLT_* values).
LINKTYPE_NULL = 0
LINKTYPE_ETHERNET = 1
LINKTYPE_RAW = 101
LINKTYPE_LOOP = 108
LINKTYPE_LINUX_SLL = 113
LINKTYPE_RAW_IPV4 = 228
LINKTYPE_LINUX_SLL2 = 276

PCAPNG_SHB = 0x0A0D0D0A
PCAPNG_IDB = 0x00000001
PCAPNG_OLD_PB = 0x00000002
PCAPNG_SPB = 0x00000003
PCAPNG_EPB = 0x00000006


@dataclass
class Packet:
    """One captured frame."""

    ts: float
    data: bytes
    orig_len: int = 0
    linktype: int = LINKTYPE_ETHERNET

    def __post_init__(self) -> None:
        if not self.orig_len:
            self.orig_len = len(self.data)

    @property
    def data_len(self) -> int:
        return len(self.data)


def _pcapng_ts_scale(tsresol: int) -> float:
    """Convert a pcapng ``if_tsresol`` byte to seconds per tick."""
    if tsresol & 0x80:
        return 1.0 / float(1 << (tsresol & 0x7F))
    return 10.0 ** (-tsresol)


def _read_pcap(data: bytes) -> list[Packet]:
    magic = data[:4]
    if magic == b"\xd4\xc3\xb2\xa1":
        endian, scale = "<", 1e-6
    elif magic == b"\x4d\x3c\xb2\xa1":
        endian, scale = "<", 1e-9
    elif magic == b"\xa1\xb2\xc3\xd4":
        endian, scale = ">", 1e-6
    elif magic == b"\xa1\xb2\x3c\x4d":
        endian, scale = ">", 1e-9
    else:  # pragma: no cover - guarded by read_capture
        raise ValueError("not a classic pcap file")

    if len(data) < 24:
        raise ValueError("truncated pcap global header")
    linktype = struct.unpack_from(endian + "I", data, 20)[0] & 0x03FFFFFF

    packets: list[Packet] = []
    off = 24
    n = len(data)
    while off + 16 <= n:
        ts_sec, ts_frac, incl_len, orig_len = struct.unpack_from(endian + "IIII", data, off)
        off += 16
        if off + incl_len > n:
            break
        frame = data[off : off + incl_len]
        off += incl_len
        packets.append(Packet(ts=ts_sec + ts_frac * scale, data=bytes(frame), orig_len=orig_len, linktype=linktype))
    return packets


def _read_pcapng(data: bytes) -> list[Packet]:
    packets: list[Packet] = []
    off = 0
    endian = "<"
    interfaces: list[tuple[int, float]] = []  # (linktype, seconds_per_tick)
    n = len(data)
    while off + 12 <= n:
        if data[off : off + 4] == b"\x0a\x0d\x0d\x0a":
            bom = data[off + 8 : off + 12]
            if bom == b"\x4d\x3c\x2b\x1a":
                endian = "<"
            elif bom == b"\x1a\x2b\x3c\x4d":
                endian = ">"
            else:
                raise ValueError(f"bad pcapng byte-order magic at offset {off}")
        btype, blen = struct.unpack_from(endian + "II", data, off)
        if blen < 12 or blen % 4 != 0 or off + blen > n:
            raise ValueError(f"bad pcapng block length at offset {off}")
        body = data[off + 8 : off + blen - 4]

        if btype == PCAPNG_SHB:
            interfaces = []
        elif btype == PCAPNG_IDB and len(body) >= 8:
            linktype, _reserved, _snaplen = struct.unpack_from(endian + "HHI", body, 0)
            tsresol = 6
            pos = 8
            while pos + 4 <= len(body):
                code, olen = struct.unpack_from(endian + "HH", body, pos)
                if code == 0:
                    break
                value = body[pos + 4 : pos + 4 + olen]
                if code == 9 and olen >= 1:
                    tsresol = value[0]
                pos += 4 + ((olen + 3) & ~3)
            interfaces.append((linktype, _pcapng_ts_scale(tsresol)))
        elif btype == PCAPNG_EPB and len(body) >= 20:
            iface, ts_hi, ts_lo, cap_len, orig_len = struct.unpack_from(endian + "IIIII", body, 0)
            frame = body[20 : 20 + cap_len]
            linktype, scale = interfaces[iface] if iface < len(interfaces) else (LINKTYPE_ETHERNET, 1e-6)
            ts = ((ts_hi << 32) | ts_lo) * scale
            packets.append(Packet(ts=ts, data=bytes(frame), orig_len=orig_len, linktype=linktype))
        elif btype == PCAPNG_SPB and len(body) >= 4:
            orig_len = struct.unpack_from(endian + "I", body, 0)[0]
            frame = body[4 : 4 + orig_len]
            linktype = interfaces[0][0] if interfaces else LINKTYPE_ETHERNET
            packets.append(Packet(ts=0.0, data=bytes(frame), orig_len=orig_len, linktype=linktype))
        elif btype == PCAPNG_OLD_PB and len(body) >= 20:
            iface, _drops, ts_hi, ts_lo, cap_len, orig_len = struct.unpack_from(endian + "HHIIII", body, 0)
            frame = body[20 : 20 + cap_len]
            linktype, scale = interfaces[iface] if iface < len(interfaces) else (LINKTYPE_ETHERNET, 1e-6)
            ts = ((ts_hi << 32) | ts_lo) * scale
            packets.append(Packet(ts=ts, data=bytes(frame), orig_len=orig_len, linktype=linktype))
        off += blen
    return packets


def read_capture(path: str) -> list[Packet]:
    """Read a ``.pcap`` or ``.pcapng`` file into a list of :class:`Packet`."""
    with open(path, "rb") as fh:
        data = fh.read()
    if len(data) < 4:
        raise ValueError(f"{path}: file too short to be a capture")
    if data[:4] == b"\x0a\x0d\x0d\x0a":
        return _read_pcapng(data)
    return _read_pcap(data)


def write_pcap(path: str, packets: Iterable[Packet], linktype: Optional[int] = None, snaplen: int = 262144) -> None:
    """Write packets as a classic little-endian microsecond pcap (single linktype)."""
    packets = list(packets)
    if linktype is None:
        linktype = packets[0].linktype if packets else LINKTYPE_ETHERNET
    with open(path, "wb") as fh:
        fh.write(struct.pack("<IHHiIII", 0xA1B2C3D4, 2, 4, 0, 0, snaplen, linktype))
        for pkt in packets:
            if pkt.linktype != linktype:
                raise ValueError(f"mixed linktypes in one pcap: {pkt.linktype} != {linktype}")
            ts = max(pkt.ts, 0.0)
            ts_sec = int(ts)
            ts_usec = int(round((ts - ts_sec) * 1_000_000))
            if ts_usec >= 1_000_000:
                ts_sec += 1
                ts_usec -= 1_000_000
            fh.write(struct.pack("<IIII", ts_sec, ts_usec, len(pkt.data), max(pkt.orig_len, len(pkt.data))))
            fh.write(pkt.data)


# ---------------------------------------------------------------------------
# Link layer
# ---------------------------------------------------------------------------


def dissect_l2(linktype: int, frame: bytes) -> tuple[int, list[tuple[int, int]]]:
    """Return ``(l3_offset, mac_ranges)`` for a captured frame.

    ``mac_ranges`` lists ``(start, end)`` byte ranges holding link-layer
    addresses that should be anonymised.
    """
    if linktype == LINKTYPE_ETHERNET:
        if len(frame) < 14:
            raise ValueError("ethernet frame too short")
        offset = 14
        ethertype = struct.unpack_from(">H", frame, 12)[0]
        while ethertype in (0x8100, 0x88A8) and len(frame) >= offset + 4:
            ethertype = struct.unpack_from(">H", frame, offset + 2)[0]
            offset += 4
        return offset, [(0, 6), (6, 12)]
    if linktype == LINKTYPE_LINUX_SLL:
        if len(frame) < 16:
            raise ValueError("SLL frame too short")
        return 16, [(6, 12)]
    if linktype == LINKTYPE_LINUX_SLL2:
        if len(frame) < 20:
            raise ValueError("SLL2 frame too short")
        return 20, [(12, 18)]
    if linktype in (LINKTYPE_NULL, LINKTYPE_LOOP):
        if len(frame) < 4:
            raise ValueError("loopback frame too short")
        return 4, []
    if linktype in (LINKTYPE_RAW, LINKTYPE_RAW_IPV4):
        return 0, []
    raise ValueError(f"unsupported linktype {linktype}")


# ---------------------------------------------------------------------------
# IPv4 / TCP
# ---------------------------------------------------------------------------


@dataclass
class TcpSegment:
    """One TCP segment located inside a captured frame."""

    packet_index: int
    ts: float
    src_ip: str
    dst_ip: str
    src_port: int
    dst_port: int
    seq: int
    ack: int
    flags: int
    payload_offset: int  # offset of the TCP payload inside `Packet.data`
    payload: bytes

    @property
    def is_syn(self) -> bool:
        return bool(self.flags & 0x02)


def _ipv4_str(raw: bytes) -> str:
    return ".".join(str(b) for b in raw)


def dissect_tcp(linktype: int, frame: bytes, packet_index: int = 0, ts: float = 0.0) -> Optional[TcpSegment]:
    """Parse Ethernet/SLL/raw IPv4 + TCP. Returns ``None`` for anything else."""
    try:
        l3, _macs = dissect_l2(linktype, frame)
    except ValueError:
        return None
    if l3 + 20 > len(frame):
        return None
    version_ihl = frame[l3]
    if version_ihl >> 4 != 4:
        return None
    ihl = (version_ihl & 0x0F) * 4
    if ihl < 20 or l3 + ihl > len(frame):
        return None
    total_len = struct.unpack_from(">H", frame, l3 + 2)[0]
    if total_len < ihl:
        return None
    if frame[l3 + 9] != 6:  # TCP
        return None
    src_ip = _ipv4_str(frame[l3 + 12 : l3 + 16])
    dst_ip = _ipv4_str(frame[l3 + 16 : l3 + 20])
    l4 = l3 + ihl
    ip_end = min(len(frame), l3 + total_len)
    if l4 + 20 > ip_end:
        return None
    src_port, dst_port, seq, ack = struct.unpack_from(">HHII", frame, l4)
    data_offset = (frame[l4 + 12] >> 4) * 4
    if data_offset < 20 or l4 + data_offset > ip_end:
        return None
    flags = frame[l4 + 13]
    payload_offset = l4 + data_offset
    payload = bytes(frame[payload_offset:ip_end])
    return TcpSegment(
        packet_index=packet_index,
        ts=ts,
        src_ip=src_ip,
        dst_ip=dst_ip,
        src_port=src_port,
        dst_port=dst_port,
        seq=seq,
        ack=ack,
        flags=flags,
        payload_offset=payload_offset,
        payload=payload,
    )


@dataclass
class TcpStream:
    """Reassembled bytes of one TCP direction plus per-chunk timestamps."""

    base_seq: int
    data: bytes
    gaps: int  # number of unsampled bytes filled with zeros
    chunks: list[tuple[int, int, float]]  # (start_offset, end_offset, ts), sorted

    def time_at(self, offset: int) -> float:
        """Timestamp of the segment carrying ``offset`` (best effort)."""
        lo, hi = 0, len(self.chunks)
        best = self.chunks[0][2] if self.chunks else 0.0
        while lo < hi:
            mid = (lo + hi) // 2
            start, end, ts = self.chunks[mid]
            if start <= offset:
                best = ts
                lo = mid + 1
            else:
                hi = mid
        return best


def reassemble_tcp(segments: Sequence[TcpSegment]) -> TcpStream:
    """Reassemble one direction of a TCP connection from capture order segments."""
    segs = [s for s in segments if s.payload]
    if not segs:
        return TcpStream(base_seq=0, data=b"", gaps=0, chunks=[])

    syns = [s for s in segments if s.is_syn]
    if syns:
        base = min(s.seq for s in syns) + 1
    else:
        base = min(s.seq for s in segs)

    ordered = sorted(segs, key=lambda s: (s.seq & 0xFFFFFFFF, s.ts, s.packet_index))
    buf = bytearray()
    chunks: list[tuple[int, int, float]] = []
    gaps = 0
    for seg in ordered:
        rel = seg.seq & 0xFFFFFFFF
        base_masked = base & 0xFFFFFFFF
        rel = (rel - base_masked) & 0xFFFFFFFF
        if rel > 0x7FFFFFFF:  # before our base (e.g. retransmit of old data)
            continue
        if rel > len(buf):
            gap = rel - len(buf)
            buf.extend(b"\x00" * gap)
            gaps += gap
            chunks.append((rel - gap, rel, seg.ts))
        if rel == len(buf):
            start = rel
            buf.extend(seg.payload)
            chunks.append((start, len(buf), seg.ts))
        elif rel < len(buf):
            end = rel + len(seg.payload)
            if end > len(buf):
                start = len(buf)
                buf.extend(seg.payload[start - rel :])
                chunks.append((start, len(buf), seg.ts))
    return TcpStream(base_seq=base, data=bytes(buf), gaps=gaps, chunks=chunks)

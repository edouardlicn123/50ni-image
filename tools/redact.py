#!/usr/bin/env python3
"""Redact sensitive fields in PTP/IP captures without changing any length.

All edits are in-place and length preserving, so TCP sequence numbers and
PTP/IP framing stay valid and the result can still be opened in Wireshark or
fed to ``pcap2fixture.py``.

What gets masked
----------------
* link-layer MAC addresses (Ethernet / SLL / SLL2) -> all zero
* PTP/IP initiator / responder GUIDs -> fixed placeholder GUIDs
  (``...0001`` for the client, ``...0002`` for the camera)
* PTP/IP friendly names -> ``client`` / ``camera`` padded to the same length
* textual MAC addresses (ASCII and UTF-16LE) -> ``00:00:00:00:00:00``
* textual UUIDs (ASCII and UTF-16LE) -> all-zero UUID
* XML elements with privacy-sensitive names (serial, mac, friendly name,
  udn, uuid, ssid, password, device/user name, owner) -> value replaced by
  ``x`` characters
* POSIX/Windows home-directory user names in paths -> ``x`` characters
* ``SerialNumber`` inside a GetDeviceInfo (0x1001) response dataset -> ``x``
* any literal passed with ``--mask-literal`` (ASCII and UTF-16LE)

Raw captures stay in ``captures/`` (gitignored); only redacted JSONL fixtures
belong in the repository. After redaction a residual scan runs; exit code 2
means something sensitive may still be present.
"""

from __future__ import annotations

import argparse
import re
import struct
import sys
from pathlib import Path
from typing import Iterable, Optional, Sequence

import pcapio
import ptpip

PLACEHOLDER_CLIENT_GUID = b"\x00" * 15 + b"\x01"
PLACEHOLDER_CAMERA_GUID = b"\x00" * 15 + b"\x02"
PLACEHOLDER_CLIENT_NAME = "client"
PLACEHOLDER_CAMERA_NAME = "camera"

# ---------------------------------------------------------------------------
# Text patterns (bytes)
# ---------------------------------------------------------------------------

_HEX_U16 = rb"(?:[0-9A-Fa-f]\x00)"
_MAC_ASCII_RE = re.compile(rb"(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}")
_MAC_UTF16_RE = re.compile(rb"(?:" + _HEX_U16 + rb"{2}:\x00){5}" + _HEX_U16 + rb"{2}")
_UUID_ASCII_RE = re.compile(
    rb"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}"
)
_UUID_UTF16_RE = re.compile(
    rb"(?:"
    + _HEX_U16
    + rb"{8}-\x00"
    + _HEX_U16
    + rb"{4}-\x00"
    + _HEX_U16
    + rb"{4}-\x00"
    + _HEX_U16
    + rb"{4}-\x00"
    + _HEX_U16
    + rb"{12})"
)
_HOME_PATH_RE = re.compile(
    rb"(?:/home/|/Users/|(?<![A-Za-z])[A-Za-z]:\\Users\\)(?P<user>[^/\\\s\x00\"'<>:|]{1,64})"
)
_XML_TEXT_RE = re.compile(
    rb"<(?P<tag>[A-Za-z_][A-Za-z0-9_.\-]{0,63})(?:\s[^<>]{0,200})?>(?P<val>[^<>]{1,1024})</(?P=tag)>"
)
_SENSITIVE_TAG_RE = re.compile(
    r"serial|mac_?addr|macaddress|friendly_?name|udn|uuid|ssid|pass(word|phrase)|psk|"
    r"device_?name|user_?name|owner",
    re.IGNORECASE,
)

_WS = b" \t\r\n"


def _is_hex_digit(b: int) -> bool:
    return 0x30 <= b <= 0x39 or 0x41 <= b <= 0x46 or 0x61 <= b <= 0x66


def _mask_hex_digits(buf: bytearray, start: int, end: int, counts: dict, key: str) -> None:
    changed = False
    for i in range(start, end):
        b = buf[i]
        if _is_hex_digit(b) and b != 0x30:  # '0'
            buf[i] = 0x30
            changed = True
    if changed:
        counts[key] = counts.get(key, 0) + 1


def _mask_to_x(buf: bytearray, start: int, end: int, counts: dict, key: str) -> None:
    changed = False
    for i in range(start, end):
        b = buf[i]
        if b not in _WS and b != 0x78:  # 'x'
            buf[i] = 0x78
            changed = True
    if changed:
        counts[key] = counts.get(key, 0) + 1


def _find_all(data: bytes, needle: bytes) -> Iterable[int]:
    pos = data.find(needle)
    while pos != -1:
        yield pos
        pos = data.find(needle, pos + len(needle))


def _apply_text_masks(
    buf: bytearray, base: int, length: int, literals: Sequence[str], counts: dict
) -> None:
    """Apply content-based masks to ``buf[base:base+length]`` in place."""
    data = bytes(buf[base : base + length])

    for m in _MAC_ASCII_RE.finditer(data):
        _mask_hex_digits(buf, base + m.start(), base + m.end(), counts, "mac_text")
    for m in _MAC_UTF16_RE.finditer(data):
        _mask_hex_digits(buf, base + m.start(), base + m.end(), counts, "mac_text")
    for m in _UUID_ASCII_RE.finditer(data):
        _mask_hex_digits(buf, base + m.start(), base + m.end(), counts, "uuid_text")
    for m in _UUID_UTF16_RE.finditer(data):
        _mask_hex_digits(buf, base + m.start(), base + m.end(), counts, "uuid_text")
    for m in _HOME_PATH_RE.finditer(data):
        _mask_to_x(buf, base + m.start("user"), base + m.end("user"), counts, "home_path")
    for m in _XML_TEXT_RE.finditer(data):
        tag = m.group("tag").decode("ascii", "ignore")
        if _SENSITIVE_TAG_RE.search(tag):
            _mask_to_x(buf, base + m.start("val"), base + m.end("val"), counts, "xml_tag")

    for literal in literals:
        if not literal:
            continue
        for enc in (literal.encode("utf-8"), literal.encode("utf-16-le")):
            for pos in list(_find_all(data, enc)):
                _mask_to_x(buf, base + pos, base + pos + len(enc), counts, "literal")


# ---------------------------------------------------------------------------
# Residual sensitive-data scan (used by verification and by pcap2fixture.py)
# ---------------------------------------------------------------------------


def _mac_is_placeholder(raw: bytes, utf16: bool) -> bool:
    if utf16:
        unit = raw[0::2]
        return all(b in (0x30, 0x3A) for b in unit)
    return all(b in (0x30, 0x3A) for b in raw)


def _uuid_is_placeholder(raw: bytes) -> bool:
    return all(b in (0x30, 0x2D, 0x00) for b in raw)


def _xml_value_is_placeholder(raw: bytes) -> bool:
    return all(b in _WS or b in (0x78, 0x30) for b in raw)


def find_residual(data: bytes, literals: Sequence[str] = ()) -> list[str]:
    """Return labels of sensitive-looking content still present in ``data``.

    Placeholders produced by :func:`_apply_text_masks` are ignored, so a
    redacted buffer yields an empty list.
    """
    findings: list[str] = []
    for m in _MAC_ASCII_RE.finditer(data):
        if not _mac_is_placeholder(m.group(0), utf16=False):
            findings.append("mac-text")
            break
    for m in _MAC_UTF16_RE.finditer(data):
        if not _mac_is_placeholder(m.group(0), utf16=True):
            findings.append("mac-text(utf16)")
            break
    for m in _UUID_ASCII_RE.finditer(data):
        if not _uuid_is_placeholder(m.group(0)):
            findings.append("uuid-text")
            break
    for m in _UUID_UTF16_RE.finditer(data):
        if not _uuid_is_placeholder(m.group(0)):
            findings.append("uuid-text(utf16)")
            break
    for m in _HOME_PATH_RE.finditer(data):
        if any(b != 0x78 for b in m.group("user")):
            findings.append("home-path-user")
            break
    for m in _XML_TEXT_RE.finditer(data):
        tag = m.group("tag").decode("ascii", "ignore")
        if _SENSITIVE_TAG_RE.search(tag) and not _xml_value_is_placeholder(m.group("val")):
            findings.append(f"xml:{tag}")
            break
    for literal in literals:
        if not literal:
            continue
        if literal.encode("utf-8") in data or literal.encode("utf-16-le") in data:
            findings.append(f"literal:{literal}")
    return findings


# ---------------------------------------------------------------------------
# PTP/IP structured redaction
# ---------------------------------------------------------------------------


def _mask_guid(buf: bytearray, start: int, placeholder: bytes, counts: dict) -> None:
    if bytes(buf[start : start + 16]) != placeholder:
        buf[start : start + 16] = placeholder
        counts["guid"] = counts.get("guid", 0) + 1


def _mask_utf16_region(buf: bytearray, start: int, end: int, placeholder: str, counts: dict) -> None:
    units = (end - start) // 2
    changed = False
    for i in range(units):
        lo_pos = start + 2 * i
        old_lo, old_hi = buf[lo_pos], buf[lo_pos + 1]
        if old_lo == 0 and old_hi == 0:  # keep NUL units
            continue
        ch = ord(placeholder[i]) if i < len(placeholder) else 0x78
        if old_lo != ch or old_hi != 0:
            buf[lo_pos] = ch
            buf[lo_pos + 1] = 0
            changed = True
    if changed:
        counts["friendly_name"] = counts.get("friendly_name", 0) + 1


def _mask_init_name(
    buf: bytearray, region_start: int, region_len: int, placeholder: str, counts: dict
) -> None:
    if region_len < 2:
        return
    end = region_start + region_len
    if buf[end - 2] == 0 and buf[end - 1] == 0:  # optional UTF-16LE terminator
        end -= 2
    if end > region_start:
        _mask_utf16_region(buf, region_start, end, placeholder, counts)


def _chunk_stream_offset(chunks: list[tuple[int, int, int]], local: int) -> Optional[int]:
    """Map an offset inside accumulated DataIn bytes to a stream offset."""
    lo, hi = 0, len(chunks)
    while lo < hi:
        mid = (lo + hi) // 2
        start, _, length = chunks[mid]
        if local < start:
            hi = mid
        elif local >= start + length:
            lo = mid + 1
        else:
            return chunks[mid][1] + (local - start)
    return None


def _mask_device_info_serial(buf: bytearray, data: bytes, chunks: list[tuple[int, int, int]], counts: dict) -> None:
    loc = ptpip.locate_device_info_serial(data)
    if loc is None:
        counts["device_info_unparsed"] = counts.get("device_info_unparsed", 0) + 1
        return
    _len_off, count, chars_off = loc
    units = count
    if units > 0 and data[chars_off + units * 2 - 2 : chars_off + units * 2] == b"\x00\x00":
        units -= 1
    changed = False
    for i in range(units):
        pos = _chunk_stream_offset(chunks, chars_off + 2 * i)
        if pos is None:
            continue
        if buf[pos] != 0x78 or buf[pos + 1] != 0:
            buf[pos] = 0x78
            buf[pos + 1] = 0
            changed = True
    if changed:
        counts["serial"] = counts.get("serial", 0) + 1


def _redact_ptpip_stream(
    buf: bytearray, role: str, counts: dict, ops_by_tid: dict[int, int]
) -> None:
    """Mask PTP/IP structured fields inside one reassembled direction."""
    packets, _err = ptpip.iter_ptpip_packets(bytes(buf))
    pending: dict[int, dict] = {}
    for pkt in packets:
        base = pkt.offset + ptpip.HEADER_SIZE
        payload = pkt.payload
        n = len(payload)
        if pkt.type == 1 and n >= 20:  # InitCommandRequest
            _mask_guid(buf, base, PLACEHOLDER_CLIENT_GUID, counts)
            _mask_init_name(buf, base + 16, n - 16 - 4, PLACEHOLDER_CLIENT_NAME, counts)
        elif pkt.type == 2 and n >= 24:  # InitCommandAck
            _mask_guid(buf, base + 4, PLACEHOLDER_CAMERA_GUID, counts)
            _mask_init_name(buf, base + 20, n - 20 - 4, PLACEHOLDER_CAMERA_NAME, counts)
        elif pkt.type == 6 and n >= 10 and role == "c2s":  # OperationRequest
            op = struct.unpack_from("<H", payload, 4)[0]
            tid = struct.unpack_from("<I", payload, 6)[0]
            ops_by_tid[tid] = op
        elif pkt.type == 9 and n >= 12 and role == "s2c":  # StartData
            tid = struct.unpack_from("<I", payload, 0)[0]
            if ops_by_tid.get(tid) == ptpip.OP_GET_DEVICE_INFO:
                pending[tid] = {"data": bytearray(), "chunks": []}
        elif pkt.type in (10, 12) and n >= 4 and role == "s2c":  # Data / EndData
            tid = struct.unpack_from("<I", payload, 0)[0]
            state = pending.get(tid)
            if state is not None:
                chunk = payload[4:]
                if chunk:
                    state["chunks"].append((len(state["data"]), base + 4, len(chunk)))
                    state["data"].extend(chunk)
                if pkt.type == 12:
                    _mask_device_info_serial(buf, bytes(state["data"]), state["chunks"], counts)
                    del pending[tid]


# ---------------------------------------------------------------------------
# Capture-level driver
# ---------------------------------------------------------------------------


def _flow_key(seg: pcapio.TcpSegment) -> tuple:
    a = (seg.src_ip, seg.src_port)
    b = (seg.dst_ip, seg.dst_port)
    return (a, b) if a <= b else (b, a)


def redact_packets(
    packets: Sequence[pcapio.Packet], *, port: int = ptpip.PTPIP_PORT, literals: Sequence[str] = ()
) -> tuple[list[pcapio.Packet], dict]:
    """Return a redacted copy of ``packets`` and a report dict."""
    counts: dict[str, int] = {}
    frames = [bytearray(p.data) for p in packets]

    # Pass 1: link-layer MAC addresses + collect TCP segments.
    segments: list[pcapio.TcpSegment] = []
    for idx, pkt in enumerate(packets):
        frame = frames[idx]
        try:
            l3, mac_ranges = pcapio.dissect_l2(pkt.linktype, bytes(frame))
        except ValueError as exc:
            raise ValueError(f"packet {idx}: {exc}") from exc
        for start, end in mac_ranges:
            if end <= len(frame) and any(frame[start:end]):
                frame[start:end] = b"\x00" * (end - start)
                counts["l2_mac"] = counts.get("l2_mac", 0) + 1
        seg = pcapio.dissect_tcp(pkt.linktype, bytes(frame), idx, pkt.ts)
        if seg is not None:
            segments.append(seg)

    # Pass 2: reassemble every TCP direction, mask text patterns (+ PTP/IP
    # structured fields on the capture port), then write the stream back.
    flows: dict[tuple, list[pcapio.TcpSegment]] = {}
    for seg in segments:
        flows.setdefault(_flow_key(seg), []).append(seg)

    covered: set[int] = set()
    for flow_segs in flows.values():
        ends = {((s.src_ip, s.src_port), (s.dst_ip, s.dst_port)) for s in flow_segs} | {
            ((s.dst_ip, s.dst_port), (s.src_ip, s.src_port)) for s in flow_segs
        }
        touches_port = port in {e[0][1] for e in ends} or port in {e[1][1] for e in ends}
        dirs: dict[str, list[pcapio.TcpSegment]] = {}
        for seg in flow_segs:
            if touches_port:
                role = "c2s" if seg.dst_port == port else "s2c"
            else:
                role = "fwd" if (seg.src_ip, seg.src_port) < (seg.dst_ip, seg.dst_port) else "rev"
            dirs.setdefault(role, []).append(seg)

        ops_by_tid: dict[int, int] = {}
        for role in ("c2s", "s2c") if touches_port else ("fwd", "rev"):
            segs = dirs.get(role)
            if not segs:
                continue
            stream = pcapio.reassemble_tcp(segs)
            buf = bytearray(stream.data)
            _apply_text_masks(buf, 0, len(buf), literals, counts)
            if touches_port and role in ("c2s", "s2c"):
                _redact_ptpip_stream(buf, role, counts, ops_by_tid)
            masked = bytes(buf)
            for seg in segs:
                rel = (seg.seq - stream.base_seq) & 0xFFFFFFFF
                if rel <= 0x7FFFFFFF and rel + len(seg.payload) <= len(masked):
                    frames[seg.packet_index][
                        seg.payload_offset : seg.payload_offset + len(seg.payload)
                    ] = masked[rel : rel + len(seg.payload)]
                    covered.add(seg.packet_index)
                elif seg.payload:
                    # Segment not covered by the stream (e.g. before SYN): mask in place.
                    start = seg.payload_offset
                    _apply_text_masks(frames[seg.packet_index], start, len(seg.payload), literals, counts)
                    covered.add(seg.packet_index)

    for idx, frame in enumerate(frames):
        if idx in covered:
            continue
        seg = pcapio.dissect_tcp(packets[idx].linktype, bytes(frame), idx, packets[idx].ts)
        if seg is not None and seg.payload:
            _apply_text_masks(frame, seg.payload_offset, len(seg.payload), literals, counts)

    # Pass 3: residual verification on TCP payloads.
    out_packets: list[pcapio.Packet] = []
    residual: list[tuple[int, str]] = []
    for idx, pkt in enumerate(packets):
        data = bytes(frames[idx])
        out_packets.append(
            pcapio.Packet(ts=pkt.ts, data=data, orig_len=max(pkt.orig_len, len(data)), linktype=pkt.linktype)
        )
        seg = pcapio.dissect_tcp(pkt.linktype, data, idx, pkt.ts)
        if seg is not None and seg.payload:
            for finding in find_residual(seg.payload, literals):
                residual.append((idx, finding))

    report = {
        "packets": len(packets),
        "counts": counts,
        "residual": residual,
    }
    return out_packets, report


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="redact.py",
        description="Length-preserving redaction of sensitive fields in PTP/IP captures "
        "(MAC, GUID, friendly name, serial number, URLs/paths, literals).",
        epilog="Example: python3 tools/redact.py captures/handshake.pcapng -o captures/handshake.redacted.pcap",
    )
    parser.add_argument("input", help="input .pcap or .pcapng file")
    parser.add_argument("-o", "--output", help="output .pcap path (default: <input>.redacted.pcap)")
    parser.add_argument("--port", type=int, default=ptpip.PTPIP_PORT, help="PTP/IP TCP port (default: 15740)")
    parser.add_argument(
        "--mask-literal",
        action="append",
        default=[],
        metavar="TEXT",
        help="extra literal string to mask (ASCII and UTF-16LE); repeatable",
    )
    parser.add_argument("--quiet", action="store_true", help="suppress the summary on stdout")
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    input_path = Path(args.input)
    output_path = Path(args.output) if args.output else input_path.with_name(input_path.stem + ".redacted.pcap")

    try:
        packets = pcapio.read_capture(str(input_path))
        redacted, report = redact_packets(packets, port=args.port, literals=args.mask_literal)
        pcapio.write_pcap(str(output_path), redacted)
    except (OSError, ValueError) as exc:
        print(f"redact.py: error: {exc}", file=sys.stderr)
        return 1

    if not args.quiet:
        print(f"read  : {args.input} ({report['packets']} packets)")
        print(f"write : {output_path}")
        counts = report["counts"]
        if counts:
            print("masked: " + ", ".join(f"{k}={counts[k]}" for k in sorted(counts)))
        else:
            print("masked: nothing matched")
        if counts.get("device_info_unparsed"):
            print(
                "warn  : GetDeviceInfo payload did not match the standard DeviceInfo layout; "
                "serial number was NOT masked (use --mask-literal <serial>)",
                file=sys.stderr,
            )

    residual = report["residual"]
    if residual:
        print(f"residual sensitive-looking data in {len(residual)} payload(s):", file=sys.stderr)
        for idx, finding in residual[:20]:
            print(f"  packet {idx}: {finding}", file=sys.stderr)
        if len(residual) > 20:
            print(f"  ... and {len(residual) - 20} more", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())

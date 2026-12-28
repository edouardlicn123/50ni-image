#!/usr/bin/env python3
"""Convert a (redacted) PTP/IP capture into a JSONL replay fixture.

Pipeline:  raw capture -> ``redact.py`` -> ``pcap2fixture.py`` -> JSONL fixture
committed under ``packages/protocol_replay/test/fixtures/``.

The tool reassembles both TCP connections (command channel and event
channel), splits the streams into PTP/IP packets and emits one JSON object per
line: a header record followed by one ``kind=packet`` record per PTP/IP packet.
Large ``Data`` / ``EndData`` payloads are truncated (``--max-data-bytes``)
while keeping the original data length, so fixtures stay small; the raw bytes
always remain authoritative via ``hex``.

Fixture schema v1 is documented in ``devdocs/design/01-fixture-format.md``.
"""

from __future__ import annotations

import argparse
import json
import re
import struct
import sys
from pathlib import Path
from typing import Optional, Sequence

import pcapio
import ptpip
from redact import (
    PLACEHOLDER_CAMERA_GUID,
    PLACEHOLDER_CLIENT_GUID,
    find_residual,
)

FIXTURE_FORMAT = "50ni-fixture"
FIXTURE_VERSION = 1
DATA_PACKET_TYPES = (10, 12)  # Data / EndData


def _collect_flows(packets: Sequence[pcapio.Packet], port: int) -> dict[tuple[str, int], dict[str, list]]:
    flows: dict[tuple[str, int], dict[str, list]] = {}
    for idx, pkt in enumerate(packets):
        seg = pcapio.dissect_tcp(pkt.linktype, pkt.data, idx, pkt.ts)
        if seg is None:
            continue
        if seg.dst_port == port:
            client = (seg.src_ip, seg.src_port)
            direction = "c2s"
        elif seg.src_port == port:
            client = (seg.dst_ip, seg.dst_port)
            direction = "s2c"
        else:
            continue
        flows.setdefault(client, {"c2s": [], "s2c": []})[direction].append(seg)
    return flows


def build_fixture(
    packets: Sequence[pcapio.Packet],
    *,
    name: str = "fixture",
    port: int = ptpip.PTPIP_PORT,
    max_data_bytes: int = 256,
    synthetic: bool = False,
) -> tuple[dict, list[dict], list[str]]:
    """Return ``(header, records, issues)`` for the given capture."""
    flows = _collect_flows(packets, port)
    issues: list[str] = []

    prepared: list[dict] = []
    for client, dirs in flows.items():
        entry: dict = {"client": client, "first_ts": None, "streams": {}, "c2s_types": set()}
        for direction in ("c2s", "s2c"):
            segs = dirs.get(direction)
            if not segs:
                continue
            stream = pcapio.reassemble_tcp(segs)
            if stream.gaps:
                issues.append(f"{client} {direction}: {stream.gaps} gap byte(s) filled with zero")
            parsed, err = ptpip.iter_ptpip_packets(stream.data)
            if err:
                issues.append(f"{client} {direction}: {err}")
            items = []
            for pkt in parsed:
                ts = stream.time_at(pkt.offset)
                items.append((ts, pkt))
                if direction == "c2s":
                    entry["c2s_types"].add(pkt.type)
            entry["streams"][direction] = items
            for item_ts, _ in items:
                if entry["first_ts"] is None or item_ts < entry["first_ts"]:
                    entry["first_ts"] = item_ts
        if entry["first_ts"] is None:
            entry["first_ts"] = min(s.ts for s in dirs["c2s"] + dirs["s2c"])
        entry["base_role"] = "event" if 3 in entry["c2s_types"] else "cmd"
        prepared.append(entry)

    prepared.sort(key=lambda e: (e["first_ts"], str(e["client"])))
    role_counts: dict[str, int] = {}
    flat: list[tuple[float, int, int, str, str, int, ptpip.ParsedPacket]] = []
    channel_counts: dict[str, int] = {}
    for flow_idx, entry in enumerate(prepared):
        base = entry["base_role"]
        role_counts[base] = role_counts.get(base, 0) + 1
        role = base if role_counts[base] == 1 else f"{base}-{role_counts[base]}"
        channel_counts[role] = 0
        for dir_rank, direction in enumerate(("c2s", "s2c")):
            for ts, pkt in entry["streams"].get(direction, []):
                flat.append((ts, flow_idx, dir_rank, role, direction, pkt.offset, pkt))
                channel_counts[role] += 1

    if not flat:
        header = {
            "kind": "header",
            "format": FIXTURE_FORMAT,
            "version": FIXTURE_VERSION,
            "name": name,
            "synthetic": bool(synthetic),
            "packets": 0,
            "channels": {},
        }
        return header, [], issues

    flat.sort(key=lambda item: (item[0], item[1], item[2], item[5]))
    t0 = flat[0][0]
    records: list[dict] = []
    for seq, (ts, _flow_idx, _dir_rank, role, direction, _offset, pkt) in enumerate(flat, start=1):
        payload = pkt.payload
        trunc = False
        if pkt.type in DATA_PACKET_TYPES and max_data_bytes > 0 and len(payload) > max_data_bytes:
            stored = payload[:max_data_bytes]
            trunc = True
        else:
            stored = payload
        record: dict = {
            "kind": "packet",
            "seq": seq,
            "t": round(ts - t0, 6),
            "conn": role,
            "dir": direction,
            "type": pkt.type,
            "typeName": pkt.type_name,
            "len": pkt.length,
            "payloadLen": len(payload),
        }
        summary = ptpip.decode_summary(pkt.type, payload)
        record.update(summary)
        if trunc:
            record["trunc"] = True
        record["hex"] = stored.hex()
        records.append(record)

    header = {
        "kind": "header",
        "format": FIXTURE_FORMAT,
        "version": FIXTURE_VERSION,
        "name": name,
        "synthetic": bool(synthetic),
        "packets": len(records),
        "channels": channel_counts,
    }
    return header, records, issues


def dump_jsonl(header: dict, records: Sequence[dict]) -> str:
    lines = [json.dumps(header, ensure_ascii=False, separators=(",", ":"))]
    lines.extend(json.dumps(r, ensure_ascii=False, separators=(",", ":")) for r in records)
    return "\n".join(lines) + "\n"


_PLACEHOLDER_NAME_RE = re.compile(rb"(?:client|camera)x*")


def scan_fixture(header: dict, records: Sequence[dict]) -> list[tuple[int, str]]:
    """Residual sensitive-data scan over the stored fixture records.

    Checks both text patterns anywhere in payloads and the PTP/IP structured
    fields that ``redact.py`` is responsible for (init GUIDs, friendly names,
    DeviceInfo serial number), so an un-redacted capture cannot slip through.
    """
    findings: list[tuple[int, str]] = []
    ops_by_tid: dict[int, int] = {}
    di_tid: Optional[int] = None
    di_data = bytearray()
    di_truncated = False

    for rec in records:
        seq = rec.get("seq", 0)
        ptype = rec.get("type")
        payload = bytes.fromhex(rec.get("hex", ""))
        for finding in find_residual(payload):
            findings.append((seq, finding))

        if ptype == 1 and len(payload) >= 20:
            if payload[0:16] != PLACEHOLDER_CLIENT_GUID:
                findings.append((seq, "ptpip:init-guid"))
            name_units = payload[16 : len(payload) - 4]
            if len(name_units) >= 2 and name_units[-2:] == b"\x00\x00":
                name_units = name_units[:-2]
            if name_units:
                text = name_units.decode("utf-16-le", errors="replace").encode("ascii", "replace")
                if not _PLACEHOLDER_NAME_RE.fullmatch(text):
                    findings.append((seq, "ptpip:friendly-name"))
        elif ptype == 2 and len(payload) >= 24:
            if payload[4:20] != PLACEHOLDER_CAMERA_GUID:
                findings.append((seq, "ptpip:init-guid"))
            name_units = payload[20 : len(payload) - 4]
            if len(name_units) >= 2 and name_units[-2:] == b"\x00\x00":
                name_units = name_units[:-2]
            if name_units:
                text = name_units.decode("utf-16-le", errors="replace").encode("ascii", "replace")
                if not _PLACEHOLDER_NAME_RE.fullmatch(text):
                    findings.append((seq, "ptpip:friendly-name"))
        elif ptype == 6:
            op = rec.get("op")
            tid = rec.get("tid")
            if isinstance(op, int) and isinstance(tid, int):
                ops_by_tid[tid] = op
        elif ptype == 9:
            tid = rec.get("tid")
            if tid is not None and ops_by_tid.get(tid) == ptpip.OP_GET_DEVICE_INFO:
                di_tid = tid
                di_data = bytearray()
                di_truncated = False
        elif ptype in DATA_PACKET_TYPES and di_tid is not None and rec.get("tid") == di_tid:
            if rec.get("trunc"):
                di_truncated = True
            if len(payload) >= 4:
                di_data.extend(payload[4:])
            if ptype == 12:
                if not di_truncated:
                    loc = ptpip.locate_device_info_serial(bytes(di_data))
                    if loc is not None:
                        _len_off, count, chars_off = loc
                        units = count
                        if units > 0 and bytes(di_data[chars_off + units * 2 - 2 : chars_off + units * 2]) == b"\x00\x00":
                            units -= 1
                        text = bytes(di_data[chars_off : chars_off + units * 2]).decode("utf-16-le", errors="replace")
                        if units and any(ch != "x" for ch in text):
                            findings.append((seq, "ptpip:device-info-serial"))
                di_tid = None
                di_data = bytearray()
                di_truncated = False
    return findings


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="pcap2fixture.py",
        description="Convert a redacted PTP/IP pcap/pcapng capture into a JSONL replay fixture.",
        epilog="Example: python3 tools/pcap2fixture.py captures/handshake.redacted.pcap "
        "-o packages/protocol_replay/test/fixtures/handshake.jsonl",
    )
    parser.add_argument("input", help="input .pcap or .pcapng file (run redact.py first)")
    parser.add_argument("-o", "--output", help="output .jsonl path (default: <input>.jsonl)")
    parser.add_argument("--name", help="fixture name in the header (default: input stem, minus '.redacted')")
    parser.add_argument("--port", type=int, default=ptpip.PTPIP_PORT, help="PTP/IP TCP port (default: 15740)")
    parser.add_argument(
        "--max-data-bytes",
        type=int,
        default=256,
        help="truncate Data/EndData payloads to this many bytes; 0 keeps everything (default: 256)",
    )
    parser.add_argument("--synthetic", action="store_true", help="mark the fixture as synthetic in the header")
    parser.add_argument(
        "--allow-sensitive",
        action="store_true",
        help="write the fixture even if the residual scan finds sensitive-looking data (not recommended)",
    )
    parser.add_argument("--quiet", action="store_true", help="suppress the summary on stdout")
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    input_path = Path(args.input)
    output_path = Path(args.output) if args.output else input_path.with_suffix(".jsonl")
    if args.name:
        name = args.name
    else:
        name = input_path.stem
        if name.endswith(".redacted"):
            name = name[: -len(".redacted")]

    try:
        packets = pcapio.read_capture(str(input_path))
    except (OSError, ValueError) as exc:
        print(f"pcap2fixture.py: error: {exc}", file=sys.stderr)
        return 1

    header, records, issues = build_fixture(
        packets,
        name=name,
        port=args.port,
        max_data_bytes=args.max_data_bytes,
        synthetic=args.synthetic,
    )
    findings = scan_fixture(header, records)

    if findings and not args.allow_sensitive:
        print(
            f"pcap2fixture.py: error: residual sensitive-looking data found ({len(findings)} hit(s)); "
            "run redact.py first or pass --allow-sensitive",
            file=sys.stderr,
        )
        for seq, finding in findings[:10]:
            print(f"  seq {seq}: {finding}", file=sys.stderr)
        return 2

    try:
        output_path.write_text(dump_jsonl(header, records), encoding="utf-8")
    except OSError as exc:
        print(f"pcap2fixture.py: error: {exc}", file=sys.stderr)
        return 1

    if not args.quiet:
        print(f"read  : {args.input} ({len(packets)} captured packets)")
        print(f"write : {output_path} ({len(records)} PTP/IP packets)")
        if header["channels"]:
            print("channels: " + ", ".join(f"{k}={v}" for k, v in sorted(header["channels"].items())))
        trunc = sum(1 for r in records if r.get("trunc"))
        if trunc:
            print(f"truncated Data/EndData payloads: {trunc} (limit {args.max_data_bytes} bytes)")
        for issue in issues:
            print(f"warn  : {issue}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())

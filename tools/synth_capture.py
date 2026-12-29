#!/usr/bin/env python3
"""Generate a synthetic PTP/IP handshake capture for offline testing.

The capture is entirely made up (fake MACs, GUIDs, serial number and an HTTP
dd.xml exchange carrying clearly fake private fields). It exists so
``redact.py`` and ``pcap2fixture.py`` can be exercised end-to-end without a
camera, and so the committed ``synthetic_handshake.jsonl`` fixture can be
regenerated deterministically:

    python3 tools/synth_capture.py /tmp/synthetic_handshake.pcap
    python3 tools/redact.py /tmp/synthetic_handshake.pcap -o /tmp/synthetic_handshake.redacted.pcap
    python3 tools/pcap2fixture.py /tmp/synthetic_handshake.redacted.pcap --synthetic \\
        -o packages/protocol_replay/test/fixtures/synthetic_handshake.jsonl
"""

from __future__ import annotations

import argparse
import socket
import struct
import sys
from pathlib import Path
from typing import Optional, Sequence

import pcapio
import ptpip

LINKTYPE = pcapio.LINKTYPE_ETHERNET
CLIENT_MAC = bytes.fromhex("020000000001")
CAMERA_MAC = bytes.fromhex("020000000002")
CLIENT_IP = "192.168.122.10"
CAMERA_IP = "192.168.122.1"

# Fake secrets used only to exercise the redaction pipeline.
SYNTH_CLIENT_GUID = bytes(range(0x10, 0x20))
SYNTH_CAMERA_GUID = bytes(range(0x20, 0x30))
SYNTH_CLIENT_NAME = "pixel-phone"
SYNTH_CAMERA_NAME = "ILCE-7C"
SYNTH_SERIAL = "SYNTH-SN-0001"
SYNTH_XML = (
    b'<?xml version="1.0" encoding="utf-8"?>\n'
    b"<root><device>"
    b"<friendlyName>ILCE-7C</friendlyName>"
    b"<X_MacAddress>aa:bb:cc:dd:ee:ff</X_MacAddress>"
    b"<X_SerialNumber>SYNTH-SN-0001</X_SerialNumber>"
    b"<X_FilePath>/home/synthetic-user/DCIM</X_FilePath>"
    b"<UDN>uuid:12345678-1234-1234-1234-123456789abc</UDN>"
    b"</device></root>\n"
)

_ip_id = iter(range(1, 1 << 16))


def _checksum(data: bytes) -> int:
    if len(data) % 2:
        data += b"\x00"
    total = sum(struct.unpack(f"!{len(data) // 2}H", data))
    while total >> 16:
        total = (total & 0xFFFF) + (total >> 16)
    return (~total) & 0xFFFF


def _frame(
    src_mac: bytes,
    dst_mac: bytes,
    src_ip: str,
    dst_ip: str,
    sport: int,
    dport: int,
    seq: int,
    ack: int,
    flags: int,
    payload: bytes,
) -> bytes:
    ether = dst_mac + src_mac + b"\x08\x00"
    tcp_len = 20 + len(payload)
    tcp_zero = struct.pack("!HHIIBBHHH", sport, dport, seq & 0xFFFFFFFF, ack & 0xFFFFFFFF, 5 << 4, flags, 65535, 0, 0)
    pseudo = socket.inet_aton(src_ip) + socket.inet_aton(dst_ip) + struct.pack("!BBH", 0, 6, tcp_len)
    tcp_csum = _checksum(pseudo + tcp_zero + payload)
    tcp_hdr = struct.pack("!HHIIBBHHH", sport, dport, seq & 0xFFFFFFFF, ack & 0xFFFFFFFF, 5 << 4, flags, 65535, tcp_csum, 0)

    total_len = 20 + tcp_len
    ip_zero = struct.pack(
        "!BBHHHBBH4s4s",
        0x45,
        0,
        total_len,
        next(_ip_id) & 0xFFFF,
        0x4000,
        64,
        6,
        0,
        socket.inet_aton(src_ip),
        socket.inet_aton(dst_ip),
    )
    ip_hdr = ip_zero[:10] + struct.pack("!H", _checksum(ip_zero)) + ip_zero[12:]
    return ether + ip_hdr + tcp_hdr + payload


class _Conversation:
    """One synthetic TCP connection (client <-> camera)."""

    def __init__(
        self,
        packets: list[pcapio.Packet],
        *,
        sport: int,
        dport: int = ptpip.PTPIP_PORT,
        client_isn: int,
        server_isn: int,
        client_mac: bytes = CLIENT_MAC,
        camera_mac: bytes = CAMERA_MAC,
        client_ip: str = CLIENT_IP,
        camera_ip: str = CAMERA_IP,
    ) -> None:
        self.packets = packets
        self.sport = sport
        self.dport = dport
        self.client_mac = client_mac
        self.camera_mac = camera_mac
        self.client_ip = client_ip
        self.camera_ip = camera_ip
        self.cseq = client_isn
        self.sseq = server_isn

    def _emit(self, ts: float, from_client: bool, seq: int, ack: int, flags: int, payload: bytes) -> None:
        if from_client:
            frame = _frame(
                self.client_mac, self.camera_mac, self.client_ip, self.camera_ip,
                self.sport, self.dport, seq, ack, flags, payload,
            )
        else:
            frame = _frame(
                self.camera_mac, self.client_mac, self.camera_ip, self.client_ip,
                self.dport, self.sport, seq, ack, flags, payload,
            )
        self.packets.append(pcapio.Packet(ts=ts, data=frame, orig_len=len(frame), linktype=LINKTYPE))

    def connect(self, ts: float) -> float:
        self.cseq += 1
        self._emit(ts, True, self.cseq - 1, 0, 0x02, b"")  # SYN
        self.sseq += 1
        self._emit(ts + 0.001, False, self.sseq - 1, self.cseq, 0x12, b"")  # SYN-ACK
        self._emit(ts + 0.002, True, self.cseq, self.sseq, 0x10, b"")  # ACK
        return ts + 0.003

    def send(self, ts: float, direction: str, data: bytes, *, split_at: Optional[int] = None) -> None:
        """Send bytes from ``c2s`` or ``s2c``; optionally split into two frames."""
        chunks = [data] if split_at is None else [data[:split_at], data[split_at:]]
        for i, chunk in enumerate(chunks):
            if direction == "c2s":
                self._emit(ts + i * 0.001, True, self.cseq, self.sseq, 0x18, chunk)
                self.cseq += len(chunk)
            elif direction == "s2c":
                self._emit(ts + i * 0.001, False, self.sseq, self.cseq, 0x18, chunk)
                self.sseq += len(chunk)
            else:
                raise ValueError(direction)


def _utf16z(text: str) -> bytes:
    return text.encode("utf-16-le") + b"\x00\x00"


def _request(op: int, tid: int, params: Sequence[int] = (), phase: int = 1) -> bytes:
    payload = struct.pack("<IHI", phase, op, tid) + b"".join(struct.pack("<I", p) for p in params)
    return ptpip.build_packet(6, payload)


def _response(code: int, tid: int) -> bytes:
    return ptpip.build_packet(7, struct.pack("<HI", code, tid))


def _start_data(tid: int, total: int) -> bytes:
    return ptpip.build_packet(9, struct.pack("<IQ", tid, total))


def _data(tid: int, chunk: bytes) -> bytes:
    return ptpip.build_packet(10, struct.pack("<I", tid) + chunk)


def _end_data(tid: int, chunk: bytes = b"") -> bytes:
    return ptpip.build_packet(12, struct.pack("<I", tid) + chunk)


def build_device_info() -> bytes:
    """A standard-layout PTP DeviceInfo dataset with a synthetic serial."""
    out = bytearray()
    out += struct.pack("<HIH", 100, 0x0000000C, 100)
    out += ptpip.encode_ptp_string("Synthetic")
    out += struct.pack("<H", 0)  # FunctionalMode
    out += struct.pack("<I3H", 3, 0x1001, 0x1004, 0x9201)  # OperationsSupported
    out += struct.pack("<IH", 1, 0x4008)  # EventsSupported
    out += struct.pack("<I2H", 2, 0xD221, 0xD278)  # DevicePropertiesSupported
    out += struct.pack("<IH", 1, 0x3801)  # CaptureFormats
    out += struct.pack("<I2H", 2, 0x3801, 0xB101)  # ImageFormats
    out += ptpip.encode_ptp_string("Sony")
    out += ptpip.encode_ptp_string("ILCE-7C")
    out += ptpip.encode_ptp_string("2.02")
    out += ptpip.encode_ptp_string(SYNTH_SERIAL)
    return bytes(out)


def build_ext_device_info() -> bytes:
    """SDIO_GetExtDeviceInfo payload: a few u16 property codes (synthetic)."""
    return struct.pack("<8H", 0xD221, 0xD215, 0xD278, 0xD21D, 0xD21E, 0xD20D, 0xD203, 0xD295)


def build_property_dataset() -> bytes:
    """Two minimal SDIO_GetAllExtDevicePropInfo records (synthetic)."""
    # Dataset header: u32 recordCount + u32 reserved (0), observed on ILCE-7C 2.03.
    # Record: u16 prop, u16 dataType(UINT16=4), u8 getSet, u8 isEnable,
    #         u16 default, u16 current, u8 formFlag
    records = struct.pack("<HHBBHHB", 0xD221, 4, 1, 1, 0, 1, 0) + struct.pack(
        "<HHBBHHB", 0xD295, 4, 1, 1, 0, 0, 0
    )
    return struct.pack("<II", 2, 0) + records


def build_handshake_capture() -> list[pcapio.Packet]:
    """Return the packets of the synthetic handshake capture."""
    packets: list[pcapio.Packet] = []

    # --- command channel ---
    cmd = _Conversation(packets, sport=49321, client_isn=1000, server_isn=5000)
    cmd.connect(0.000)

    init_req = SYNTH_CLIENT_GUID + _utf16z(SYNTH_CLIENT_NAME) + struct.pack("<I", ptpip.INIT_COMMAND_VERSION)
    cmd.send(0.010, "c2s", ptpip.build_packet(1, init_req))

    init_ack = (
        struct.pack("<I", 1)
        + SYNTH_CAMERA_GUID
        + _utf16z(SYNTH_CAMERA_NAME)
        + struct.pack("<I", ptpip.INIT_COMMAND_VERSION)
    )
    cmd.send(0.020, "s2c", ptpip.build_packet(2, init_ack))

    # --- event channel ---
    evt = _Conversation(packets, sport=49322, client_isn=2000, server_isn=9000)
    evt.connect(0.030)
    evt.send(0.040, "c2s", ptpip.build_packet(3, struct.pack("<I", 1)))
    evt.send(0.041, "s2c", ptpip.build_packet(4, b""))
    evt.send(0.050, "c2s", ptpip.build_packet(13, b""))
    evt.send(0.052, "s2c", ptpip.build_packet(14, b""))

    # --- initialization sequence ---
    cmd.send(0.100, "c2s", _request(0x9210, 1, [1, 0]))  # SDIO_OpenSession [1, REMOTE_CONTROL]
    cmd.send(0.110, "s2c", _response(0x2001, 1))
    cmd.send(0.120, "c2s", _request(0x9201, 2, [1, 0, 0]))  # SDIO_Connect phase 1
    cmd.send(0.130, "s2c", _response(0x2001, 2))
    cmd.send(0.140, "c2s", _request(0x9201, 3, [2, 0, 0]))  # phase 2
    cmd.send(0.150, "s2c", _response(0x2001, 3))

    ext = build_ext_device_info()
    cmd.send(0.160, "c2s", _request(0x9202, 4, [300]))  # SDIO_GetExtDeviceInfo
    cmd.send(0.170, "s2c", _start_data(4, len(ext)))
    cmd.send(0.171, "s2c", _data(4, ext[:8]))
    cmd.send(0.172, "s2c", _end_data(4, ext[8:]))
    cmd.send(0.180, "s2c", _response(0x2001, 4))

    cmd.send(0.190, "c2s", _request(0x9201, 5, [3, 0, 0]))  # phase 3
    cmd.send(0.200, "s2c", _response(0x2001, 5))

    devinfo = build_device_info()
    half = len(devinfo) // 2
    cmd.send(0.210, "c2s", _request(0x1001, 6))  # GetDeviceInfo
    cmd.send(0.220, "s2c", _start_data(6, len(devinfo)))
    # First Data packet is split across two TCP segments on purpose.
    cmd.send(0.225, "s2c", _data(6, devinfo[:half]), split_at=17)
    cmd.send(0.232, "s2c", _end_data(6, devinfo[half:]))
    cmd.send(0.240, "s2c", _response(0x2001, 6))

    storages = struct.pack("<III", 2, 0x10001, 0x20001)
    cmd.send(0.250, "c2s", _request(0x1004, 7))  # GetStorageIDs
    cmd.send(0.260, "s2c", _start_data(7, len(storages)))
    cmd.send(0.262, "s2c", _end_data(7, storages))
    cmd.send(0.270, "s2c", _response(0x2001, 7))

    # --- event + incremental property refresh ---
    evt.send(0.300, "s2c", ptpip.build_packet(8, struct.pack("<HII", 0xC203, 0, 1)))
    prop = build_property_dataset()
    cmd.send(0.310, "c2s", _request(0x9209, 8, [1]))  # SDIO_GetAllExtDevicePropInfo [change]
    cmd.send(0.320, "s2c", _start_data(8, len(prop)))
    cmd.send(0.325, "s2c", _end_data(8, prop))
    cmd.send(0.330, "s2c", _response(0x2001, 8))

    # --- HTTP dd.xml exchange (ignored by pcap2fixture, used by redact tests) ---
    http = _Conversation(packets, sport=49323, dport=80, client_isn=3000, server_isn=7000)
    http.connect(0.400)
    http.send(0.410, "c2s", b"GET /dd.xml HTTP/1.1\r\nHost: " + CAMERA_IP.encode() + b"\r\n\r\n")
    http.send(0.420, "s2c", b"HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\n\r\n" + SYNTH_XML)

    packets.sort(key=lambda p: p.ts)
    return packets


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="synth_capture.py",
        description="Write a synthetic PTP/IP handshake capture (.pcap) for offline testing. "
        "All addresses, GUIDs and serial numbers are fake.",
        epilog="Example: python3 tools/synth_capture.py /tmp/synthetic_handshake.pcap",
    )
    parser.add_argument("output", help="output .pcap path")
    parser.add_argument("--quiet", action="store_true", help="suppress the summary on stdout")
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    packets = build_handshake_capture()
    try:
        pcapio.write_pcap(args.output, packets, linktype=LINKTYPE)
    except OSError as exc:
        print(f"synth_capture.py: error: {exc}", file=sys.stderr)
        return 1
    if not args.quiet:
        print(f"write : {args.output} ({len(packets)} packets, synthetic)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

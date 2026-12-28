#!/usr/bin/env python3
"""Sony PTP/IP (ISO 15740 over TCP) framing helpers.

Protocol facts only (packet header layout, packet/operation/response/event
codes) as documented in ``docs/spec/`` and the public PTP standard. No
vendor application code or identifiers are reproduced here.

Standard library only.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass
from typing import Optional

PTPIP_PORT = 15740
HEADER_SIZE = 8

# PTP/IP packet types (8-byte header: u32 length incl. header + u32 type, LE).
PACKET_TYPES: dict[int, str] = {
    1: "InitCommandRequest",
    2: "InitCommandAck",
    3: "InitEventRequest",
    4: "InitEventAck",
    5: "InitFail",
    6: "OperationRequest",
    7: "OperationResponse",
    8: "Event",
    9: "StartData",
    10: "Data",
    11: "Cancel",
    12: "EndData",
    13: "ProbeRequest",
    14: "ProbeResponse",
}

# PTP operation codes used on the Sony PTP/IP link.
OP_NAMES: dict[int, str] = {
    0x1001: "GetDeviceInfo",
    0x1002: "OpenSession",
    0x1003: "CloseSession",
    0x1004: "GetStorageIDs",
    0x1005: "GetStorageInfo",
    0x1006: "GetNumObjects",
    0x1007: "GetObjectHandles",
    0x1008: "GetObjectInfo",
    0x1009: "GetObject",
    0x100A: "GetThumb",
    0x100D: "SendObject",
    0x101B: "GetPartialObject",
    0x9201: "SDIO_Connect",
    0x9202: "SDIO_GetExtDeviceInfo",
    0x9205: "SDIO_SetExtDevicePropValue",
    0x9207: "SDIO_ControlDevice",
    0x9209: "SDIO_GetAllExtDevicePropInfo",
    0x920A: "SDIO_GetCautionInfo",
    0x920B: "SDIO_RequestInhibitReason",
    0x920C: "SDIO_FreeObjectHandle",
    0x920D: "SDIO_GetFocalMarkerInfo",
    0x920F: "SDIO_SetFtpSettingFilePassword",
    0x9210: "SDIO_OpenSession",
    0x9211: "SDIO_GetPartialLargeObject",
    0x9212: "SDIO_SetContentsTransferMode",
    0x9213: "SDIO_GetDeviceLog",
    0x9215: "SDIO_GetDisplayStringList",
    0x9219: "SDIO_GetPartialLargeObjectForShortVideos",
    0x9801: "GetObjectPropsSupported",
    0x9802: "GetObjectPropDesc",
    0x9803: "GetObjectPropValue",
    0x9805: "GetObjectPropList",
}

# Response codes (standard PTP 0x2000 range + Sony 0xAxxx range).
RESPONSE_NAMES: dict[int, str] = {
    0x2000: "Undefined",
    0x2001: "OK",
    0x2002: "GeneralError",
    0x2003: "SessionNotOpen",
    0x2004: "InvalidTransactionID",
    0x2005: "OperationNotSupported",
    0x2006: "ParameterNotSupported",
    0x2007: "IncompleteTransfer",
    0x2008: "InvalidStorageID",
    0x2009: "InvalidObjectHandle",
    0x200A: "DevicePropNotSupported",
    0x200B: "InvalidObjectFormatCode",
    0x200C: "StoreFull",
    0x200D: "ObjectWriteProtected",
    0x200E: "StoreReadOnly",
    0x2010: "NoThumbnailPresent",
    0x2017: "DeviceBusy",
    0x201D: "InvalidParameter",
    0x201F: "TransactionCanceled",
    0xA101: "Sony_0xA101",
    0xA102: "Sony_0xA102",
    0xA103: "Sony_0xA103",
    0xA803: "InvalidObjectPropValue",
}

EVENT_NAMES: dict[int, str] = {
    0x4000: "Undefined",
    0x4001: "CancelTransaction",
    0x4002: "ObjectAdded",
    0x4003: "ObjectRemoved",
    0x4004: "StoreAdded",
    0x4005: "StoreRemoved",
    0x4006: "DevicePropChanged",
    0x4007: "ObjectInfoChanged",
    0x4008: "DeviceInfoChanged",
    0x4009: "RequestObjectTransfer",
    0x400A: "StoreFull",
    0x400B: "DeviceReset",
    0x400C: "StorageInfoChanged",
    0x400D: "CaptureComplete",
    0x400E: "UnreportedStatus",
    0xC203: "SDIE_ObjectPropChanged",
    0xC204: "SDIE_Caution",
    0xC207: "SDIE_FocalMarkerInfoChanged",
    0xC209: "SDIE_CameraSettingReadResult",
    0xC20A: "SDIE_FTPSettingReadResult",
    0xC20D: "SDIE_ContentsTransferEvent",
    0xC20F: "SDIE_DisplayListChangedEvent",
}

# Data phase field of OperationRequest.
DATA_PHASE_NAMES: dict[int, str] = {0: "Unknown", 1: "NoDataOrDataIn", 2: "DataOut"}

# Miscellaneous protocol constants.
INIT_COMMAND_VERSION = 0x00010000
OP_GET_DEVICE_INFO = 0x1001
OP_SDIO_GET_ALL_EXT_DEVICE_PROP_INFO = 0x9209
# Sony's "special" object handles.
HANDLE_POSTVIEW = 0xFFFFC001
HANDLE_LIVEVIEW = 0xFFFFC002


@dataclass
class ParsedPacket:
    """A PTP/IP packet located in a reassembled TCP stream."""

    offset: int  # byte offset of the 8-byte header inside the stream
    length: int  # total length including the 8-byte header
    type: int
    payload: bytes

    @property
    def type_name(self) -> str:
        return PACKET_TYPES.get(self.type, f"Unknown({self.type})")


def iter_ptpip_packets(stream: bytes, *, max_packet: int = 32 * 1024 * 1024) -> tuple[list[ParsedPacket], str]:
    """Split ``stream`` into PTP/IP packets.

    Returns ``(packets, error)``. On malformed framing, ``error`` describes the
    first problem and ``packets`` holds those parsed before it.
    """
    packets: list[ParsedPacket] = []
    off = 0
    n = len(stream)
    while off + HEADER_SIZE <= n:
        length, ptype = struct.unpack_from("<II", stream, off)
        if length < HEADER_SIZE or length > max_packet:
            return packets, f"offset {off}: implausible packet length {length}"
        if off + length > n:
            return packets, f"offset {off}: packet length {length} exceeds stream ({n - off} bytes left)"
        packets.append(ParsedPacket(offset=off, length=length, type=ptype, payload=stream[off + HEADER_SIZE : off + length]))
        off += length
    if off != n:
        return packets, f"offset {off}: {n - off} trailing byte(s) after last packet"
    return packets, ""


def build_packet(ptype: int, payload: bytes = b"") -> bytes:
    """Encode one PTP/IP packet (header + payload)."""
    return struct.pack("<II", HEADER_SIZE + len(payload), ptype) + payload


def _u16le(data: bytes, off: int) -> Optional[int]:
    if off + 2 > len(data):
        return None
    return struct.unpack_from("<H", data, off)[0]


def _u32le(data: bytes, off: int) -> Optional[int]:
    if off + 4 > len(data):
        return None
    return struct.unpack_from("<I", data, off)[0]


def decode_ptp_string(data: bytes, off: int) -> Optional[tuple[str, int, int]]:
    """Decode a PTPString (u8 char count incl. NUL + UTF-16LE units).

    Returns ``(text, chars_offset, next_offset)`` or ``None`` if truncated.
    ``text`` has any trailing NUL unit stripped.
    """
    if off >= len(data):
        return None
    count = data[off]
    if count == 0:
        return "", off + 1, off + 1
    start = off + 1
    end = start + count * 2
    if end > len(data):
        return None
    raw = data[start:end]
    # Trim a trailing NUL code unit if present (it is counted in `count`).
    if len(raw) >= 2 and raw[-2:] == b"\x00\x00":
        raw = raw[:-2]
    return raw.decode("utf-16-le", errors="replace"), start, end


def locate_device_info_serial(data: bytes) -> Optional[tuple[int, int, int]]:
    """Find the ``SerialNumber`` PTPString inside a GetDeviceInfo dataset.

    Layout (ISO 15740 DeviceInfo, all little endian)::

        u16 StandardVersion, u32 VendorExtensionID, u16 VendorExtensionVersion,
        PTPString VendorExtensionDesc, u16 FunctionalMode,
        5 x (u32 count + count * u16),   # Ops, Events, Props, CaptureFmt, ImageFmt
        PTPString Manufacturer, PTPString Model, PTPString DeviceVersion,
        PTPString SerialNumber

    Returns ``(len_byte_offset, unit_count, chars_offset)`` for the serial
    string (``unit_count`` includes a trailing NUL if present), or ``None``
    when the dataset does not match this layout.
    """
    off = 0
    for size in (2, 4, 2):
        if off + size > len(data):
            return None
        off += size
    res = decode_ptp_string(data, off)
    if res is None:
        return None
    off = res[2]
    if off + 2 > len(data):
        return None
    off += 2  # FunctionalMode
    for _ in range(5):
        count = _u32le(data, off)
        if count is None or count > 0xFFFF:
            return None
        off += 4 + count * 2
        if off > len(data):
            return None
    # Manufacturer, Model, DeviceVersion
    for _ in range(3):
        res = decode_ptp_string(data, off)
        if res is None:
            return None
        off = res[2]
    # SerialNumber
    if off >= len(data):
        return None
    count = data[off]
    if count == 0:
        return (off, 0, off + 1)
    chars_off = off + 1
    if chars_off + count * 2 > len(data):
        return None
    return (off, count, chars_off)


def _decode_name_region(region: bytes) -> str:
    if len(region) >= 2 and region[-2:] == b"\x00\x00":
        region = region[:-2]
    return region.decode("utf-16-le", errors="replace")


def decode_summary(ptype: int, payload: bytes) -> dict:
    """Best-effort semantic decoding of a packet payload for fixtures.

    Never raises: short or unexpected payloads simply yield fewer fields.
    Raw bytes always remain available to the replay engine via ``hex``.
    """
    out: dict = {}
    n = len(payload)

    if ptype == 1 and n >= 20:  # InitCommandRequest: GUID + name + u32 version
        guid = payload[0:16]
        out["guid"] = _format_guid(guid)
        out["friendlyName"] = _decode_name_region(payload[16 : n - 4])
        out["version"] = _u32le(payload, n - 4)
    elif ptype == 2 and n >= 24:  # InitCommandAck: connNum + GUID + name + version
        out["connectionNumber"] = _u32le(payload, 0)
        out["guid"] = _format_guid(payload[4:20])
        out["friendlyName"] = _decode_name_region(payload[20 : n - 4])
        out["version"] = _u32le(payload, n - 4)
    elif ptype == 3 and n >= 4:  # InitEventRequest
        out["connectionNumber"] = _u32le(payload, 0)
    elif ptype == 5 and n >= 4:  # InitFail
        out["reason"] = _u32le(payload, 0)
    elif ptype == 6 and n >= 10:  # OperationRequest
        out["phase"] = _u32le(payload, 0)
        out["op"] = struct.unpack_from("<H", payload, 4)[0]
        out["opName"] = OP_NAMES.get(out["op"], f"0x{out['op']:04X}")
        out["tid"] = _u32le(payload, 6)
        count = (n - 10) // 4
        out["params"] = list(struct.unpack_from(f"<{count}I", payload, 10)) if count > 0 else []
    elif ptype == 7 and n >= 6:  # OperationResponse
        out["response"] = struct.unpack_from("<H", payload, 0)[0]
        out["responseName"] = RESPONSE_NAMES.get(out["response"], f"0x{out['response']:04X}")
        out["tid"] = _u32le(payload, 2)
        count = (n - 6) // 4
        out["params"] = list(struct.unpack_from(f"<{count}I", payload, 6)) if count > 0 else []
    elif ptype == 8 and n >= 6:  # Event
        out["event"] = struct.unpack_from("<H", payload, 0)[0]
        out["eventName"] = EVENT_NAMES.get(out["event"], f"0x{out['event']:04X}")
        out["tid"] = _u32le(payload, 2)
        count = (n - 6) // 4
        out["params"] = list(struct.unpack_from(f"<{count}I", payload, 6)) if count > 0 else []
    elif ptype == 9 and n >= 12:  # StartData
        out["tid"] = _u32le(payload, 0)
        out["total"] = struct.unpack_from("<Q", payload, 4)[0]
    elif ptype in (10, 12) and n >= 4:  # Data / EndData
        out["tid"] = _u32le(payload, 0)
        out["dataLen"] = n - 4
    return out


def _format_guid(raw: bytes) -> str:
    """Format 16 bytes as a lowercase UUID string (display only)."""
    h = raw.hex()
    return f"{h[0:8]}-{h[8:12]}-{h[12:16]}-{h[16:20]}-{h[20:32]}"


def encode_ptp_string(text: str) -> bytes:
    """Encode a PTPString (count includes the trailing NUL unit)."""
    if not text:
        return b"\x00"
    units = text.encode("utf-16-le") + b"\x00\x00"
    return bytes([len(units) // 2]) + units

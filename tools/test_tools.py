#!/usr/bin/env python3
"""Unit tests for tools/: run with ``python3 -m unittest discover -s tools``."""

from __future__ import annotations

import contextlib
import io
import json
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import pcap2fixture  # noqa: E402
import pcapio  # noqa: E402
import ptpip  # noqa: E402
import redact as redact_mod  # noqa: E402
import synth_capture  # noqa: E402


def _pcapng_block(btype: int, body: bytes) -> bytes:
    body += b"\x00" * ((4 - len(body) % 4) % 4)
    length = 12 + len(body)
    return struct.pack("<II", btype, length) + body + struct.pack("<I", length)


class PcapIoTest(unittest.TestCase):
    def test_classic_pcap_roundtrip(self) -> None:
        packets = synth_capture.build_handshake_capture()
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "hs.pcap"
            pcapio.write_pcap(str(path), packets, linktype=pcapio.LINKTYPE_ETHERNET)
            back = pcapio.read_capture(str(path))
        self.assertEqual(len(back), len(packets))
        for orig, copy in zip(packets, back):
            self.assertEqual(copy.linktype, pcapio.LINKTYPE_ETHERNET)
            self.assertEqual(copy.data, orig.data)
            self.assertAlmostEqual(copy.ts, orig.ts, places=5)

    def test_pcapng_epb_read(self) -> None:
        frame = b"\x00" * 12 + b"\x08\x00" + b"\x45" + b"\x00" * 19
        shb = _pcapng_block(0x0A0D0D0A, struct.pack("<IHHq", 0x1A2B3C4D, 1, 0, -1))
        idb = _pcapng_block(1, struct.pack("<HHI", 1, 0, 262144))
        epb = _pcapng_block(
            6, struct.pack("<IIIII", 0, 0, 1_500_000, len(frame), len(frame)) + frame
        )
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "ng.pcapng"
            path.write_bytes(shb + idb + epb)
            packets = pcapio.read_capture(str(path))
        self.assertEqual(len(packets), 1)
        self.assertEqual(packets[0].linktype, 1)
        self.assertEqual(packets[0].data, frame)
        self.assertAlmostEqual(packets[0].ts, 1.5, places=6)

    def test_reassemble_out_of_order_duplicate_and_gap(self) -> None:
        def seg(seq: int, payload: bytes, ts: float, idx: int) -> pcapio.TcpSegment:
            return pcapio.TcpSegment(
                packet_index=idx, ts=ts, src_ip="a", dst_ip="b", src_port=1, dst_port=2,
                seq=seq, ack=0, flags=0x18, payload_offset=0, payload=payload,
            )

        syn = pcapio.TcpSegment(
            packet_index=0, ts=0.0, src_ip="a", dst_ip="b", src_port=1, dst_port=2,
            seq=99, ack=0, flags=0x02, payload_offset=0, payload=b"",
        )
        stream = pcapio.reassemble_tcp(
            [syn, seg(105, b"world", 2.0, 2), seg(100, b"hello", 1.0, 1), seg(100, b"hello", 3.0, 3)]
        )
        self.assertEqual(stream.base_seq, 100)
        self.assertEqual(stream.data, b"helloworld")
        self.assertEqual(stream.gaps, 0)
        self.assertAlmostEqual(stream.time_at(0), 1.0)
        self.assertAlmostEqual(stream.time_at(7), 2.0)

        gap_stream = pcapio.reassemble_tcp([seg(100, b"ab", 1.0, 1), seg(107, b"Z", 2.0, 2)])
        self.assertEqual(gap_stream.data, b"ab\x00\x00\x00\x00\x00Z")
        self.assertEqual(gap_stream.gaps, 5)


class PtpipTest(unittest.TestCase):
    def test_ptp_string_roundtrip_and_truncation(self) -> None:
        raw = ptpip.encode_ptp_string("ILCE-7C")
        decoded = ptpip.decode_ptp_string(raw, 0)
        self.assertIsNotNone(decoded)
        text, chars_off, next_off = decoded
        self.assertEqual(text, "ILCE-7C")
        self.assertEqual(chars_off, 1)
        self.assertEqual(next_off, len(raw))
        self.assertEqual(ptpip.decode_ptp_string(b"\x00", 0), ("", 1, 1))
        self.assertIsNone(ptpip.decode_ptp_string(b"\x05ab", 0))

    def test_locate_device_info_serial(self) -> None:
        data = synth_capture.build_device_info()
        loc = ptpip.locate_device_info_serial(data)
        self.assertIsNotNone(loc)
        len_off, count, chars_off = loc
        self.assertEqual(data[len_off], count)
        self.assertEqual(count, len(synth_capture.SYNTH_SERIAL) + 1)
        self.assertEqual(data[chars_off : chars_off + 2 * len(synth_capture.SYNTH_SERIAL)],
                         synth_capture.SYNTH_SERIAL.encode("utf-16-le"))
        self.assertIsNone(ptpip.locate_device_info_serial(b"\x00" * 10))
        self.assertIsNone(ptpip.locate_device_info_serial(b""))

    def test_iter_ptpip_packets_malformed(self) -> None:
        packets, err = ptpip.iter_ptpip_packets(struct.pack("<II", 4, 1))
        self.assertEqual(packets, [])
        self.assertIn("length", err)
        good = ptpip.build_packet(13)
        packets, err = ptpip.iter_ptpip_packets(good + b"\x01")
        self.assertEqual(len(packets), 1)
        self.assertNotEqual(err, "")

    def test_decode_summary_short_payload(self) -> None:
        self.assertEqual(ptpip.decode_summary(6, b"\x00"), {})
        self.assertEqual(ptpip.decode_summary(1, b""), {})
        summary = ptpip.decode_summary(
            6, struct.pack("<IHII", 2, 0x9207, 9, 0xD2C1) + b"\x02\x00"
        )
        self.assertEqual(summary["phase"], 2)
        self.assertEqual(summary["opName"], "SDIO_ControlDevice")
        self.assertEqual(summary["tid"], 9)
        self.assertEqual(summary["params"], [0xD2C1])


class RedactTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.original = synth_capture.build_handshake_capture()
        cls.redacted, cls.report = redact_mod.redact_packets(cls.original)

    def test_report_counts_and_no_residual(self) -> None:
        self.assertEqual(self.report["residual"], [])
        counts = self.report["counts"]
        self.assertEqual(counts.get("guid"), 2)
        self.assertEqual(counts.get("friendly_name"), 2)
        self.assertEqual(counts.get("serial"), 1)
        self.assertGreaterEqual(counts.get("l2_mac", 0), 40)
        self.assertGreaterEqual(counts.get("mac_text", 0), 1)
        self.assertEqual(counts.get("uuid_text"), 1)
        self.assertEqual(counts.get("xml_tag"), 4)
        self.assertEqual(counts.get("home_path"), 1)
        self.assertNotIn("device_info_unparsed", counts)

    def test_lengths_and_timestamps_preserved(self) -> None:
        self.assertEqual(len(self.redacted), len(self.original))
        for orig, red in zip(self.original, self.redacted):
            self.assertEqual(len(red.data), len(orig.data))
            self.assertEqual(red.ts, orig.ts)
            self.assertEqual(red.linktype, orig.linktype)

    def test_link_layer_macs_zeroed(self) -> None:
        first = self.redacted[0].data
        self.assertEqual(first[0:12], b"\x00" * 12)
        self.assertEqual(first[12:14], b"\x08\x00")

    def test_guid_and_friendly_name_placeholders(self) -> None:
        streams = {}
        for direction in ("c2s", "s2c"):
            segs = []
            for idx, pkt in enumerate(self.redacted):
                seg = pcapio.dissect_tcp(pkt.linktype, pkt.data, idx, pkt.ts)
                if seg is None or seg.dst_port != ptpip.PTPIP_PORT and seg.src_port != ptpip.PTPIP_PORT:
                    continue
                if seg.src_port == 49321 and direction == "c2s":
                    segs.append(seg)
                elif seg.dst_port == 49321 and direction == "s2c":
                    segs.append(seg)
            stream = pcapio.reassemble_tcp(segs)
            packets, err = ptpip.iter_ptpip_packets(stream.data)
            self.assertEqual(err, "")
            streams[direction] = packets

        req = streams["c2s"][0]
        self.assertEqual(req.type, 1)
        self.assertEqual(req.payload[0:16], redact_mod.PLACEHOLDER_CLIENT_GUID)
        summary = ptpip.decode_summary(1, req.payload)
        self.assertEqual(summary["friendlyName"], "clientxxxxx")
        self.assertEqual(summary["version"], 0x00010000)

        ack = streams["s2c"][0]
        self.assertEqual(ack.type, 2)
        self.assertEqual(ack.payload[4:20], redact_mod.PLACEHOLDER_CAMERA_GUID)
        self.assertEqual(ptpip.decode_summary(2, ack.payload)["friendlyName"], "camerax")

    def test_device_info_serial_masked_but_model_kept(self) -> None:
        segs = []
        for idx, pkt in enumerate(self.redacted):
            seg = pcapio.dissect_tcp(pkt.linktype, pkt.data, idx, pkt.ts)
            if seg is not None and seg.dst_port == 49321:
                segs.append(seg)
        stream = pcapio.reassemble_tcp(segs)
        packets, _ = ptpip.iter_ptpip_packets(stream.data)
        data = bytearray()
        started = False
        for pkt in packets:
            if pkt.type == 9 and struct.unpack_from("<I", pkt.payload, 0)[0] == 6:
                started = True
            elif started and pkt.type in (10, 12) and struct.unpack_from("<I", pkt.payload, 0)[0] == 6:
                data.extend(pkt.payload[4:])
                if pkt.type == 12:
                    break
        self.assertEqual(len(data), len(synth_capture.build_device_info()))
        loc = ptpip.locate_device_info_serial(bytes(data))
        self.assertIsNotNone(loc)
        _len_off, count, chars_off = loc
        # Serial units (minus the trailing NUL) are replaced by 'x'.
        units = data[chars_off : chars_off + count * 2].decode("utf-16-le")
        self.assertEqual(units.rstrip("\x00"), "x" * len(synth_capture.SYNTH_SERIAL))
        self.assertIn(b"Sony".decode("ascii").encode("utf-16-le"), bytes(data))
        self.assertIn("ILCE-7C".encode("utf-16-le"), bytes(data))

    def test_http_xml_masked(self) -> None:
        blob = b""
        for idx, pkt in enumerate(self.redacted):
            seg = pcapio.dissect_tcp(pkt.linktype, pkt.data, idx, pkt.ts)
            if seg is not None and (seg.src_port == 80 or seg.dst_port == 80):
                blob += seg.payload
        self.assertTrue(blob)
        for secret in (b"synthetic-user", b"SYNTH-SN-0001", b"aa:bb:cc:dd:ee:ff",
                       b"12345678-1234-1234-1234-123456789abc"):
            self.assertNotIn(secret, blob)
        self.assertIn(b"<friendlyName>xxxxxxx</friendlyName>", blob)
        self.assertIn(b"<X_SerialNumber>xxxxxxxxxxxxx</X_SerialNumber>", blob)

    def test_mask_literal(self) -> None:
        redacted, report = redact_mod.redact_packets(self.original, literals=["Synthetic", "Sony"])
        self.assertGreaterEqual(report["counts"].get("literal", 0), 2)
        joined = b"".join(p.data for p in redacted)
        self.assertNotIn("Synthetic".encode("utf-16-le"), joined)
        self.assertNotIn("Sony".encode("utf-16-le"), joined)

    def test_find_residual(self) -> None:
        self.assertIn("mac-text", redact_mod.find_residual(b"mac=aa:bb:cc:dd:ee:ff"))
        self.assertEqual(redact_mod.find_residual(b"mac=00:00:00:00:00:00"), [])
        self.assertTrue(any(f.startswith("xml:") for f in redact_mod.find_residual(
            b"<X_SerialNumber>abc</X_SerialNumber>")))
        self.assertEqual(redact_mod.find_residual(b"<X_SerialNumber>xxx</X_SerialNumber>"), [])
        self.assertIn("uuid-text", redact_mod.find_residual(
            b"12345678-1234-1234-1234-123456789abc"))
        self.assertEqual(redact_mod.find_residual(b"00000000-0000-0000-0000-000000000000"), [])
        self.assertIn("home-path-user", redact_mod.find_residual(b"path=/home/alice/x"))
        self.assertEqual(redact_mod.find_residual(b"path=/home/xxxxx/x"), [])
        self.assertIn("literal:topsecret", redact_mod.find_residual(b"a topsecret b", ["topsecret"]))
        self.assertEqual(redact_mod.find_residual(b"a xxxxxxxxx b", ["topsecret"]), [])


class Pcap2FixtureTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        original = synth_capture.build_handshake_capture()
        cls.redacted, _ = redact_mod.redact_packets(original)
        cls.header, cls.records, cls.issues = pcap2fixture.build_fixture(
            cls.redacted, name="synthetic_handshake", synthetic=True
        )

    def test_header_and_channels(self) -> None:
        self.assertEqual(self.issues, [])
        self.assertEqual(self.header["kind"], "header")
        self.assertEqual(self.header["format"], "50ni-fixture")
        self.assertEqual(self.header["version"], 1)
        self.assertEqual(self.header["name"], "synthetic_handshake")
        self.assertTrue(self.header["synthetic"])
        self.assertEqual(self.header["packets"], len(self.records))
        self.assertEqual(self.header["packets"], 33)
        self.assertEqual(self.header["channels"], {"cmd": 28, "event": 5})

    def test_seq_and_time_monotonic(self) -> None:
        self.assertEqual([r["seq"] for r in self.records], list(range(1, 34)))
        times = [r["t"] for r in self.records]
        self.assertEqual(times[0], 0.0)
        self.assertEqual(times, sorted(times))
        self.assertTrue(all(t >= 0 for t in times))

    def test_decoded_fields(self) -> None:
        first = self.records[0]
        self.assertEqual(first["type"], 1)
        self.assertEqual(first["conn"], "cmd")
        self.assertEqual(first["dir"], "c2s")
        self.assertEqual(first["guid"], "00000000-0000-0000-0000-000000000001")
        self.assertTrue(first["friendlyName"].startswith("client"))
        self.assertEqual(first["version"], 0x00010000)
        second = self.records[1]
        self.assertEqual((second["type"], second["dir"], second["conn"]), (2, "s2c", "cmd"))
        self.assertEqual(second["guid"], "00000000-0000-0000-0000-000000000002")
        self.assertTrue(second["friendlyName"].startswith("camera"))

        open_session = next(r for r in self.records if r.get("opName") == "SDIO_OpenSession")
        self.assertEqual(open_session["params"], [1, 0])
        self.assertEqual(open_session["phase"], 1)
        ok = next(r for r in self.records if r.get("responseName") == "OK")
        self.assertEqual(ok["response"], 0x2001)
        event = next(r for r in self.records if r["type"] == 8)
        self.assertEqual(event["conn"], "event")
        self.assertEqual(event["dir"], "s2c")
        self.assertEqual(event["eventName"], "SDIE_ObjectPropChanged")
        self.assertEqual(event["params"], [1])

    def test_data_in_reassembled_across_segments(self) -> None:
        start = next(r for r in self.records if r["type"] == 9 and r["tid"] == 6)
        self.assertEqual(start["total"], len(synth_capture.build_device_info()))
        parts = [r for r in self.records if r["type"] in (10, 12) and r["tid"] == 6]
        self.assertEqual([p["type"] for p in parts], [10, 12])
        data = b"".join(bytes.fromhex(p["hex"])[4:] for p in parts)
        self.assertEqual(len(data), start["total"])
        self.assertIn("ILCE-7C".encode("utf-16-le"), data)
        # serial (13 units + NUL) must be masked in the fixture as well
        loc = ptpip.locate_device_info_serial(data)
        self.assertIsNotNone(loc)
        _len_off, count, chars_off = loc
        serial_units = data[chars_off : chars_off + count * 2].decode("utf-16-le").rstrip("\x00")
        self.assertEqual(serial_units, "x" * len(synth_capture.SYNTH_SERIAL))

    def test_truncation(self) -> None:
        _header, records, _issues = pcap2fixture.build_fixture(
            self.redacted, name="t", max_data_bytes=32
        )
        data_rec = next(r for r in records if r["type"] == 10 and r["tid"] == 6)
        self.assertTrue(data_rec.get("trunc"))
        self.assertEqual(data_rec["payloadLen"], 72)
        self.assertEqual(len(bytes.fromhex(data_rec["hex"])), 32)
        self.assertEqual(data_rec["dataLen"], 68)
        small = next(r for r in records if r["type"] == 12 and r["tid"] == 7)
        self.assertNotIn("trunc", small)

    def test_fixture_scan_clean(self) -> None:
        self.assertEqual(pcap2fixture.scan_fixture(self.header, self.records), [])
        text = pcap2fixture.dump_jsonl(self.header, self.records)
        for secret in ("pixel-phone", "SYNTH-SN-0001", "synthetic-user", "aa:bb:cc:dd:ee:ff"):
            self.assertNotIn(secret, text)
        parsed = [json.loads(line) for line in text.splitlines()]
        self.assertEqual(parsed[0]["kind"], "header")
        self.assertEqual(len(parsed), 1 + len(self.records))

    def test_cli_end_to_end(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "synthetic_handshake.pcap"
            red = Path(tmp) / "synthetic_handshake.redacted.pcap"
            fix = Path(tmp) / "synthetic_handshake.jsonl"
            self.assertEqual(synth_capture.main([str(raw), "--quiet"]), 0)
            self.assertEqual(redact_mod.main([str(raw), "-o", str(red), "--quiet"]), 0)
            self.assertEqual(
                pcap2fixture.main(
                    [str(red), "-o", str(fix), "--name", "synthetic_handshake", "--synthetic", "--quiet"]
                ),
                0,
            )
            header, records, issues = pcap2fixture.build_fixture(
                pcapio.read_capture(str(red)), name="synthetic_handshake", synthetic=True
            )
            self.assertEqual(issues, [])
            self.assertEqual(json.loads(fix.read_text(encoding="utf-8").splitlines()[0]), header)
            self.assertEqual(len(records), 33)

            # Fixture conversion must refuse a non-redacted capture.
            bad = Path(tmp) / "raw.jsonl"
            with contextlib.redirect_stderr(io.StringIO()):
                rc = pcap2fixture.main([str(raw), "-o", str(bad), "--quiet"])
            self.assertEqual(rc, 2)
            self.assertFalse(bad.exists())

    def test_cli_help(self) -> None:
        for script in ("redact.py", "pcap2fixture.py", "synth_capture.py"):
            proc = subprocess.run(
                [sys.executable, str(TOOLS_DIR / script), "--help"],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, script)
            self.assertIn("usage", proc.stdout.lower(), script)


if __name__ == "__main__":
    unittest.main()

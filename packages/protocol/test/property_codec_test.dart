import 'dart:io';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('DevicePropCode table', () {
    test('contains 139 unique entries (138 concrete + Undefined sentinel)', () {
      expect(devicePropertyTable, hasLength(139));
      final codes = devicePropertyTable.map((entry) => entry.code).toSet();
      final names = devicePropertyTable.map((entry) => entry.name).toSet();
      expect(codes, hasLength(139));
      expect(names, hasLength(139));
      expect(codes.where((code) => code != 0), hasLength(138));
      expect(devicePropertyTable.first.code, DevicePropCode.undefined);
    });

    test('looks up well-known property codes and names', () {
      expect(DevicePropCode.whiteBalance, 0x5005);
      expect(DevicePropCode.fNumber, 0x5007);
      expect(DevicePropCode.isoSensitivity, 0xD21E);
      expect(DevicePropCode.liveViewStatus, 0xD221);
      expect(DevicePropCode.liveViewUrl, 0xD278);
      expect(DevicePropCode.contentsTransferEnableStatus, 0xD295);
      expect(DevicePropCode.flickerScanEnableStatus, 0xD2BB);

      expect(devicePropertyName(0xD221), 'LiveView Status');
      expect(devicePropertyName(0xD21E), 'ISO Sensitivity');
      expect(devicePropertyDescriptor(0xD278)?.name, 'LiveView URL');
      expect(isKnownDeviceProperty(0x5005), isTrue);
      expect(isKnownDeviceProperty(0x0001), isFalse);
      expect(devicePropertyDescriptor(0x0001), isNull);
      expect(devicePropertyName(0x0001), 'Unknown(0x0001)');
    });

    test('every table entry round-trips through lookup', () {
      for (final entry in devicePropertyTable) {
        expect(devicePropertyDescriptor(entry.code), same(entry));
        expect(devicePropertyName(entry.code), entry.name);
        expect(isKnownDeviceProperty(entry.code), isTrue);
      }
    });
  });

  group('typed property values', () {
    test('round-trips integer scalars at their boundaries', () {
      final cases = <PropertyDataType, List<Object>>{
        PropertyDataType.int8: <Object>[-128, 0, 127],
        PropertyDataType.uint8: <Object>[0, 128, 255],
        PropertyDataType.int16: <Object>[-32768, -1, 32767],
        PropertyDataType.uint16: <Object>[0, 32768, 65535],
        PropertyDataType.int32: <Object>[-2147483648, 0, 2147483647],
        PropertyDataType.uint32: <Object>[0, 2147483648, 4294967295],
      };
      for (final entry in cases.entries) {
        for (final value in entry.value) {
          final bytes = DevicePropertyCodec.encodeSingleValue(
            entry.key,
            value,
          );
          expect(bytes, hasLength(entry.key.byteWidth!));
          final decoded = DevicePropertyCodec.decodeSingleValue(
            bytes,
            entry.key,
          );
          expect(decoded, value, reason: '${entry.key.label} $value');
          expect(decoded, isA<int>());
        }
      }
      expect(
        DevicePropertyCodec.encodeSingleValue(PropertyDataType.int16, -1),
        <int>[0xFF, 0xFF],
      );
    });

    test('uses BigInt for 64/128-bit scalars including full unsigned range',
        () {
      final cases = <PropertyDataType, List<BigInt>>{
        PropertyDataType.int64: <BigInt>[
          -(BigInt.one << 63),
          BigInt.from(-1),
          (BigInt.one << 63) - BigInt.one,
        ],
        PropertyDataType.uint64: <BigInt>[
          BigInt.zero,
          (BigInt.one << 64) - BigInt.one,
        ],
        PropertyDataType.int128: <BigInt>[
          -(BigInt.one << 127),
          BigInt.from(-1),
          (BigInt.one << 127) - BigInt.one,
        ],
        PropertyDataType.uint128: <BigInt>[
          BigInt.zero,
          (BigInt.one << 128) - BigInt.one,
        ],
      };
      for (final entry in cases.entries) {
        for (final value in entry.value) {
          final bytes = DevicePropertyCodec.encodeSingleValue(
            entry.key,
            value,
          );
          expect(bytes, hasLength(entry.key.byteWidth!));
          final decoded = DevicePropertyCodec.decodeSingleValue(
            bytes,
            entry.key,
          );
          expect(decoded, isA<BigInt>());
          expect(decoded, value, reason: '${entry.key.label} $value');
        }
      }
      expect(
        DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.uint64,
          BigInt.one,
        ),
        <int>[1, 0, 0, 0, 0, 0, 0, 0],
      );
    });

    test('round-trips array data types', () {
      final cases = <PropertyDataType, List<Object>>{
        PropertyDataType.aint8: <Object>[-1, 0, 127],
        PropertyDataType.auint8: <Object>[0, 255],
        PropertyDataType.aint16: <Object>[-32768, 32767],
        PropertyDataType.auint16: <Object>[0, 65535],
        PropertyDataType.aint32: <Object>[-2147483648, 2147483647],
        PropertyDataType.auint32: <Object>[0, 4294967295],
        PropertyDataType.aint64: <Object>[BigInt.from(-1), BigInt.from(42)],
        PropertyDataType.auint64: <Object>[BigInt.from(4294967296)],
        PropertyDataType.aint128: <Object>[-(BigInt.one << 100)],
        PropertyDataType.auint128: <Object>[BigInt.one << 127],
      };
      for (final entry in cases.entries) {
        final bytes = DevicePropertyCodec.encodeSingleValue(
          entry.key,
          entry.value,
        );
        final decoded = DevicePropertyCodec.decodeSingleValue(
          bytes,
          entry.key,
        );
        expect(decoded, entry.value, reason: entry.key.label);
        expect(decoded, isA<List<Object>>());
      }
      final empty = DevicePropertyCodec.encodeSingleValue(
        PropertyDataType.auint16,
        const <Object>[],
      );
      expect(empty, <int>[0, 0, 0, 0]);
      expect(
        DevicePropertyCodec.decodeSingleValue(
          empty,
          PropertyDataType.auint16,
        ),
        isEmpty,
      );
    });

    test('round-trips PTP strings including unicode and empty strings', () {
      for (final value in <String>['', 'AWB', '白平衡', 'ILCE-7C / A7C']) {
        final bytes = DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.string,
          value,
        );
        final decoded = DevicePropertyCodec.decodeSingleValue(
          bytes,
          PropertyDataType.string,
        );
        expect(decoded, value);
      }
      final encoded = DevicePropertyCodec.encodeSingleValue(
        PropertyDataType.string,
        'AWB',
      );
      expect(encoded, <int>[4, 0x41, 0, 0x57, 0, 0x42, 0, 0, 0]);
    });

    test('rejects out-of-range, wrong-typed and oversized values', () {
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.uint8,
          256,
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.int8,
          -129,
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.uint64,
          BigInt.one << 64,
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.uint16,
          '12',
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.uint16,
          <Object>[1, 2],
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.auint16,
          1,
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => DevicePropertyCodec.encodeSingleValue(
          PropertyDataType.string,
          'x' * 255,
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => PropertyDataType.fromCode(0x7777),
        throwsA(isA<ProtocolFormatException>()),
      );
    });

    test('decodeSingleValue rejects trailing bytes', () {
      expect(
        () => DevicePropertyCodec.decodeSingleValue(
          Uint8List.fromList(<int>[1, 2, 3]),
          PropertyDataType.uint16,
        ),
        throwsA(isA<ProtocolFormatException>()),
      );
    });
  });

  group('DevicePropertyRecord', () {
    test('encodes the minimal None-form record byte for byte', () {
      const record = DevicePropertyRecord(
        code: DevicePropCode.liveViewStatus,
        dataType: PropertyDataType.uint16,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 0,
        currentValue: 1,
      );
      expect(
        record.encode(),
        <int>[0x21, 0xD2, 0x04, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00],
      );
      expect(record.isWritable, isTrue);
      expect(record.currentInt, 1);
      expect(
        record.describe(),
        '0xD221 LiveView Status = 1 [UINT16, GetSet, True]',
      );
    });

    test('round-trips Range and Enumeration forms', () {
      const range = DevicePropertyRecord(
        code: DevicePropCode.exposureBiasCompensation,
        dataType: PropertyDataType.int32,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 0,
        currentValue: -30,
        formFlag: PropertyFormFlag.range,
        form: PropertyRange(min: -300, max: 300, step: 10),
      );
      final decodedRange = DevicePropertyRecord.decode(
        ByteReader(range.encode()),
      );
      expect(decodedRange.formFlag, PropertyFormFlag.range);
      final rangeForm = decodedRange.form as PropertyRange;
      expect(rangeForm.min, -300);
      expect(rangeForm.max, 300);
      expect(rangeForm.step, 10);
      expect(decodedRange.currentValue, -30);
      expect(
        decodedRange.describe(),
        '0x5010 Exposure Bias Compensation = -30 '
        '[INT32, GetSet, True, range -300..300 step 10]',
      );

      final enumeration = DevicePropertyRecord(
        code: DevicePropCode.isoSensitivity,
        dataType: PropertyDataType.uint16,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 100,
        currentValue: 200,
        formFlag: PropertyFormFlag.enumeration,
        form: PropertyEnumeration(
          setValues: const <Object>[100, 200, 400, 800],
          getSetValues: const <Object>[100, 200, 400, 800, 1600],
        ),
      );
      final decodedEnum = DevicePropertyRecord.decode(
        ByteReader(enumeration.encode()),
      );
      final enumForm = decodedEnum.form as PropertyEnumeration;
      expect(enumForm.setValues, <Object>[100, 200, 400, 800]);
      expect(enumForm.getSetValues, <Object>[100, 200, 400, 800, 1600]);
      expect(decodedEnum.currentInt, 200);
      expect(
        decodedEnum.describe(),
        '0xD21E ISO Sensitivity = 200 [UINT16, GetSet, True, enum 4/5]',
      );
    });

    test('round-trips string values and non-payload form flags', () {
      const url = 'http://192.168.122.1:60152/liveviewstream';
      const record = DevicePropertyRecord(
        code: DevicePropCode.liveViewUrl,
        dataType: PropertyDataType.string,
        getSet: PropertyGetSet.read,
        isEnable: PropertyEnableStatus.displayOnly,
        defaultValue: url,
        currentValue: url,
        formFlag: PropertyFormFlag.longString,
      );
      final decoded = DevicePropertyRecord.decode(
        ByteReader(record.encode()),
      );
      expect(decoded.dataType, PropertyDataType.string);
      expect(decoded.currentString, url);
      expect(decoded.isWritable, isFalse);
      expect(decoded.formFlag, PropertyFormFlag.longString);
      expect(decoded.form, isNull);
      expect(decoded.describe(), contains('form LongString'));
    });

    test('supports array-valued records', () {
      const record = DevicePropertyRecord(
        code: DevicePropCode.liveViewAreaXY,
        dataType: PropertyDataType.aint16,
        getSet: PropertyGetSet.read,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: <int>[0, 0, 640, 480],
        currentValue: <int>[2, 4, 100, 200],
      );
      final decoded = DevicePropertyRecord.decode(
        ByteReader(record.encode()),
      );
      expect(decoded.currentValue, <Object>[2, 4, 100, 200]);
      expect(decoded.defaultValue, <Object>[0, 0, 640, 480]);
    });

    test('rejects malformed records and inconsistent form payloads', () {
      expect(
        () => DevicePropertyRecord.decode(ByteReader(Uint8List(3))),
        throwsA(isA<ProtocolFormatException>()),
      );

      // Unknown data type.
      final badType = (ByteWriter()
            ..u16(0xD221)
            ..u16(0x7777)
            ..u8(1)
            ..u8(1)
            ..bytes(<int>[0, 0, 1, 0, 0]))
          .toBytes();
      expect(
        () => DevicePropertyRecord.decode(ByteReader(badType)),
        throwsA(isA<ProtocolFormatException>()),
      );

      // Enumeration declares more entries than bytes available.
      final badEnum = (ByteWriter()
            ..u16(0xD21E)
            ..u16(PropertyDataType.uint16.code)
            ..u8(1)
            ..u8(1)
            ..u16(100)
            ..u16(200)
            ..u8(PropertyFormFlag.enumeration.code)
            ..u16(1000)
            ..u16(100))
          .toBytes();
      expect(
        () => DevicePropertyRecord.decode(ByteReader(badEnum)),
        throwsA(isA<ProtocolFormatException>()),
      );

      const noForm = DevicePropertyRecord(
        code: DevicePropCode.liveViewStatus,
        dataType: PropertyDataType.uint16,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 0,
        currentValue: 1,
        formFlag: PropertyFormFlag.range,
      );
      expect(
        () => noForm.encode(),
        throwsA(isA<ProtocolFormatException>()),
      );

      final wrongForm = DevicePropertyRecord(
        code: DevicePropCode.liveViewStatus,
        dataType: PropertyDataType.uint16,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 0,
        currentValue: 1,
        formFlag: PropertyFormFlag.range,
        form: PropertyEnumeration(
          setValues: <Object>[0, 1],
          getSetValues: <Object>[0, 1],
        ),
      );
      expect(
        () => wrongForm.encode(),
        throwsA(isA<ProtocolFormatException>()),
      );
    });
  });

  group('datasets and property sets', () {
    List<DevicePropertyRecord> sampleRecords() => <DevicePropertyRecord>[
          DevicePropertyRecord(
            code: DevicePropCode.isoSensitivity,
            dataType: PropertyDataType.uint16,
            getSet: PropertyGetSet.readWrite,
            isEnable: PropertyEnableStatus.enabled,
            defaultValue: 100,
            currentValue: 200,
            formFlag: PropertyFormFlag.enumeration,
            form: PropertyEnumeration(
              setValues: const <Object>[100, 200, 400, 800],
              getSetValues: const <Object>[100, 200, 400, 800],
            ),
          ),
          const DevicePropertyRecord(
            code: DevicePropCode.liveViewStatus,
            dataType: PropertyDataType.uint16,
            getSet: PropertyGetSet.readWrite,
            isEnable: PropertyEnableStatus.enabled,
            defaultValue: 0,
            currentValue: 1,
          ),
          const DevicePropertyRecord(
            code: DevicePropCode.liveViewUrl,
            dataType: PropertyDataType.string,
            getSet: PropertyGetSet.read,
            isEnable: PropertyEnableStatus.enabled,
            defaultValue: 'http://192.168.122.1/live',
            currentValue: 'http://192.168.122.1/live',
          ),
          const DevicePropertyRecord(
            code: DevicePropCode.exposureBiasCompensation,
            dataType: PropertyDataType.int32,
            getSet: PropertyGetSet.readWrite,
            isEnable: PropertyEnableStatus.enabled,
            defaultValue: 0,
            currentValue: 0,
            formFlag: PropertyFormFlag.range,
            form: PropertyRange(min: -300, max: 300, step: 10),
          ),
        ];

    test('round-trips concatenated records with the 8-byte dataset header', () {
      final records = sampleRecords();
      final encoded = DevicePropertyCodec.encode(records);
      // u32 recordCount + u32 reserved (0).
      expect(encoded.sublist(0, 8), <int>[4, 0, 0, 0, 0, 0, 0, 0]);
      final decoded = DevicePropertyCodec.decode(encoded);
      expect(decoded, hasLength(4));
      expect(decoded.map((r) => r.code).toList(), <int>[
        DevicePropCode.isoSensitivity,
        DevicePropCode.liveViewStatus,
        DevicePropCode.liveViewUrl,
        DevicePropCode.exposureBiasCompensation,
      ]);
      expect(decoded[2].currentString, 'http://192.168.122.1/live');
      expect(DevicePropertyCodec.encode(decoded), encoded);

      final empty = DevicePropertyCodec.encode(const <DevicePropertyRecord>[]);
      expect(empty, hasLength(DevicePropertyCodec.headerSize));
      expect(DevicePropertyCodec.decode(empty), isEmpty);
    });

    test('rejects a payload shorter than the header', () {
      expect(
        () => DevicePropertyCodec.decode(Uint8List.fromList(<int>[1, 0, 0])),
        throwsA(
          isA<ProtocolFormatException>().having(
            (e) => e.message,
            'message',
            contains('shorter than header'),
          ),
        ),
      );
    });

    test('rejects a record count that disagrees with the body', () {
      final encoded = DevicePropertyCodec.encode(sampleRecords().take(1));
      final lying = Uint8List.fromList(encoded)..[0] = 2;
      expect(
        () => DevicePropertyCodec.decode(lying),
        throwsA(
          isA<ProtocolFormatException>().having(
            (e) => e.message,
            'message',
            contains('declares 2 records, decoded 1'),
          ),
        ),
      );
    });

    test('decodes the real ILCE-7C firmware 2.03 dump (97 records)', () {
      final payload =
          File('test/fixtures/a7c_2.03_properties.bin').readAsBytesSync();
      expect(payload, hasLength(3626));
      final records = DevicePropertyCodec.decode(payload);
      expect(records, hasLength(97));
      expect(records.map((r) => r.code).toSet(), hasLength(97));
      expect(records.map((r) => r.formFlag).toSet(), <PropertyFormFlag>{
        PropertyFormFlag.none,
        PropertyFormFlag.range,
        PropertyFormFlag.enumeration,
      });

      final set = DevicePropertySet(records);
      expect(set.writableCount, 31); // GetSet+True (GetSet 48, enabled 49)
      expect(set.intValue(DevicePropCode.liveViewStatus), 1);
      expect(set[DevicePropCode.liveViewStatus]!.isWritable, isFalse);
      expect(set.intValue(DevicePropCode.movieRecordingState), 0);
      expect(set.intValue(DevicePropCode.contentsTransferEnableStatus), 0);
      expect(set.intValue(DevicePropCode.isoSensitivity), 0xFFFFFF);
      expect(set.intValue(DevicePropCode.fNumber), 280);
      expect(set.intValue(DevicePropCode.stillCaptureMode), 1);
      expect(
        set.stringValue(DevicePropCode.liveViewUrl),
        startsWith('http://192.168.122.1:60152/liveviewstream'),
      );
      final iso = set[DevicePropCode.isoSensitivity]!;
      expect(iso.dataType, PropertyDataType.uint32);
      expect(iso.form, isA<PropertyEnumeration>());
      final isoEnum = iso.form! as PropertyEnumeration;
      expect(isoEnum.setValues, hasLength(38));
      expect(isoEnum.getSetValues, hasLength(38));
      final exposureBias = set[DevicePropCode.exposureBiasCompensation]!;
      expect(exposureBias.dataType, PropertyDataType.int16);
      expect(
          (exposureBias.form! as PropertyEnumeration).setValues, hasLength(31));

      expect(DevicePropertyCodec.encode(records), payload);
    });

    test('reports the byte offset of a broken trailing record', () {
      final good = DevicePropertyCodec.encode(sampleRecords().take(1));
      final broken = Uint8List.fromList(<int>[...good, 1, 2, 3]);
      expect(
        () => DevicePropertyCodec.decode(broken),
        throwsA(
          isA<ProtocolFormatException>().having(
            (e) => e.message,
            'message',
            contains('property record at byte ${good.length}'),
          ),
        ),
      );
    });

    test('DevicePropertySet indexes, merges and formats values', () {
      final set = DevicePropertySet.decode(
        DevicePropertyCodec.encode(sampleRecords()),
      );
      expect(set.length, 4);
      expect(set.codes, <int>[
        DevicePropCode.isoSensitivity,
        DevicePropCode.liveViewStatus,
        DevicePropCode.liveViewUrl,
        DevicePropCode.exposureBiasCompensation,
      ]);
      expect(set.intValue(DevicePropCode.isoSensitivity), 200);
      expect(set.intValue(DevicePropCode.liveViewStatus), 1);
      expect(
        set.stringValue(DevicePropCode.liveViewUrl),
        'http://192.168.122.1/live',
      );
      expect(set.writableCount, 3);
      expect(set.contains(0xEEEE), isFalse);
      expect(set[0x1234], isNull);

      final update = DevicePropertyRecord(
        code: DevicePropCode.isoSensitivity,
        dataType: PropertyDataType.uint16,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 100,
        currentValue: 400,
        formFlag: PropertyFormFlag.enumeration,
        form: PropertyEnumeration(
          setValues: const <Object>[100, 200, 400, 800],
          getSetValues: const <Object>[100, 200, 400, 800],
        ),
      );
      expect(set.merge(<DevicePropertyRecord>[update]), 1);
      expect(set.length, 4);
      expect(set.intValue(DevicePropCode.isoSensitivity), 400);

      final incoming = DevicePropertyCodec.encode(<DevicePropertyRecord>[
        const DevicePropertyRecord(
          code: DevicePropCode.batteryLevelIndicator,
          dataType: PropertyDataType.uint8,
          getSet: PropertyGetSet.read,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 0,
          currentValue: 87,
        ),
      ]);
      expect(set.mergeEncoded(incoming), 1);
      expect(set.length, 5);
      expect(set.intValue(DevicePropCode.batteryLevelIndicator), 87);
      expect(set[DevicePropCode.batteryLevelIndicator]?.name,
          'Battery Level Indicator');

      set.clear();
      expect(set.isEmpty, isTrue);
    });
  });
}

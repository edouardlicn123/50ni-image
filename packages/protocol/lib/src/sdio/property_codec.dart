import 'dart:typed_data';

import '../model/device_property_code.dart';
import '../packet/frame.dart';
import '../packet/packets.dart';

/// `EnumDataType` for device property values
/// (see `docs/spec/05-device-properties.md` §3.1).
enum PropertyDataType {
  undefined(0x0000, 'Undefined'),
  int8(0x0001, 'INT8'),
  uint8(0x0002, 'UINT8'),
  int16(0x0003, 'INT16'),
  uint16(0x0004, 'UINT16'),
  int32(0x0005, 'INT32'),
  uint32(0x0006, 'UINT32'),
  int64(0x0007, 'INT64'),
  uint64(0x0008, 'UINT64'),
  int128(0x0009, 'INT128'),
  uint128(0x000A, 'UINT128'),
  aint8(0x4001, 'AINT8'),
  auint8(0x4002, 'AUINT8'),
  aint16(0x4003, 'AINT16'),
  auint16(0x4004, 'AUINT16'),
  aint32(0x4005, 'AINT32'),
  auint32(0x4006, 'AUINT32'),
  aint64(0x4007, 'AINT64'),
  auint64(0x4008, 'AUINT64'),
  aint128(0x4009, 'AINT128'),
  auint128(0x400A, 'AUINT128'),
  string(0xFFFF, 'STR');

  const PropertyDataType(this.code, this.label);

  final int code;
  final String label;

  static PropertyDataType fromCode(int code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    throw ProtocolFormatException(
      'unsupported property data type 0x${code.toRadixString(16)}',
    );
  }

  bool get isString => this == PropertyDataType.string;

  bool get isArray => code >= 0x4001 && code <= 0x400A;

  /// Element type for array types, otherwise `null`.
  PropertyDataType? get elementType => switch (code) {
        0x4001 => PropertyDataType.int8,
        0x4002 => PropertyDataType.uint8,
        0x4003 => PropertyDataType.int16,
        0x4004 => PropertyDataType.uint16,
        0x4005 => PropertyDataType.int32,
        0x4006 => PropertyDataType.uint32,
        0x4007 => PropertyDataType.int64,
        0x4008 => PropertyDataType.uint64,
        0x4009 => PropertyDataType.int128,
        0x400A => PropertyDataType.uint128,
        _ => null,
      };

  /// Width of one scalar value in bytes; `null` for STR.
  int? get byteWidth {
    if (isString) return null;
    if (isArray) return elementType!.byteWidth;
    return switch (this) {
      PropertyDataType.int8 || PropertyDataType.uint8 => 1,
      PropertyDataType.int16 || PropertyDataType.uint16 => 2,
      PropertyDataType.int32 || PropertyDataType.uint32 => 4,
      PropertyDataType.int64 || PropertyDataType.uint64 => 8,
      PropertyDataType.int128 || PropertyDataType.uint128 => 16,
      _ => throw ProtocolFormatException('data type $label has no width'),
    };
  }

  bool get _signed => switch (this) {
        PropertyDataType.int8 ||
        PropertyDataType.int16 ||
        PropertyDataType.int32 ||
        PropertyDataType.int64 ||
        PropertyDataType.int128 =>
          true,
        _ => false,
      };

  int get _bits => byteWidth! * 8;
}

/// `EnumGetSet` (read/write capability of a property).
enum PropertyGetSet {
  read(0, 'Get'),
  readWrite(1, 'GetSet'),
  undefined(2, 'Undefined');

  const PropertyGetSet(this.code, this.label);

  final int code;
  final String label;

  static PropertyGetSet fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    throw ProtocolFormatException('invalid EnumGetSet value $code');
  }
}

/// `EnumIsEnable` (current availability of a property).
enum PropertyEnableStatus {
  disabled(0, 'False'),
  enabled(1, 'True'),
  displayOnly(2, 'DispOnly'),
  undefined(3, 'Undefined');

  const PropertyEnableStatus(this.code, this.label);

  final int code;
  final String label;

  static PropertyEnableStatus fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    throw ProtocolFormatException('invalid EnumIsEnable value $code');
  }
}

/// `EnumFormFlag` (constraint form following each property record).
enum PropertyFormFlag {
  none(0, 'None'),
  range(1, 'Range'),
  enumeration(2, 'Enumeration'),
  dateTime(3, 'DateTime'),
  fixedLengthArray(4, 'FixedLengthArray'),
  regularExpression(5, 'RegularExpression'),
  byteArray(6, 'ByteArray'),
  undefined(254, 'Undefined'),
  longString(255, 'LongString');

  const PropertyFormFlag(this.code, this.label);

  final int code;
  final String label;

  static PropertyFormFlag fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    throw ProtocolFormatException('invalid EnumFormFlag value $code');
  }
}

/// Constraint payload attached to a [DevicePropertyRecord].
sealed class PropertyForm {
  const PropertyForm();

  PropertyFormFlag get flag;
}

/// `Range` form: minimum, maximum and step, all typed like the property.
final class PropertyRange extends PropertyForm {
  const PropertyRange({
    required this.min,
    required this.max,
    required this.step,
  });

  final Object min;
  final Object max;
  final Object step;

  @override
  PropertyFormFlag get flag => PropertyFormFlag.range;

  @override
  String toString() => 'PropertyRange($min..$max step $step)';
}

/// `Enumeration` form: allowed values (set) and readable values (get-set).
final class PropertyEnumeration extends PropertyForm {
  PropertyEnumeration({
    required Iterable<Object> setValues,
    required Iterable<Object> getSetValues,
  })  : setValues = List<Object>.unmodifiable(setValues),
        getSetValues = List<Object>.unmodifiable(getSetValues);

  final List<Object> setValues;
  final List<Object> getSetValues;

  @override
  PropertyFormFlag get flag => PropertyFormFlag.enumeration;

  @override
  String toString() =>
      'PropertyEnumeration(set: $setValues, getSet: $getSetValues)';
}

/// One property record in an `SDIO_GetAllExtDevicePropInfo (0x9209)` dataset.
///
/// Layout (all little-endian):
/// `u16 code + u16 dataType + u8 getSet + u8 isEnable
///  + defaultValue + currentValue + u8 formFlag (+ form payload)`.
///
/// Value representation:
/// - INT8..INT32 / UINT8..UINT32 -> `int`
/// - INT64 / UINT64 / INT128 / UINT128 -> `BigInt`
/// - STR -> `String`
/// - array types -> `List<Object>` of the element representation
class DevicePropertyRecord {
  const DevicePropertyRecord({
    required this.code,
    required this.dataType,
    required this.getSet,
    required this.isEnable,
    required this.defaultValue,
    required this.currentValue,
    this.formFlag = PropertyFormFlag.none,
    this.form,
  });

  final int code;
  final PropertyDataType dataType;
  final PropertyGetSet getSet;
  final PropertyEnableStatus isEnable;
  final Object defaultValue;
  final Object currentValue;
  final PropertyFormFlag formFlag;

  /// Constraint payload for [PropertyFormFlag.range] / `.enumeration`.
  final PropertyForm? form;

  String get name => devicePropertyName(code);

  /// Writable only when the camera grants GetSet and currently enables it.
  ///
  /// This mirrors the capability probe used by the UI: `DisplayOnly` records
  /// (for example the A7C `0x500E Exposure Program Mode` in the 2.03 golden
  /// dump) stay read-only because the camera reports them as display-only.
  bool get isWritable =>
      getSet == PropertyGetSet.readWrite &&
      isEnable == PropertyEnableStatus.enabled;

  /// Human-readable reason why writes are disallowed right now, or `null`
  /// when the record is writable.
  String? get writeBlockReason {
    if (getSet != PropertyGetSet.readWrite) {
      return '属性为只读（GetSet=${getSet.label}）';
    }
    switch (isEnable) {
      case PropertyEnableStatus.enabled:
        return null;
      case PropertyEnableStatus.disabled:
        return '相机当前禁用该属性（False）';
      case PropertyEnableStatus.displayOnly:
        return '相机当前仅显示该属性（DispOnly），不可修改';
      case PropertyEnableStatus.undefined:
        return '相机上报的属性可用状态未知（Undefined）';
    }
  }

  /// Values a UI may offer for writing, derived from the form (Range expanded
  /// with a 256-value guard, Enumeration set list). Empty when no form is
  /// reported.
  List<Object> get selectableValues {
    final valueForm = form;
    if (valueForm is PropertyEnumeration) {
      final source =
          valueForm.setValues.isNotEmpty ? valueForm.setValues : valueForm.getSetValues;
      final seen = <String>{};
      final out = <Object>[];
      for (final value in source) {
        if (seen.add('${value.runtimeType}:$value')) out.add(value);
      }
      return out;
    }
    if (valueForm is PropertyRange) {
      final BigInt min;
      final BigInt max;
      final BigInt step;
      try {
        min = _asBigInt(valueForm.min, 'range min');
        max = _asBigInt(valueForm.max, 'range max');
        step = _asBigInt(valueForm.step, 'range step');
      } on ProtocolFormatException {
        return const <Object>[];
      }
      if (step <= BigInt.zero || max < min) return const <Object>[];
      final emitBigInt = valueForm.min is BigInt || valueForm.max is BigInt;
      final out = <Object>[];
      var v = min;
      var guard = 0;
      while (v <= max && guard < 256) {
        out.add(emitBigInt ? v : v.toInt());
        v += step;
        guard++;
      }
      return out;
    }
    return const <Object>[];
  }

  /// Validates [value] against the write capability, data type and Range /
  /// Enumeration form. Returns a human-readable reason, or `null` when the
  /// value can be sent to `SDIO_SetExtDevicePropValue (0x9205)`.
  String? validateWrite(Object value) {
    final blocked = writeBlockReason;
    if (blocked != null) return blocked;
    if (dataType.isString) {
      if (value is! String) return '值类型应为字符串（${dataType.label}）';
      if (value.codeUnits.length > 254) return '字符串超过 254 个 UTF-16 单元';
      return null;
    }
    if (dataType.isArray) {
      if (value is! Iterable) return '值类型应为数组（${dataType.label}）';
      try {
        encodePropertyValue(ByteWriter(), dataType, value);
      } on ProtocolFormatException catch (e) {
        return e.message;
      }
      return null;
    }
    final int? intValue = value is int ? value : null;
    final BigInt? numeric = intValue != null
        ? BigInt.from(intValue)
        : (value is BigInt ? value : null);
    if (numeric == null) return '值类型应为整数（${dataType.label}）';
    final valueForm = form;
    if (valueForm is PropertyRange) {
      final BigInt min;
      final BigInt max;
      final BigInt step;
      try {
        min = _asBigInt(valueForm.min, 'range min');
        max = _asBigInt(valueForm.max, 'range max');
        step = _asBigInt(valueForm.step, 'range step');
      } on ProtocolFormatException catch (e) {
        return '属性范围无效：${e.message}';
      }
      if (numeric < min || numeric > max) {
        return '值超出范围（$min..$max）';
      }
      if (step > BigInt.zero && (numeric - min) % step != BigInt.zero) {
        return '值不符合步进（步长 $step）';
      }
    } else if (valueForm is PropertyEnumeration) {
      final allowed =
          valueForm.setValues.isNotEmpty ? valueForm.setValues : valueForm.getSetValues;
      if (allowed.isNotEmpty) {
        final matched = allowed.any((candidate) {
          if (candidate is int && intValue != null) return candidate == intValue;
          if (candidate is BigInt) return candidate == numeric;
          if (candidate is int) return BigInt.from(candidate) == numeric;
          return false;
        });
        if (!matched) return '值不在相机上报的可选值内';
      }
    }
    try {
      encodePropertyValue(ByteWriter(), dataType, value);
    } on ProtocolFormatException catch (e) {
      return e.message;
    }
    return null;
  }

  /// Current value as `int` when it is a plain integer value.
  int? get currentInt => currentValue is int ? currentValue as int : null;

  /// Current value as `String` when the property type is STR.
  String? get currentString =>
      currentValue is String ? currentValue as String : null;

  /// Encodes this record (payload only, no frame header).
  Uint8List encode() {
    final w = ByteWriter()
      ..u16(code)
      ..u16(dataType.code)
      ..u8(getSet.code)
      ..u8(isEnable.code);
    encodePropertyValue(w, dataType, defaultValue, 'default value');
    encodePropertyValue(w, dataType, currentValue, 'current value');
    w.u8(formFlag.code);

    final valueForm = form;
    if (formFlag == PropertyFormFlag.range) {
      if (valueForm is! PropertyRange) {
        throw ProtocolFormatException(
          'property 0x${code.toRadixString(16)} has Range form flag but no '
          'PropertyRange',
        );
      }
      encodePropertyValue(w, dataType, valueForm.min, 'range min');
      encodePropertyValue(w, dataType, valueForm.max, 'range max');
      encodePropertyValue(w, dataType, valueForm.step, 'range step');
    } else if (formFlag == PropertyFormFlag.enumeration) {
      if (valueForm is! PropertyEnumeration) {
        throw ProtocolFormatException(
          'property 0x${code.toRadixString(16)} has Enumeration form flag but '
          'no PropertyEnumeration',
        );
      }
      _writeCountedValues(w, dataType, valueForm.setValues, 'set values');
      _writeCountedValues(
        w,
        dataType,
        valueForm.getSetValues,
        'get-set values',
      );
    } else if (valueForm != null) {
      throw ProtocolFormatException(
        'property 0x${code.toRadixString(16)} has form payload '
        '${valueForm.runtimeType} for form flag ${formFlag.label}',
      );
    }
    return w.toBytes();
  }

  /// Decodes one record from [reader], advancing past its last byte.
  static DevicePropertyRecord decode(ByteReader reader) {
    final start = reader.offset;
    final code = reader.u16('property code');
    final dataType = PropertyDataType.fromCode(
      reader.u16('property data type (0x${code.toRadixString(16)})'),
    );
    final getSet = PropertyGetSet.fromCode(reader.u8('property get/set'));
    final isEnable = PropertyEnableStatus.fromCode(
      reader.u8('property enable status'),
    );
    final defaultValue = decodePropertyValue(
      reader,
      dataType,
      'property 0x${code.toRadixString(16)} default value',
    );
    final currentValue = decodePropertyValue(
      reader,
      dataType,
      'property 0x${code.toRadixString(16)} current value',
    );
    final formFlag = PropertyFormFlag.fromCode(
      reader.u8('property 0x${code.toRadixString(16)} form flag'),
    );

    PropertyForm? form;
    if (formFlag == PropertyFormFlag.range) {
      form = PropertyRange(
        min: decodePropertyValue(reader, dataType, 'range min'),
        max: decodePropertyValue(reader, dataType, 'range max'),
        step: decodePropertyValue(reader, dataType, 'range step'),
      );
    } else if (formFlag == PropertyFormFlag.enumeration) {
      final setCount = reader.u16('set value count');
      _checkCount(reader, setCount, dataType, 'set values');
      final setValues = <Object>[
        for (var i = 0; i < setCount; i++)
          decodePropertyValue(reader, dataType, 'set value[$i]'),
      ];
      final getSetCount = reader.u16('get-set value count');
      _checkCount(reader, getSetCount, dataType, 'get-set values');
      final getSetValues = <Object>[
        for (var i = 0; i < getSetCount; i++)
          decodePropertyValue(reader, dataType, 'get-set value[$i]'),
      ];
      form = PropertyEnumeration(
        setValues: setValues,
        getSetValues: getSetValues,
      );
    }

    if (reader.offset <= start) {
      throw ProtocolFormatException('property record made no progress');
    }
    return DevicePropertyRecord(
      code: code,
      dataType: dataType,
      getSet: getSet,
      isEnable: isEnable,
      defaultValue: defaultValue,
      currentValue: currentValue,
      formFlag: formFlag,
      form: form,
    );
  }

  /// Compact one-line description for logs and the probe screen.
  String describe() {
    final buffer = StringBuffer()
      ..write('0x${code.toRadixString(16).padLeft(4, '0').toUpperCase()} ')
      ..write(name)
      ..write(' = ')
      ..write(_formatValue(currentValue))
      ..write(' [')
      ..write(dataType.label)
      ..write(', ')
      ..write(getSet.label)
      ..write(', ')
      ..write(isEnable.label);
    final valueForm = form;
    if (valueForm is PropertyRange) {
      buffer
        ..write(', range ')
        ..write(_formatValue(valueForm.min))
        ..write('..')
        ..write(_formatValue(valueForm.max))
        ..write(' step ')
        ..write(_formatValue(valueForm.step));
    } else if (valueForm is PropertyEnumeration) {
      buffer
        ..write(', enum ')
        ..write(valueForm.setValues.length)
        ..write('/')
        ..write(valueForm.getSetValues.length);
    } else if (formFlag != PropertyFormFlag.none) {
      buffer
        ..write(', form ')
        ..write(formFlag.label);
    }
    buffer.write(']');
    return buffer.toString();
  }

  @override
  String toString() => 'DevicePropertyRecord(${describe()})';
}

/// Codec for `SDIO_GetAllExtDevicePropInfo (0x9209)` datasets and
/// `SDIO_SetExtDevicePropValue (0x9205)` values.
abstract final class DevicePropertyCodec {
  /// Size of the dataset header: `u32 recordCount` + `u32 reserved`.
  static const int headerSize = 8;

  /// Decodes a full DataIn payload: an 8-byte header (`u32 recordCount`,
  /// `u32 reserved/0`) followed by [recordCount] concatenated records.
  ///
  /// Observing ILCE-7C firmware 2.03: 3626B = header `97, 0` + 97 records.
  static List<DevicePropertyRecord> decode(Uint8List payload) {
    if (payload.length < headerSize) {
      throw ProtocolFormatException(
        'property dataset shorter than header '
        '(${payload.length}B, need ${headerSize}B)',
      );
    }
    final reader = ByteReader(payload);
    final declaredCount = reader.u32('property count');
    reader.u32('property header reserved');
    final records = <DevicePropertyRecord>[];
    while (reader.remaining > 0) {
      final recordStart = reader.offset;
      try {
        records.add(DevicePropertyRecord.decode(reader));
      } on ProtocolFormatException catch (e) {
        throw ProtocolFormatException(
          'property record at byte $recordStart: ${e.message}',
          offset: recordStart,
        );
      }
    }
    if (records.length != declaredCount) {
      throw ProtocolFormatException(
        'property dataset declares $declaredCount records, '
        'decoded ${records.length}',
      );
    }
    return List<DevicePropertyRecord>.unmodifiable(records);
  }

  /// Encodes records into a DataIn payload (8-byte header + records).
  static Uint8List encode(Iterable<DevicePropertyRecord> records) {
    final list = records.toList(growable: false);
    final w = ByteWriter()
      ..u32(list.length)
      ..u32(0);
    for (final record in list) {
      w.bytes(record.encode());
    }
    return w.toBytes();
  }

  /// Decodes one typed value (scalar, string or array) from [reader].
  static Object decodeValue(
    ByteReader reader,
    PropertyDataType type, [
    String what = 'property value',
  ]) =>
      decodePropertyValue(reader, type, what);

  /// Encodes one typed value (scalar, string or array) into [writer].
  static void encodeValue(
    ByteWriter writer,
    PropertyDataType type,
    Object value, [
    String what = 'property value',
  ]) =>
      encodePropertyValue(writer, type, value, what);

  /// Encodes a single value for `SDIO_SetExtDevicePropValue (0x9205)`.
  static Uint8List encodeSingleValue(
    PropertyDataType type,
    Object value,
  ) {
    final w = ByteWriter();
    encodePropertyValue(w, type, value);
    return w.toBytes();
  }

  /// Decodes a single `0x9205` value for [type].
  static Object decodeSingleValue(
    Uint8List payload,
    PropertyDataType type,
  ) {
    final reader = ByteReader(payload);
    final value = decodePropertyValue(reader, type);
    reader.expectEnd('property value');
    return value;
  }
}

/// Ordered cache of device properties keyed by property code.
///
/// Initial fill comes from a `SDIO_GetAllExtDevicePropInfo [0]` dataset;
/// incremental refreshes (`[1]` after `0xC203`) merge records by code.
class DevicePropertySet {
  DevicePropertySet([
    Iterable<DevicePropertyRecord> records = const <DevicePropertyRecord>[],
  ]) {
    merge(records);
  }

  factory DevicePropertySet.decode(Uint8List payload) =>
      DevicePropertySet(DevicePropertyCodec.decode(payload));

  final Map<int, DevicePropertyRecord> _records = <int, DevicePropertyRecord>{};

  int get length => _records.length;

  bool get isEmpty => _records.isEmpty;

  bool get isNotEmpty => _records.isNotEmpty;

  int get writableCount =>
      _records.values.where((record) => record.isWritable).length;

  DevicePropertyRecord? operator [](int code) => _records[code];

  DevicePropertyRecord? byCode(int code) => _records[code];

  bool contains(int code) => _records.containsKey(code);

  List<int> get codes => List<int>.unmodifiable(_records.keys);

  List<DevicePropertyRecord> get records =>
      List<DevicePropertyRecord>.unmodifiable(_records.values);

  int? intValue(int code) => _records[code]?.currentInt;

  String? stringValue(int code) => _records[code]?.currentString;

  /// Merges [incoming] records by code (last write wins) and returns how many
  /// records were merged.
  int merge(Iterable<DevicePropertyRecord> incoming) {
    var merged = 0;
    for (final record in incoming) {
      _records[record.code] = record;
      merged++;
    }
    return merged;
  }

  /// Merges an encoded incremental dataset (`0x9209 [1]`).
  int mergeEncoded(Uint8List payload) =>
      merge(DevicePropertyCodec.decode(payload));

  void clear() => _records.clear();
}

/// Decodes one typed property value and advances [reader].
Object decodePropertyValue(
  ByteReader reader,
  PropertyDataType type, [
  String what = 'property value',
]) {
  if (type.isString) return reader.ptpString(what);
  if (type.isArray) {
    final element = type.elementType!;
    final count = reader.u32('$what count');
    _checkCount(reader, count, element, what);
    return List<Object>.unmodifiable(<Object>[
      for (var i = 0; i < count; i++)
        decodePropertyValue(reader, element, '$what[$i]'),
    ]);
  }
  if (type == PropertyDataType.undefined) {
    throw ProtocolFormatException('$what has data type Undefined');
  }
  final raw = reader.bytes(type.byteWidth!, what);
  return _decodeInteger(raw, signed: type._signed);
}

/// Encodes one typed property value into [writer].
void encodePropertyValue(
  ByteWriter writer,
  PropertyDataType type,
  Object value, [
  String what = 'property value',
]) {
  if (type.isString) {
    if (value is! String) {
      throw ProtocolFormatException(
        '$what must be String for STR, got ${value.runtimeType}',
      );
    }
    if (value.codeUnits.length > 254) {
      throw ProtocolFormatException(
        '$what is too long for a PTP string '
        '(${value.codeUnits.length} units, max 254)',
      );
    }
    writer.ptpString(value);
    return;
  }
  if (type.isArray) {
    if (value is! Iterable) {
      throw ProtocolFormatException(
        '$what must be a list for ${type.label}, got ${value.runtimeType}',
      );
    }
    final items = value.toList(growable: false);
    if (items.length > 0xFFFFFFFF) {
      throw ProtocolFormatException('$what has too many array entries');
    }
    writer.u32(items.length);
    final element = type.elementType!;
    for (var i = 0; i < items.length; i++) {
      encodePropertyValue(writer, element, items[i] as Object, '$what[$i]');
    }
    return;
  }
  if (type == PropertyDataType.undefined) {
    throw ProtocolFormatException('$what has data type Undefined');
  }
  final integer = _asBigInt(value, what);
  writer.bytes(
    _encodeInteger(
      integer,
      bits: type._bits,
      signed: type._signed,
      type: type,
      what: what,
    ),
  );
}

void _writeCountedValues(
  ByteWriter writer,
  PropertyDataType type,
  List<Object> values,
  String what,
) {
  if (values.length > 0xFFFF) {
    throw ProtocolFormatException(
      '$what has ${values.length} entries (max 65535)',
    );
  }
  writer.u16(values.length);
  for (var i = 0; i < values.length; i++) {
    encodePropertyValue(writer, type, values[i], '$what[$i]');
  }
}

void _checkCount(
  ByteReader reader,
  int count,
  PropertyDataType elementType,
  String what,
) {
  // Every element occupies at least one byte on the wire (a PTPString's
  // length byte, or the scalar's fixed width).
  final minBytes = elementType.byteWidth ?? 1;
  if (count > reader.remaining ~/ minBytes) {
    throw ProtocolFormatException(
      'truncated $what: declared $count entries, have '
      '${reader.remaining ~/ minBytes} at most',
      offset: reader.offset,
    );
  }
}

Object _decodeInteger(Uint8List raw, {required bool signed}) {
  var value = BigInt.zero;
  for (var i = raw.length - 1; i >= 0; i--) {
    value = (value << 8) | BigInt.from(raw[i]);
  }
  if (signed && (raw[raw.length - 1] & 0x80) != 0) {
    value -= BigInt.one << (raw.length * 8);
  }
  // Dart int is 64-bit; keep 64/128-bit values as BigInt for full range.
  return raw.length <= 4 ? value.toInt() : value;
}

BigInt _asBigInt(Object value, String what) {
  if (value is int) return BigInt.from(value);
  if (value is BigInt) return value;
  throw ProtocolFormatException(
    '$what must be int or BigInt, got ${value.runtimeType}',
  );
}

Uint8List _encodeInteger(
  BigInt value, {
  required int bits,
  required bool signed,
  required PropertyDataType type,
  required String what,
}) {
  final min = signed ? -(BigInt.one << (bits - 1)) : BigInt.zero;
  final max = signed
      ? (BigInt.one << (bits - 1)) - BigInt.one
      : (BigInt.one << bits) - BigInt.one;
  if (value < min || value > max) {
    throw ProtocolFormatException(
      '$what value $value is out of range for ${type.label}',
    );
  }
  var remaining = value.isNegative ? value + (BigInt.one << bits) : value;
  final out = Uint8List(bits ~/ 8);
  final mask = BigInt.from(0xFF);
  for (var i = 0; i < out.length; i++) {
    out[i] = (remaining & mask).toInt();
    remaining = remaining >> 8;
  }
  return out;
}

String _formatValue(Object value) {
  if (value is String) return '"$value"';
  if (value is List) {
    return '[${value.map((item) => _formatValue(item as Object)).join(', ')}]';
  }
  return value.toString();
}

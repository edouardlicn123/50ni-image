import 'dart:typed_data';

import 'packets.dart';

/// Standard PTP `ObjectInfo` dataset returned by `GetObjectInfo (0x1008)`.
class PtpObjectInfo {
  const PtpObjectInfo({
    required this.storageId,
    required this.objectFormat,
    required this.protectionStatus,
    required this.objectCompressedSize,
    required this.thumbFormat,
    required this.thumbCompressedSize,
    required this.thumbPixWidth,
    required this.thumbPixHeight,
    required this.imagePixWidth,
    required this.imagePixHeight,
    required this.imageBitDepth,
    required this.parentObject,
    required this.associationType,
    required this.associationDesc,
    required this.sequenceNumber,
    required this.filename,
    required this.creationDate,
    required this.modificationDate,
    required this.keywords,
  });

  final int storageId;
  final int objectFormat;
  final int protectionStatus;
  final int objectCompressedSize;
  final int thumbFormat;
  final int thumbCompressedSize;
  final int thumbPixWidth;
  final int thumbPixHeight;
  final int imagePixWidth;
  final int imagePixHeight;
  final int imageBitDepth;
  final int parentObject;
  final int associationType;
  final int associationDesc;
  final int sequenceNumber;
  final String filename;
  final String creationDate;
  final String modificationDate;
  final String keywords;

  /// Well-known PTP object format names relevant to A7C.
  String get formatName => objectFormatName(objectFormat);

  Uint8List encode() {
    final w = ByteWriter()
      ..u32(storageId)
      ..u16(objectFormat)
      ..u16(protectionStatus)
      ..u32(objectCompressedSize)
      ..u16(thumbFormat)
      ..u32(thumbCompressedSize)
      ..u32(thumbPixWidth)
      ..u32(thumbPixHeight)
      ..u32(imagePixWidth)
      ..u32(imagePixHeight)
      ..u32(imageBitDepth)
      ..u32(parentObject)
      ..u16(associationType)
      ..u32(associationDesc)
      ..u32(sequenceNumber)
      ..ptpString(filename)
      ..ptpString(creationDate)
      ..ptpString(modificationDate)
      ..ptpString(keywords);
    return w.toBytes();
  }

  static PtpObjectInfo decode(Uint8List payload) {
    final r = ByteReader(payload);
    final info = PtpObjectInfo(
      storageId: r.u32('storage id'),
      objectFormat: r.u16('object format'),
      protectionStatus: r.u16('protection status'),
      objectCompressedSize: r.u32('object compressed size'),
      thumbFormat: r.u16('thumb format'),
      thumbCompressedSize: r.u32('thumb compressed size'),
      thumbPixWidth: r.u32('thumb width'),
      thumbPixHeight: r.u32('thumb height'),
      imagePixWidth: r.u32('image width'),
      imagePixHeight: r.u32('image height'),
      imageBitDepth: r.u32('image bit depth'),
      parentObject: r.u32('parent object'),
      associationType: r.u16('association type'),
      associationDesc: r.u32('association desc'),
      sequenceNumber: r.u32('sequence number'),
      filename: r.ptpString('filename'),
      creationDate: r.ptpString('creation date'),
      modificationDate: r.ptpString('modification date'),
      keywords: r.ptpString('keywords'),
    );
    // Some implementations append trailing bytes; ignore them for diagnostics.
    return info;
  }
}

/// Names for the PTP object format codes seen on Sony cameras.
String objectFormatName(int code) => switch (code) {
      0x3000 => 'Undefined',
      0x3001 => 'Association',
      0x3006 => 'EXIF/JPEG',
      0x3008 => 'TIFF/EP',
      0x3009 => 'MP4',
      0x300B => 'MPO',
      0x3801 => 'JPEG',
      0x3802 => 'CR2',
      0x3804 => 'ARW',
      0x380B => 'HEIF',
      0xB101 => 'Sony(ARW?)',
      0xB982 => 'MOV',
      0xB984 => 'MP4(Sony)',
      _ => 'Unknown(0x${code.toRadixString(16).padLeft(4, '0')})',
    };

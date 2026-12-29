import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

PtpObjectInfo sampleObjectInfo({
  String filename = 'DSC00001.ARW',
  String creationDate = '20261229T101112',
}) =>
    PtpObjectInfo(
      storageId: 0x80000001,
      objectFormat: 0x3804,
      protectionStatus: 0,
      objectCompressedSize: 12345678,
      thumbFormat: 0x3801,
      thumbCompressedSize: 54321,
      thumbPixWidth: 160,
      thumbPixHeight: 120,
      imagePixWidth: 6000,
      imagePixHeight: 4000,
      imageBitDepth: 14,
      parentObject: 0,
      associationType: 0,
      associationDesc: 0,
      sequenceNumber: 0,
      filename: filename,
      creationDate: creationDate,
      modificationDate: '20261229T101112+0800',
      keywords: '',
    );

void main() {
  group('PtpObjectInfo', () {
    test('encode/decode round-trips all fields', () {
      final info = sampleObjectInfo();
      final decoded = PtpObjectInfo.decode(info.encode());

      expect(decoded.storageId, info.storageId);
      expect(decoded.objectFormat, info.objectFormat);
      expect(decoded.protectionStatus, info.protectionStatus);
      expect(decoded.objectCompressedSize, info.objectCompressedSize);
      expect(decoded.thumbFormat, info.thumbFormat);
      expect(decoded.thumbCompressedSize, info.thumbCompressedSize);
      expect(decoded.thumbPixWidth, info.thumbPixWidth);
      expect(decoded.thumbPixHeight, info.thumbPixHeight);
      expect(decoded.imagePixWidth, info.imagePixWidth);
      expect(decoded.imagePixHeight, info.imagePixHeight);
      expect(decoded.imageBitDepth, info.imageBitDepth);
      expect(decoded.parentObject, info.parentObject);
      expect(decoded.associationType, info.associationType);
      expect(decoded.associationDesc, info.associationDesc);
      expect(decoded.sequenceNumber, info.sequenceNumber);
      expect(decoded.filename, info.filename);
      expect(decoded.creationDate, info.creationDate);
      expect(decoded.modificationDate, info.modificationDate);
      expect(decoded.keywords, info.keywords);
      expect(decoded.formatName, 'ARW');
    });

    test('decode ignores trailing bytes and reports format names', () {
      final bytes = sampleObjectInfo(filename: 'CLIP0001.MOV').encode();
      final withTrailing = Uint8List.fromList(<int>[...bytes, 0xFF, 0xEE]);
      final decoded = PtpObjectInfo.decode(withTrailing);
      expect(decoded.objectFormat, 0x3804);
      expect(decoded.formatName, 'ARW');

      expect(objectFormatName(0x3001), 'Association');
      expect(objectFormatName(0x3006), 'EXIF/JPEG');
      expect(objectFormatName(0x3009), 'MP4');
      expect(objectFormatName(0x3801), 'JPEG');
      expect(objectFormatName(0x3804), 'ARW');
      expect(objectFormatName(0x380B), 'HEIF');
      expect(objectFormatName(0xB982), 'MOV');
      expect(objectFormatName(0xB984), 'MP4(Sony)');
      expect(objectFormatName(0x1234), 'Unknown(0x1234)');
    });

    test('decode throws on truncated payload', () {
      final bytes = sampleObjectInfo().encode();
      expect(
        () => PtpObjectInfo.decode(Uint8List.sublistView(bytes, 0, 20)),
        throwsA(isA<ProtocolFormatException>()),
      );
    });
  });
}

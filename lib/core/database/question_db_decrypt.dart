import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';

import 'question_db_key.dart';

/// Decrypts the bundled `UWQ1` question DB asset (see
/// `tools/prepare_question_db.py` for the format) and returns the plain
/// SQLite bytes.
///
/// Native Android/iOS use a streaming native decryptor via the
/// `upsc_wars/asset_copy` channel; this pure-Dart path is the fallback for
/// desktop/web. It buffers the whole DB in memory.
Future<Uint8List> decryptQuestionDbAsset(Uint8List encrypted) async {
  const magic = [0x55, 0x57, 0x51, 0x31]; // "UWQ1"
  if (encrypted.length < 12) {
    throw const FormatException('Encrypted question DB is too short');
  }
  for (var i = 0; i < magic.length; i++) {
    if (encrypted[i] != magic[i]) {
      throw const FormatException('Encrypted question DB has a bad header');
    }
  }
  final baseNonce = encrypted.sublist(4, 12);
  final cipher = AesGcm.with256bits();
  final secretKey = SecretKey(questionDbKeyBytes());
  final compressed = BytesBuilder(copy: false);

  final view = ByteData.sublistView(encrypted);
  var offset = 12;
  var index = 0;
  while (offset < encrypted.length) {
    if (offset + 4 > encrypted.length) {
      throw const FormatException('Truncated chunk length in encrypted DB');
    }
    final ctLength = view.getUint32(offset);
    offset += 4;
    if (ctLength < 16 || offset + ctLength > encrypted.length) {
      throw const FormatException('Truncated chunk in encrypted DB');
    }
    final cipherText = encrypted.sublist(offset, offset + ctLength - 16);
    final macBytes = encrypted.sublist(offset + ctLength - 16, offset + ctLength);
    final nonce = Uint8List(12)
      ..setAll(0, baseNonce)
      ..buffer.asByteData().setUint32(8, index);
    final plain = await cipher.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
      secretKey: secretKey,
    );
    compressed.add(plain);
    offset += ctLength;
    index++;
  }
  if (index == 0) {
    throw const FormatException('Encrypted question DB contained no chunks');
  }
  return ZLibDecoder().decodeBytes(compressed.takeBytes());
}

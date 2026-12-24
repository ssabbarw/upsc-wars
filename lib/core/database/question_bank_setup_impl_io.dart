import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/prefs_provider.dart';
import 'question_db_decrypt.dart';

const _assetDbPath = 'assets/db/upsc_wars_questions.db.enc';
const _fileName = 'upsc_wars_questions.db';
const _currentAssetVersion = 7;
const _assetCopyChannel = MethodChannel('upsc_wars/asset_copy');

Future<void> ensureQuestionBankReady(SharedPreferences prefs) async {
  final dir = await getApplicationDocumentsDirectory();
  final target = File(p.join(dir.path, _fileName));
  final storedVersion = prefs.getInt(PrefKeys.dbAssetVersion) ?? 0;
  final needsRefresh =
      !await target.exists() || storedVersion < _currentAssetVersion;
  if (needsRefresh) {
    await _copyAssetDatabase(target);
    await prefs.setInt(PrefKeys.dbAssetVersion, _currentAssetVersion);
  }
  await prefs.setBool(PrefKeys.dbInitialized, true);
}

/// Streams the bundled (encrypted + compressed) SQLite file to disk on a
/// native background thread so the ~393 MB DB is never buffered in Dart RAM.
/// Falls back to the pure-Dart decryptor ([decryptQuestionDbAsset]) on
/// platforms/tests without the native channel.
Future<void> _copyAssetDatabase(File target) async {
  PlatformException? nativeError;
  try {
    await _assetCopyChannel.invokeMethod<void>('copyAssetToFile', {
      'assetPath': _assetDbPath,
      'targetPath': target.path,
    });
    return;
  } on MissingPluginException {
    // Fallback for desktop / widget tests where the native channel isn't wired.
  } on PlatformException catch (e) {
    // Native decrypt/copy failed; give the Dart fallback a chance first.
    nativeError = e;
  }
  try {
    await _writeDecryptedAsset(target);
  } on Object {
    if (nativeError != null) throw nativeError;
    rethrow;
  }
}

Future<void> _writeDecryptedAsset(File target) async {
  final data = await rootBundle.load(_assetDbPath);
  final encrypted = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  final plain = await decryptQuestionDbAsset(encrypted);
  await target.writeAsBytes(plain, flush: true);
}

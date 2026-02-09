import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';

class CameraRoll {
  static Future<Directory> getCameraRollDirectory() async {
    if (kIsWeb) {
      throw UnsupportedError('Camera roll not supported on web');
    }
    if (Platform.isAndroid || Platform.isIOS) {
      return (await getExternalStorageDirectory())!;
    } else if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      return await getApplicationDocumentsDirectory();
    } else {
      throw UnsupportedError('Camera roll not supported on this platform');
    }
  }

  static Future<String> saveImage(Uint8List bytes, {String? prefix}) async {
    final dir = await getCameraRollDirectory();
    final fileName = '${prefix ?? 'img'}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  static Future<String> saveVideo(File videoFile, {String? prefix}) async {
    final dir = await getCameraRollDirectory();
    final fileName = '${prefix ?? 'vid'}_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final newFile = await videoFile.copy('${dir.path}/$fileName');
    return newFile.path;
  }

  static Future<List<FileSystemEntity>> listMedia() async {
    final dir = await getCameraRollDirectory();
    final files = dir.listSync().where((f) => f is File && (f.path.endsWith('.jpg') || f.path.endsWith('.mp4'))).toList();
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return files;
  }

  static Future<void> openCameraRollFolder() async {
    final dir = await getCameraRollDirectory();
    String path = dir.path;
    try {
      if (Platform.isWindows) {
        await Process.start('explorer', [path]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [path]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', [path]);
      } else {
        throw UnsupportedError('Camera roll opening not supported on this platform');
      }
    } catch (e) {
      throw Exception('Failed to open camera roll: $e');
    }
  }
}
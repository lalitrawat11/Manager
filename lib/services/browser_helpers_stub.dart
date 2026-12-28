import 'dart:io';
import 'dart:typed_data';

String? _memoryRefreshToken;

File _tokenFile() => File('${Directory.systemTemp.path}/workops_session.tok');

String? loadStoredRefreshToken() {
  if (_memoryRefreshToken != null && _memoryRefreshToken!.isNotEmpty) {
    return _memoryRefreshToken;
  }
  try {
    final f = _tokenFile();
    if (f.existsSync()) {
      final v = f.readAsStringSync().trim();
      if (v.isNotEmpty) {
        _memoryRefreshToken = v;
        return v;
      }
    }
  } catch (_) {}
  return null;
}

void saveStoredRefreshToken(String? token) {
  _memoryRefreshToken = (token == null || token.isEmpty) ? null : token;
  try {
    final f = _tokenFile();
    if (_memoryRefreshToken == null) {
      if (f.existsSync()) f.deleteSync();
    } else {
      f.writeAsStringSync(_memoryRefreshToken!, flush: true);
    }
  } catch (_) {}
}

bool openBytesInBrowser(Uint8List bytes, String fileName, String mimeType) {
  return false;
}

/// Saves bytes to a local temporary file on non-web platforms and returns its path.
String? saveBytesToLocalFile(Uint8List bytes, String fileName) {
  try {
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final f = File(
        '${Directory.systemTemp.path}/workops_${DateTime.now().millisecondsSinceEpoch}_$safeName');
    f.writeAsBytesSync(bytes, flush: true);
    return f.path;
  } catch (_) {
    return null;
  }
}

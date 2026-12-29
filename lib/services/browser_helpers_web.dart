import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const _kRefreshTokenKey = 'workops_refresh_token';

String? loadStoredRefreshToken() {
  final v = web.window.localStorage.getItem(_kRefreshTokenKey);
  if (v == null || v.isEmpty) return null;
  return v;
}

void saveStoredRefreshToken(String? token) {
  if (token == null || token.isEmpty) {
    web.window.localStorage.removeItem(_kRefreshTokenKey);
  } else {
    web.window.localStorage.setItem(_kRefreshTokenKey, token);
  }
}

bool openBytesInBrowser(Uint8List bytes, String fileName, String mimeType) {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..target = '_blank'
    ..rel = 'noopener';
  if (!mimeType.startsWith('image/') && !mimeType.contains('pdf')) {
    anchor.download = fileName;
  }
  anchor.click();
  Future.delayed(const Duration(seconds: 30), () {
    web.URL.revokeObjectURL(url);
  });
  return true;
}

String? saveBytesToLocalFile(Uint8List bytes, String fileName) => null;

/// Always triggers a browser file download (even for PDF/images).
bool downloadBytesInBrowser(Uint8List bytes, String fileName, String mimeType) {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..rel = 'noopener';
  anchor.click();
  Future.delayed(const Duration(seconds: 30), () {
    web.URL.revokeObjectURL(url);
  });
  return true;
}

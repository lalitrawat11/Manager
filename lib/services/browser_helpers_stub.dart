import 'dart:typed_data';

String? _memoryRefreshToken;

String? loadStoredRefreshToken() => _memoryRefreshToken;

void saveStoredRefreshToken(String? token) {
  _memoryRefreshToken = token;
}

bool openBytesInBrowser(Uint8List bytes, String fileName, String mimeType) {
  return false;
}

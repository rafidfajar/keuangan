import 'dart:async';
import 'dart:io';

/// Pengecekan koneksi internet yang sebenarnya (bukan sekadar status Wi-Fi).
/// Catatan: memakai dart:io, jadi berlaku untuk Android/iOS (tidak untuk web).
class ConnectionChecker {
  static Future<bool> hasInternet() async {
    try {
      final hasil = await InternetAddress.lookup(
        'firebase.google.com',
      ).timeout(const Duration(seconds: 5));
      return hasil.isNotEmpty && hasil.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }
}

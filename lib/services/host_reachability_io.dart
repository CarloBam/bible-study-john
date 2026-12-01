import 'dart:io';

/// Performs a quick DNS check so offline Android devices open the in-app
/// offline policy copy immediately instead of showing a browser error page.
Future<bool> isHostReachable(String host) async {
  try {
    final addresses = await InternetAddress.lookup(host)
        .timeout(const Duration(seconds: 2));
    return addresses.isNotEmpty;
  } catch (_) {
    return false;
  }
}

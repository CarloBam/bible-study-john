import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';

/// Abstraction over device network connectivity so offline-tolerant sync can
/// react when connectivity returns and be tested deterministically.
abstract interface class ConnectivityMonitor {
  /// Returns `true` when the device reports at least one non-`none` network
  /// transport.
  Future<bool> hasConnectivity();

  /// Emits `true` when connectivity is available and `false` when offline.
  Stream<bool> get onConnectivityChanged;
}

/// Production [ConnectivityMonitor] backed by `connectivity_plus`.
class ConnectivityPlusMonitor implements ConnectivityMonitor {
  ConnectivityPlusMonitor({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  static bool isOnlineResults(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }

  @override
  Future<bool> hasConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity().timeout(
        const Duration(seconds: 2),
      );
      return isOnlineResults(results);
    } on MissingPluginException {
      // Fail open in test environments or platforms without plugin channels.
      return true;
    } catch (_) {
      return true;
    }
  }

  @override
  Stream<bool> get onConnectivityChanged {
    late final StreamController<bool> controller;
    StreamSubscription<List<ConnectivityResult>>? sub;

    controller = StreamController<bool>.broadcast(
      onListen: () {
        try {
          sub = _connectivity.onConnectivityChanged.listen(
            (results) {
              if (!controller.isClosed) {
                controller.add(isOnlineResults(results));
              }
            },
            onError: (Object _) {
              // Ignore MissingPluginException or platform channel errors so
              // callers never crash when connectivity monitoring is absent.
            },
          );
        } on MissingPluginException {
          // No connectivity stream available on this platform/test host.
        } catch (_) {
          // Ignore unexpected platform channel errors.
        }
      },
      onCancel: () {
        final active = sub;
        sub = null;
        if (active != null) {
          unawaited(active.cancel());
        }
      },
    );

    return controller.stream;
  }
}

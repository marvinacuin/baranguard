import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum NetworkStatus { checking, online, offline }

class ConnectivityService extends ChangeNotifier {
  ConnectivityService._() {
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      refresh();
    });
    refresh();
  }

  static final ConnectivityService instance = ConnectivityService._();

  final Connectivity _connectivity = Connectivity();
  late final StreamSubscription<List<ConnectivityResult>> _subscription;

  NetworkStatus _status = NetworkStatus.checking;
  Future<NetworkStatus>? _activeCheck;

  NetworkStatus get status => _status;

  Future<NetworkStatus> refresh() {
    final activeCheck = _activeCheck;
    if (activeCheck != null) return activeCheck;

    _setStatus(NetworkStatus.checking);
    final check = _performReachabilityCheck();
    _activeCheck = check;

    return check.then((result) {
      _activeCheck = null;
      _setStatus(result);
      return result;
    });
  }

  Future<NetworkStatus> _performReachabilityCheck() async {
    try {
      final results = await _connectivity.checkConnectivity();
      final hasInterface = results.any(
        (result) => result != ConnectivityResult.none,
      );

      if (!hasInterface) return NetworkStatus.offline;

      await http
          .get(Uri.https('firestore.googleapis.com', '/'))
          .timeout(const Duration(seconds: 3));

      return NetworkStatus.online;
    } on TimeoutException catch (e) {
      debugPrint('Internet reachability check timed out: $e');
      return NetworkStatus.offline;
    } on SocketException catch (e) {
      debugPrint('Internet reachability check failed: $e');
      return NetworkStatus.offline;
    } catch (e) {
      debugPrint('Connectivity check failed: $e');
      return NetworkStatus.offline;
    }
  }

  void _setStatus(NetworkStatus value) {
    if (_status == value) return;
    _status = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

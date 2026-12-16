import 'dart:async';
import '../models/efata_api_models.dart';
import '../services/efata_api_client.dart';
import '../services/efata_session.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettingsController extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.light;
  bool orderNotificationsEnabled = true;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('themeMode') ?? 'light';
    orderNotificationsEnabled =
        prefs.getBool('orderNotificationsEnabled') ?? true;

    switch (savedTheme) {
      case 'dark':
        themeMode = ThemeMode.dark;
        break;
      case 'system':
        themeMode = ThemeMode.system;
        break;
      case 'light':
      default:
        themeMode = ThemeMode.light;
    }

    notifyListeners();
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    themeMode = mode;

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('themeMode', mode.name);

    notifyListeners();
  }

  bool mapBackground = false;
  bool pendingSync = false;
  String? _uid;
  Future<void> _queue = Future.value();
  static const _map = 'mapBackground';
  static const _alerts = 'orderNotificationsEnabled';

  Future<void> useAccount(EfataAccount account) async {
    final uid = account.uid;
    _uid = uid;
    pendingSync = false;
    mapBackground = account.preferences[_map] == true;
    orderNotificationsEnabled = account.preferences[_alerts] != false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_uid != uid) return;
      for (final key in [_map, _alerts]) {
        final local = prefs.getBool('settings.$uid.$key');
        final dirty = prefs.getBool('pending.$uid.$key') == true;
        if (dirty || !account.preferences.containsKey(key)) {
          if (key == _map) mapBackground = local ?? false;
          if (key == _alerts) orderNotificationsEnabled = local ?? true;
          if (dirty && local != null) unawaited(_save(key, local));
        } else {
          final value = account.preferences[key];
          if (value is bool) await prefs.setBool('settings.$uid.$key', value);
        }
      }
    } catch (_) {
      // Settings storage must never prevent sign-in.
    }
    notifyListeners();
  }

  Future<void> updateMapBackground(bool value) {
    mapBackground = value;
    notifyListeners();
    return _save(_map, value);
  }

  Future<void> updateOrderNotifications(bool enabled) {
    orderNotificationsEnabled = enabled;
    notifyListeners();
    return _save(_alerts, enabled);
  }

  Future<void> _save(String key, bool value) {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return Future.value();
    _queue = _queue.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('settings.$uid.$key', value);
        await prefs.setBool('pending.$uid.$key', true);
        if (_uid != uid || EfataSession.instance.accountUid != uid) return;
        await EfataApiClient.instance.savePreferences({key: value});
        await prefs.remove('pending.$uid.$key');
        if (_uid != uid) return;
        pendingSync = [
          _map,
          _alerts,
        ].any((k) => prefs.getBool('pending.$uid.$k') == true);
      } catch (_) {
        if (_uid != uid) return;
        pendingSync = true;
      }
      notifyListeners();
    });
    return _queue;
  }
}

final appSettingsController = AppSettingsController();

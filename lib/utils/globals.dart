library globals;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// App wide variables.
// Set them from anywhere (e.g. logUserSession()) and read them from any screen.
// Values are also written to SharedPreferences so they survive an app restart.

const String _userStatusKey = "userStatus";
const String _showStockKey = "showStock";

// The variables themselves. Read them directly anywhere: Globals.userStatus
int _userStatus = 1;
int _showStock = 0;

// Same values as listenables, for widgets that must rebuild when they change.
final ValueNotifier<int> userStatusNotifier = ValueNotifier<int>(_userStatus);
final ValueNotifier<int> showStockNotifier = ValueNotifier<int>(_showStock);

int get userStatus => _userStatus;

int get showStock => _showStock;

// Convenience for the common "should I show stock?" check.
bool get isShowStock => _showStock == 1;

// Call this to change the value. Updates memory, the notifier and disk.
Future<void> setUserStatus(int value) async {
  _userStatus = value;
  userStatusNotifier.value = value;

  SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_userStatusKey, value);
}

Future<void> setShowStock(int value) async {
  _showStock = value;
  showStockNotifier.value = value;

  SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_showStockKey, value);
}

// Call once on app start (main.dart) to restore the last saved values.
Future<void> loadGlobals() async {
  SharedPreferences prefs = await SharedPreferences.getInstance();

  _userStatus = prefs.getInt(_userStatusKey) ?? 1;
  userStatusNotifier.value = _userStatus;

  _showStock = prefs.getInt(_showStockKey) ?? 0;
  showStockNotifier.value = _showStock;
}

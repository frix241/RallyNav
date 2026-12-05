import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const navigationChannel = MethodChannel('rallynav/navigation');

enum RallyTheme { system, dark, light, manga }

class Preferences extends ChangeNotifier {
  Map<String, dynamic> _data = {};
  Future<void> load() async {
    final json = await navigationChannel.invokeMethod<String>('preferences');
    if (json != null) _data = jsonDecode(json) as Map<String, dynamic>;
  }

  T value<T>(String key, T fallback) =>
      _data[key] is T ? _data[key] as T : fallback;

  Future<void> set(String key, Object value) async {
    if (_data[key] == value) return;
    _data[key] = value;
    notifyListeners();
    await navigationChannel.invokeMethod<void>(
      'savePreferences',
      jsonEncode(_data),
    );
  }

  RallyTheme get theme => RallyTheme.values.firstWhere(
    (item) => item.name == value('theme', 'manga'),
    orElse: () => RallyTheme.manga,
  );
  String get car => value('car', 'ae86');
  bool get flat => value('flat', false);
  bool get buildings => value('buildings', true);
  bool get severity => value('severity', true);
  bool get miles => value('miles', false);
}

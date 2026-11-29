import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Live UI config for the GTA 6 launcher shell.
///
/// Source of truth: Firestore `launcher_ui_config/main`. Every group, box,
/// theme and handoff target is editable in the console without a rebuild.
/// The selected theme is cached locally so the UI still opens offline.
class Gta6LauncherConfig extends ChangeNotifier {
  Gta6LauncherConfig._();

  static final Gta6LauncherConfig instance = Gta6LauncherConfig._();

  static const _themeKey = 'gta6.launcher.theme';
  static const _collection = 'launcher_ui_config';
  static const _document = 'main';
  // This project's database is addressed as `default`. The plugin's implicit
  // `(default)` alias does not exist here, so always use an explicit instance.
  static const _databaseId = 'default';

  List<LauncherGroup> _groups = const [];
  List<LauncherTheme> _themes = const [];
  String _activeThemeId = 'neon_nights';
  String _gamePackage = 'com.gta6.ready.now';
  bool _landscapeRequired = true;
  int _drawerColumns = 4;

  List<LauncherGroup> get groups => _groups;
  List<LauncherTheme> get themes => _themes;
  String get activeThemeId => _activeThemeId;
  String get gamePackage => _gamePackage;
  bool get landscapeRequired => _landscapeRequired;
  int get drawerColumns => _drawerColumns;

  LauncherTheme? get activeTheme {
    for (final theme in _themes) {
      if (theme.id == _activeThemeId) return theme;
    }
    return _themes.isEmpty ? null : _themes.first;
  }

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A locally chosen theme wins over the console default on cold start.
      _localThemeOverride = prefs.containsKey(_themeKey);
      _activeThemeId = prefs.getString(_themeKey) ?? _activeThemeId;
    } on Exception catch (error) {
      debugPrint('Theme preference unavailable: $error');
    }
    try {
      FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: _databaseId,
      )
          .collection(_collection)
          .doc(_document)
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              final data = snapshot.data();
              if (data != null) _apply(data);
            },
            onError: (Object error) =>
                debugPrint('launcher_ui_config listener error: $error'),
          );
    } on Exception catch (error) {
      debugPrint('launcher_ui_config unavailable: $error');
    }
  }

  void _apply(Map<String, dynamic> data) {
    _gamePackage = _str(data['game_package'], _gamePackage);
    _landscapeRequired =
        data['landscape_required'] is bool ? data['landscape_required'] as bool : true;
    _drawerColumns = _int(data['drawer_columns'], 4, 2, 6);
    final serverTheme = _str(data['active_theme'], '');
    if (serverTheme.isNotEmpty &&
        !_localThemeOverride &&
        serverTheme != _activeThemeId) {
      _activeThemeId = serverTheme;
    }
    final rawThemes = data['themes'];
    if (rawThemes is List) {
      _themes = rawThemes
          .whereType<Map>()
          .map((e) => LauncherTheme.fromMap(Map<String, dynamic>.from(e)))
          .where((t) => t.id.isNotEmpty)
          .toList(growable: false);
    }
    final rawGroups = data['groups'];
    if (rawGroups is List) {
      _groups = rawGroups
          .whereType<Map>()
          .map((e) => LauncherGroup.fromMap(Map<String, dynamic>.from(e)))
          .where((g) => g.id.isNotEmpty)
          .toList(growable: false);
    }
    notifyListeners();
  }

  bool _localThemeOverride = false;

  Future<void> setTheme(String id) async {
    _activeThemeId = id;
    _localThemeOverride = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, id);
    } on Exception catch (error) {
      debugPrint('Theme preference write failed: $error');
    }
  }

  static String _str(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value.trim() : fallback;

  static int _int(Object? value, int fallback, int min, int max) {
    if (value is num) {
      return value.toInt().clamp(min, max);
    }
    return fallback;
  }
}

class LauncherTheme {
  const LauncherTheme({
    required this.id,
    required this.label,
    required this.primary,
    required this.secondary,
    required this.surface,
    required this.card,
    required this.cardSoft,
    required this.background,
  });

  final String id;
  final String label;
  final String primary;
  final String secondary;
  final String surface;
  final String card;
  final String cardSoft;
  final String background;

  factory LauncherTheme.fromMap(Map<String, dynamic> map) => LauncherTheme(
        id: map['id'] as String? ?? '',
        label: map['label'] as String? ?? 'Theme',
        primary: map['primary'] as String? ?? '6D5EF7',
        secondary: map['secondary'] as String? ?? '00C2A8',
        surface: map['surface'] as String? ?? '12102A',
        card: map['card'] as String? ?? '2A2258',
        cardSoft: map['card_soft'] as String? ?? '332A66',
        background: map['background'] as String? ?? '100E24',
      );
}

class LauncherBox {
  const LauncherBox({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.action,
    required this.extra,
  });

  final String id;
  final String label;
  final String subtitle;
  final String action;
  final Map<String, dynamic> extra;

  factory LauncherBox.fromMap(Map<String, dynamic> map) => LauncherBox(
        id: map['id'] as String? ?? '',
        label: map['label'] as String? ?? 'Action',
        subtitle: map['subtitle'] as String? ?? '',
        action: map['action'] as String? ?? '',
        extra: map['extra'] is Map
            ? Map<String, dynamic>.from(map['extra'] as Map)
            : <String, dynamic>{},
      );
}

class LauncherGroup {
  const LauncherGroup({
    required this.id,
    required this.label,
    required this.icon,
    required this.boxes,
  });

  final String id;
  final String label;
  final String icon;
  final List<LauncherBox> boxes;

  factory LauncherGroup.fromMap(Map<String, dynamic> map) => LauncherGroup(
        id: map['id'] as String? ?? '',
        label: map['label'] as String? ?? 'Group',
        icon: map['icon'] as String? ?? 'apps',
        boxes: (map['boxes'] is List
                ? (map['boxes'] as List).whereType<Map>()
                : const <Map>[])
            .map((e) => LauncherBox.fromMap(Map<String, dynamic>.from(e)))
            .toList(growable: false),
      );
}

/// Decodes a #RRGGBB / RRGGBB / #AARRGGBB colour from Firestore safely.
Color launcherColor(String raw, Color fallback) {
  var value = raw.trim();
  if (value.startsWith('#')) value = value.substring(1);
  if (value.length == 6) value = 'FF$value';
  if (value.length != 8) return fallback;
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return fallback;
  return Color(parsed);
}

String encodeLauncherColor(Color color) =>
    color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2);

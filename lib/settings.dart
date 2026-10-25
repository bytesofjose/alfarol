import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppThemeDef {
  const AppThemeDef(this.id, this.label, this.seed, this.dark, this.bg);

  final String id;
  final String label;
  final Color seed;
  final bool dark;
  final Color bg;
}

ColorScheme schemeFor(AppThemeDef t, Brightness b) {
  final s = ColorScheme.fromSeed(seedColor: t.seed, brightness: b);
  final native =
      (b == Brightness.dark && t.dark) || (b == Brightness.light && !t.dark);
  if (!native) return s;
  final on = s.onSurface;
  final primaryOn =
      t.seed.computeLuminance() > 0.5 ? Colors.black : t.bg;
  return s.copyWith(
    primary: t.seed,
    onPrimary: primaryOn,
    surface: t.bg,
    surfaceContainerLowest: Color.lerp(t.bg, on, 0.02),
    surfaceContainerLow: Color.lerp(t.bg, on, 0.05),
    surfaceContainer: Color.lerp(t.bg, on, 0.08),
    surfaceContainerHigh: Color.lerp(t.bg, on, 0.11),
    surfaceContainerHighest: Color.lerp(t.bg, on, 0.15),
  );
}

const appThemes = [
  AppThemeDef('husky', 'Husky', Color(0xFF7FA8C9), true, Color(0xFF141B24)),
  AppThemeDef('midnight', 'Midnight', Color(0xFF5B5BD6), true, Color(0xFF12131A)),
  AppThemeDef('forest', 'Forest', Color(0xFF3E7C4F), true, Color(0xFF16211B)),
  AppThemeDef('sunset', 'Sunset', Color(0xFFE07840), true, Color(0xFF241A14)),
  AppThemeDef('rose', 'Rose', Color(0xFFE0508A), true, Color(0xFF221419)),
  AppThemeDef('paper', 'Paper', Color(0xFF5B6B7A), false, Color(0xFFF5F1E8)),
  AppThemeDef('adwaita-dark', 'Adwaita Dark', Color(0xFF3584E4), true, Color(0xFF242424)),
  AppThemeDef('ayu', 'Ayu', Color(0xFFFFA659), true, Color(0xFF1F2430)),
  AppThemeDef('base16', 'Base16 Default', Color(0xFF7CAFC2), true, Color(0xFF181818)),
  AppThemeDef('breeze-dark', 'Breeze Dark', Color(0xFF3DAEE9), true, Color(0xFF202326)),
  AppThemeDef('cat-latte', 'Catppuccin Latte', Color(0xFFEA76CB), false, Color(0xFFEFF1F5)),
  AppThemeDef('cat-mocha', 'Catppuccin Mocha', Color(0xFFCBA6F7), true, Color(0xFF1E1E2E)),
  AppThemeDef('dracula', 'Dracula', Color(0xFFBD93F9), true, Color(0xFF282A36)),
  AppThemeDef('everforest', 'Everforest', Color(0xFFA7C080), true, Color(0xFF2D353B)),
  AppThemeDef('gruvbox', 'Gruvbox', Color(0xFFFE8019), true, Color(0xFF282828)),
  AppThemeDef('kanagawa', 'Kanagawa', Color(0xFF7E9CD8), true, Color(0xFF181820)),
  AppThemeDef('monokai', 'Monokai', Color(0xFFE6DB74), true, Color(0xFF272822)),
  AppThemeDef('nightfly', 'Nightfly', Color(0xFF82AAFF), true, Color(0xFF011627)),
  AppThemeDef('nord', 'Nord', Color(0xFF88C0D0), true, Color(0xFF2E3440)),
  AppThemeDef('one-dark', 'One Dark', Color(0xFF61AFEF), true, Color(0xFF21252B)),
  AppThemeDef('rose-pine', 'Rose Pine', Color(0xFFEB6F92), true, Color(0xFF191724)),
  AppThemeDef('solarized-dark', 'Solarized Dark', Color(0xFF268BD2), true, Color(0xFF002B36)),
  AppThemeDef('solarized-light', 'Solarized Light', Color(0xFF268BD2), false, Color(0xFFFDF6E3)),
  AppThemeDef('sonokai', 'Sonokai', Color(0xFF9ED072), true, Color(0xFF2C2E34)),
  AppThemeDef('tokyo-night', 'Tokyo Night', Color(0xFF7AA2F7), true, Color(0xFF1A1B26)),
];

class TableConfig {
  TableConfig({
    this.display = 'table',
    this.pagination = 'infinite',
    this.pageSize = 50,
    this.density = 'default',
    this.showHeader = true,
    this.hoverHighlight = true,
    this.alternateRows = false,
    this.rowBorders = true,
    this.columnBorders = false,
    this.autoFit = true,
    this.groupByAlbum = false,
    List<String>? columns,
    this.sortColumn = 'none',
    this.sortAsc = true,
    Map<String, double>? widths,
    List<String>? manualWidths,
    this.thumb = 'big',
  }) : columns = columns ??
            const ['index', 'cover', 'title', 'artist', 'album', 'year', 'genre', 'added', 'format', 'bitrate', 'duration', 'liked', 'more'],
       widths = widths ??
        {
          'index': 36,
          'cover': 48,
          'title': 220,
          'artist': 160,
          'album': 180,
          'year': 52,
          'genre': 120,
          'added': 96,
          'format': 64,
          'codec': 70,
          'bitrate': 76,
          'duration': 52,
          'liked': 48,
          'more': 48,
        },
       manualWidths = manualWidths ?? [];
  String display;
  String pagination;
  int pageSize;
  String density;
  bool showHeader;
  bool hoverHighlight;
  bool alternateRows;
  bool rowBorders;
  bool columnBorders;
  bool autoFit;
  bool groupByAlbum;
  List<String> columns;
  String sortColumn;
  bool sortAsc;
  Map<String, double> widths;
  List<String> manualWidths;
  String thumb;

  Map<String, dynamic> toJson() => {
        'display': display,
        'pagination': pagination,
        'pageSize': pageSize,
        'density': density,
        'showHeader': showHeader,
        'hoverHighlight': hoverHighlight,
        'alternateRows': alternateRows,
        'rowBorders': rowBorders,
        'columnBorders': columnBorders,
        'autoFit': autoFit,
        'groupByAlbum': groupByAlbum,
        'columns': columns,
    'sortColumn': sortColumn,
    'sortAsc': sortAsc,
    'widths': widths,
    'manualWidths': manualWidths,
    'thumb': thumb,
  };

  static TableConfig fromJson(Map<String, dynamic> j) => TableConfig(
        display: '${j['display'] ?? 'table'}',
        pagination: '${j['pagination'] ?? 'infinite'}',
        pageSize: ((j['pageSize'] ?? 50) as num).toInt().clamp(10, 200),
        density: '${j['density'] ?? 'default'}',
        showHeader: j['showHeader'] ?? true,
        hoverHighlight: j['hoverHighlight'] ?? true,
        alternateRows: j['alternateRows'] ?? false,
        rowBorders: j['rowBorders'] ?? true,
        columnBorders: j['columnBorders'] ?? false,
        autoFit: j['autoFit'] ?? true,
        groupByAlbum: j['groupByAlbum'] ?? false,
        columns: ((j['columns'] as List?) ?? const ['index', 'cover', 'title', 'artist', 'album', 'year', 'format', 'bitrate', 'duration', 'liked'])
            .map((e) => '$e')
            .toList(),
    sortColumn: '${j['sortColumn'] ?? 'none'}',
    sortAsc: j['sortAsc'] ?? true,
    widths: ((j['widths'] as Map?) ?? {}).map(
            (k, v) => MapEntry('$k', ((v as num?) ?? 48).toDouble())),
    manualWidths: ((j['manualWidths'] as List?) ?? [])
        .map((e) => '$e')
        .toList(),
        thumb: '${j['thumb'] ?? 'big'}',
      );
}

class SettingsStore extends ChangeNotifier {
  SettingsStore();

  static const _kTheme = 'alfarol.theme';
  static const _kBitrate = 'alfarol.maxBitrate';
  static const _kAppTheme = 'alfarol.appTheme';
  static const _kGlass = 'alfarol.glass';
  static const _kGlassOpacity = 'alfarol.glassOpacity';
  static const _kGlassBlur = 'alfarol.glassBlur';
  static const _kBarStyle = 'alfarol.barStyle';
  static const _kSidebarWidth = 'alfarol.sidebarWidth';
  static const _kBadgeSolid = 'alfarol.badgeSolid';
  static const _kBadgeShimmer = 'alfarol.badgeShimmer';
  static const _kBadgePlaybar = 'alfarol.badgePlaybar';
  static const _kOffline = 'alfarol.offline';
  static const _kTable = 'alfarol.table';
  static const _kEngine = 'alfarol.playerEngine';
  static const _kHotkeys = 'alfarol.hotkeys';

  static const hotkeyActions = ['search', 'playpause', 'next', 'prev'];

  static Map<String, dynamic> builtinSearchHotkey() => {
        'id': 'builtin-search',
        'action': 'search',
        'keyId': LogicalKeyboardKey.keyF.keyId,
        'label': 'F',
        'control': true,
        'alt': false,
        'shift': false,
        'meta': false,
        'builtin': true,
      };

  static bool validHotkey(Map<String, dynamic> h) =>
      h['id'] is String &&
      hotkeyActions.contains(h['action']) &&
      h['keyId'] is int &&
      h['label'] is String;

  ThemeMode themeMode = ThemeMode.system;
  int maxBitrate = 0;
  String appThemeId = 'husky';
  bool glass = false;
  double glassOpacity = 0.7;
  double glassBlur = 12.0;
  String barStyle = 'classic';
  double sidebarWidth = 250;
  bool badgeSolid = false;
  bool badgeShimmer = true;
  bool badgePlaybar = true;
  bool offlineMode = false;
  String playerEngine = 'web';
  TableConfig table = TableConfig();
  List<Map<String, dynamic>> hotkeys = [];

  AppThemeDef get appTheme =>
      appThemes.firstWhere((t) => t.id == appThemeId, orElse: () => appThemes.first);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString(_kTheme) ?? 'system';
    themeMode = switch (t) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    maxBitrate = prefs.getInt(_kBitrate) ?? 0;
    appThemeId = prefs.getString(_kAppTheme) ?? 'husky';
    glass = prefs.getBool(_kGlass) ?? false;
    glassOpacity = prefs.getDouble(_kGlassOpacity) ?? 0.7;
    glassBlur = prefs.getDouble(_kGlassBlur) ?? 12.0;
    barStyle = prefs.getString(_kBarStyle) ?? 'classic';
    sidebarWidth = (prefs.getDouble(_kSidebarWidth) ?? 250).clamp(160.0, 420.0);
    badgeSolid = prefs.getBool(_kBadgeSolid) ?? false;
    badgeShimmer = prefs.getBool(_kBadgeShimmer) ?? true;
    badgePlaybar = prefs.getBool(_kBadgePlaybar) ?? true;
    offlineMode = prefs.getBool(_kOffline) ?? false;
    playerEngine = prefs.getString(_kEngine) ?? 'web';
    final tj = prefs.getString(_kTable);
    if (tj != null) {
      try {
        table = TableConfig.fromJson(jsonDecode(tj) as Map<String, dynamic>);
        if (!table.columns.contains('more')) table.columns.add('more');
        if (!table.columns.contains('added')) {
          final at = table.columns.indexOf('format');
          if (at < 0) {
            table.columns.add('added');
          } else {
            table.columns.insert(at, 'added');
          }
        }
        table.widths.putIfAbsent('added', () => 96);
      } catch (_) {}
    }
    hotkeys = [builtinSearchHotkey()];
    final hj = prefs.getString(_kHotkeys);
    if (hj != null) {
      try {
        final list = (jsonDecode(hj) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where(validHotkey)
            .toList();
        if (list.isNotEmpty) hotkeys = list;
        if (!hotkeys.any((h) => h['id'] == 'builtin-search')) {
          hotkeys.insert(0, builtinSearchHotkey());
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _persistHotkeys() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kHotkeys, jsonEncode(hotkeys));
  }

  Future<void> addHotkey(Map<String, dynamic> h) async {
    hotkeys = [...hotkeys, h];
    notifyListeners();
    await _persistHotkeys();
  }

  Future<void> removeHotkey(String id) async {
    hotkeys = hotkeys.where((h) => h['id'] != id).toList();
    if (!hotkeys.any((h) => h['id'] == 'builtin-search')) {
      hotkeys.insert(0, builtinSearchHotkey());
    }
    notifyListeners();
    await _persistHotkeys();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kTheme, switch (mode) { ThemeMode.light => 'light', ThemeMode.dark => 'dark', _ => 'system' });
  }

  Future<void> setMaxBitrate(int kbps) async {
    maxBitrate = kbps;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kBitrate, kbps);
  }

  Future<void> setAppTheme(String id) async {
    appThemeId = id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAppTheme, id);
  }

  Future<void> setGlass(bool v, {double? opacity, double? blur}) async {
    glass = v;
    if (opacity != null) glassOpacity = opacity.clamp(0.2, 1.0);
    if (blur != null) glassBlur = blur.clamp(0.0, 30.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kGlass, glass);
    await prefs.setDouble(_kGlassOpacity, glassOpacity);
    await prefs.setDouble(_kGlassBlur, glassBlur);
  }

  Future<void> setSidebarWidth(double v) async {
    sidebarWidth = v.clamp(160.0, 420.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSidebarWidth, sidebarWidth);
  }

  Future<void> setBarStyle(String v) async {
    barStyle = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBarStyle, v);
  }

  Future<void> setBadgeSolid(bool v) async {
    badgeSolid = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBadgeSolid, v);
  }

  Future<void> setBadgeShimmer(bool v) async {
    badgeShimmer = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBadgeShimmer, v);
  }

  Future<void> setBadgePlaybar(bool v) async {
    badgePlaybar = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBadgePlaybar, v);
  }

  Future<void> setPlayerEngine(String v) async {
    playerEngine = (v == 'mpv') ? 'mpv' : 'web';
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEngine, playerEngine);
  }

  Future<void> setOfflineMode(bool v) async {
    offlineMode = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOffline, v);
  }

  Future<void> saveTable() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTable, jsonEncode(table.toJson()));
  }
}

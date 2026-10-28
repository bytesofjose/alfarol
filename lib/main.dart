import 'dart:io';
import 'dart:ui';

import 'package:window_manager/window_manager.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'api/subsonic_api.dart';
import 'mpris.dart';
import 'player/player_controller.dart';
import 'offline.dart';
import 'local.dart';
import 'servers.dart';
import 'settings.dart';
import 'ui/widgets.dart';
import 'ui/home_tab.dart';
import 'ui/library_tabs.dart';
import 'ui/collections.dart';
import 'ui/player_bar.dart';
import 'widgets/husky_mascot.dart';

const alfarolBuildTag = 'build-20261028Y';

class _SearchIntent extends Intent {
  const _SearchIntent();
}

class _TogglePlayIntent extends Intent {
  const _TogglePlayIntent();
}

class _NextIntent extends Intent {
  const _NextIntent();
}

class _PrevIntent extends Intent {
  const _PrevIntent();
}

class _CloseIntent extends Intent {
  const _CloseIntent();
}

const _hotkeyActionLabels = {
  'search': 'Global search',
  'playpause': 'Play / Pause',
  'next': 'Next track',
  'prev': 'Previous track',
};

final _rootNav = GlobalKey<NavigatorState>();

String hotkeyComboText(Map<String, dynamic> h) {
  final parts = <String>[];
  if (h['control'] == true) parts.add('Ctrl');
  if (h['alt'] == true) parts.add('Alt');
  if (h['shift'] == true) parts.add('Shift');
  if (h['meta'] == true) parts.add('Meta');
  parts.add('${h['label'] ?? '?'}');
  return parts.join('+');
}

SingleActivator? activatorFor(Map<String, dynamic> h) {
  final keyId = h['keyId'];
  if (keyId is! int) return null;
  return SingleActivator(
    LogicalKeyboardKey(keyId),
    control: h['control'] == true,
    alt: h['alt'] == true,
    shift: h['shift'] == true,
    meta: h['meta'] == true,
  );
}

Intent intentForAction(String action) => switch (action) {
      'playpause' => const _TogglePlayIntent(),
      'next' => const _NextIntent(),
      'prev' => const _PrevIntent(),
      _ => const _SearchIntent(),
    };

void openRootSearch() {
  final nav = _rootNav.currentState;
  if (nav == null) return;
  showDialog(
    context: nav.context,
    builder: (ctx) => const Dialog(
      child: SizedBox(
        width: 680,
        height: 560,
        child: SearchPage(),
      ),
    ),
  );
}

class _RootHotkeys extends StatelessWidget {
  const _RootHotkeys({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    final bindings = <ShortcutActivator, Intent>{};
    for (final h in store.hotkeys) {
      final a = activatorFor(h);
      if (a == null || bindings.containsKey(a)) continue;
      bindings[a] = intentForAction('${h['action'] ?? 'search'}');
    }
    bindings.putIfAbsent(
        const SingleActivator(LogicalKeyboardKey.escape),
        () => const _CloseIntent());
    return Shortcuts(
      shortcuts: bindings,
      child: Actions(
        actions: {
          _SearchIntent: CallbackAction<_SearchIntent>(
            onInvoke: (_) {
              openRootSearch();
              return null;
            },
          ),
          _TogglePlayIntent: CallbackAction<_TogglePlayIntent>(
            onInvoke: (_) {
              context.read<PlayerController>().toggle();
              return null;
            },
          ),
          _NextIntent: CallbackAction<_NextIntent>(
            onInvoke: (_) {
              context.read<PlayerController>().next();
              return null;
            },
          ),
          _PrevIntent: CallbackAction<_PrevIntent>(
            onInvoke: (_) {
              context.read<PlayerController>().prev();
              return null;
            },
          ),
          _CloseIntent: CallbackAction<_CloseIntent>(
            onInvoke: (_) {
              final nav = _rootNav.currentState;
              if (nav != null && nav.canPop()) nav.pop();
              return null;
            },
          ),
        },
        child: Focus(autofocus: true, child: child),
      ),
    );
  }
}

Future<void> logCrash(String text) async {
  try {
    final dir = await getApplicationSupportDirectory();
    final f = File('${dir.path}/alfarol-crash.log');
    await f.writeAsString('${DateTime.now().toIso8601String()} $text\n',
        mode: FileMode.append);
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print('alfarol $alfarolBuildTag starting'); // ignore: avoid_print
  await windowManager.ensureInitialized();
  await windowManager.setTitle('Alfarol $alfarolBuildTag');
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      size: Size(1280, 800),
      minimumSize: Size(800, 600),
      center: true,
      titleBarStyle: TitleBarStyle.hidden,
    ),
    () async {
      await windowManager.show();
      await windowManager.focus();
    },
  );
  if (!await _takeInstanceLock()) {
    try {
      await Process.run('notify-send', [
        'Alfarol',
        'Alfarol is already running — only one instance allowed.'
      ]);
    } catch (_) {}
    exit(0);
  }
  MediaKit.ensureInitialized();
  FlutterError.onError = (details) {
    // ignore: avoid_print
    print('FLUTTER-ERROR: ${details.exceptionAsString()}\n${details.stack}');
    logCrash(
        'FLUTTER-ERROR: ${details.exceptionAsString()}\n${details.stack}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    // ignore: avoid_print
    print('ASYNC-ERROR: $error\n$stack');
    logCrash('ASYNC-ERROR: $error\n$stack');
    return true;
  };
  final settings = SettingsStore();
  await settings.load();
  final offline = OfflineStore();
  await offline.init();
  final servers = ServerStore();
  await servers.load();
  final local = LocalStore();
  await local.load();
  final playerCtl = PlayerController();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: playerCtl),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: offline),
        ChangeNotifierProvider.value(value: servers),
        ChangeNotifierProvider.value(value: local),
      ],
      child: const AlfarolApp(),
    ),
  );
  _mprisRef = MprisService(playerCtl);
  _mprisRef!.start();
  HardwareKeyboard.instance.addHandler(_escClosesTop);
}

bool _escClosesTop(KeyEvent event) {
  if (event is KeyDownEvent &&
      event.logicalKey == LogicalKeyboardKey.escape) {
    final nav = _rootNav.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return true;
    }
  }
  return false;
}

// ignore: unused_element
ServerSocket? _instanceSocket;

MprisService? _mprisRef;

Future<bool> _takeInstanceLock() async {
  try {
    _instanceSocket =
        await ServerSocket.bind(InternetAddress.loopbackIPv4, 51231);
    return true;
  } catch (_) {
    return false;
  }
}

class AlfarolApp extends StatelessWidget {
  const AlfarolApp({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    final light = ThemeData(
      useMaterial3: true,
      dividerColor: Colors.grey,
      colorScheme: schemeFor(store.appTheme, Brightness.light),
    );
    final dark = ThemeData(
      useMaterial3: true,
      dividerColor: Colors.grey,
      colorScheme: schemeFor(store.appTheme, Brightness.dark),
    );
    final mode = switch (store.themeMode) {
      ThemeMode.light => ThemeMode.light,
      ThemeMode.dark => ThemeMode.dark,
      _ => store.appTheme.dark ? ThemeMode.dark : ThemeMode.light,
    };
    return _RootHotkeys(
      child: MaterialApp(
        title: 'Alfarol',
        theme: light,
        darkTheme: dark,
        themeMode: mode,
        navigatorKey: _rootNav,
        home: const ConnectPage(),
      ),
    );
  }
}

// ---------- Connect (centered X + Y) ----------

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final server = TextEditingController(text: 'http://YOUR-SERVER:4533');
  final user = TextEditingController();
  final pass = TextEditingController();
  bool keepLogged = false;
  bool autoTrying = true;
  String? error;
  bool busy = false;

  static const _kServer = 'alfarol.server';
  static const _kUser = 'alfarol.user';
  static const _kPass = 'alfarol.pass';

  @override
  void initState() {
    super.initState();
    _tryAutoLogin();
  }

  Future<void> _tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_kServer);
    final u = prefs.getString(_kUser);
    final p = prefs.getString(_kPass);
    if (!mounted) return;
    if (s != null && u != null && p != null) {
      server.text = s;
      user.text = u;
      pass.text = p;
      setState(() => keepLogged = true);
      await _connect(auto: true);
    }
    if (mounted) setState(() => autoTrying = false);
  }

  Future<void> _connect({bool auto = false}) async {
    final controller = context.read<PlayerController>();
    final nav = Navigator.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = SubsonicApi(
        baseUrl: server.text.trim(),
        username: user.text.trim(),
        password: pass.text,
      );
      final ok = await api.ping();
      if (!mounted) return;
      if (!ok) {
        if (auto) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(_kServer);
          await prefs.remove(_kUser);
          await prefs.remove(_kPass);
        }
        setState(() => error = 'Wrong username or password');
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      if (keepLogged) {
        await prefs.setString(_kServer, server.text.trim());
        await prefs.setString(_kUser, user.text.trim());
        await prefs.setString(_kPass, pass.text);
      } else {
        await prefs.remove(_kServer);
        await prefs.remove(_kUser);
        await prefs.remove(_kPass);
      }
      controller.attach(api);
      if (!mounted) return;
      final host = Uri.tryParse(server.text.trim())?.host ?? server.text.trim();
      final store = context.read<ServerStore>();
      final existing = store.servers.where((s) =>
          s.baseUrl == server.text.trim() && s.username == user.text.trim());
      if (existing.isEmpty) {
        await store.add(ServerProfile(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: host,
          baseUrl: server.text.trim(),
          username: user.text.trim(),
          password: keepLogged ? pass.text : null,
        ));
      } else {
        final p = existing.first;
        p.name = host;
        if (keepLogged) p.password = pass.text;
        await store.update(p);
        await store.select(p.id);
      }
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const Shell()),
      );
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (autoTrying) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: HuskyMascot(size: 120, happy: true)),
                const SizedBox(height: 12),
                const Center(
                    child: Text('Alfarol',
                        style: TextStyle(
                            fontSize: 28, fontWeight: FontWeight.bold))),
                const SizedBox(height: 4),
                const Center(child: Text('Your husky DJ is ready')),
                const SizedBox(height: 24),
                TextField(
                    controller: server,
                    decoration: const InputDecoration(
                        labelText: 'Server URL', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: user,
                    decoration: const InputDecoration(
                        labelText: 'Username', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  decoration: const InputDecoration(
                      labelText: 'Password', border: OutlineInputBorder()),
                  obscureText: true,
                  onSubmitted: (_) => _connect(),
                ),
                const SizedBox(height: 16),
                if (error != null) ...[
                  Text(error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Checkbox(
                      value: keepLogged,
                      onChanged: (v) => setState(() => keepLogged = v ?? false),
                    ),
                    const Text('Keep me logged in'),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : _connect,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(busy ? 'Connecting…' : 'Connect'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- Shell: sidebar + topbar + bottom bar ----------

enum Section {
  home,
  radio,
  folders,
  local,
  songs,
  favorites,
  albums,
  artists,
  search,
  settings
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  Section section = Section.home;
  final searchCtl = TextEditingController();
  bool playlistsOpen = true;
  bool _forceExpanded = false;
  bool _forceCollapsed = false;
  Map<String, dynamic>? _openPlaylist;
  Map<String, dynamic>? _openAlbum;
  Future<List<Map<String, dynamic>>>? _playlistsFuture;
  final List<Section> _history = [Section.home];
  int _hi = 0;
  int _libraryKey = 0;

  Future<void> _switchServer(ServerProfile p) async {
    final serverStore = context.read<ServerStore>();
    final playerCtl = context.read<PlayerController>();
    if (!mounted) return;
    final passCtl = TextEditingController(text: p.password ?? '');
    if ((p.password ?? '').isEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Connect to ${p.name}'),
          content: TextField(
            controller: passCtl,
            decoration: const InputDecoration(labelText: 'Password'),
            obscureText: true,
            autofocus: true,
            onSubmitted: (_) => Navigator.pop(ctx, true),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Connect')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final api = SubsonicApi(
        baseUrl: p.baseUrl, username: p.username, password: passCtl.text);
    final okPing = await api.ping();
    if (!mounted) return;
    if (!okPing) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not reach ${p.name}')));
      return;
    }
    p.password = passCtl.text;
    await serverStore.update(p);
    await serverStore.select(p.id);
    TabFutureCache.clear();
    playerCtl.detach();
    playerCtl.attach(api);
    setState(() {
      _libraryKey++;
      _history
        ..clear()
        ..add(Section.home);
      _hi = 0;
      section = Section.home;
    });
    _reloadPlaylists();
  }

  @override
  void dispose() {
    searchCtl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _reloadPlaylists();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<PlayerController>()
          .setMaxBitrate(context.read<SettingsStore>().maxBitrate);
      context
          .read<PlayerController>()
          .setEngine(context.read<SettingsStore>().playerEngine);
      context.read<PlayerController>().localPathFor =
          (id) => context.read<OfflineStore>().pathFor(id);
      _pollNowPlaying();
    });
  }

  List<Map<String, dynamic>> _nowPlaying = [];
  String _nowPlayingKey = '';

  Future<void> _pollNowPlaying() async {
    final api = context.read<PlayerController>().api;
    if (api == null || !mounted) return;
    try {
      final all = await api.getNowPlaying();
      if (!mounted) return;
      final key = all
          .map((e) => '${e['id']}:${e['username'] ?? e['user'] ?? ''}')
          .join('|');
      if (key != _nowPlayingKey) {
        _nowPlayingKey = key;
        setState(() {
          _nowPlaying = all;
        });
      }
    } catch (_) {}
    if (!mounted) return;
    Future.delayed(const Duration(seconds: 15), _pollNowPlaying);
  }

  void _reloadPlaylists() {
    _playlistsFuture = context.read<PlayerController>().api!.getPlaylists();
    _PlaylistThumb.invalidate();
    setState(() {});
  }

  void _goSection(Section s) {
    if (s == section && _openPlaylist == null && _openAlbum == null) return;
    setState(() {
      if (_hi < _history.length - 1) {
        _history.removeRange(_hi + 1, _history.length);
      }
      _history.add(s);
      _hi = _history.length - 1;
      section = s;
      _openPlaylist = null;
      _openAlbum = null;
    });
  }

  void _goBack() {
    if (_openPlaylist != null) {
      setState(() => _openPlaylist = null);
      return;
    }
    if (_openAlbum != null) {
      setState(() => _openAlbum = null);
      return;
    }
    if (_hi > 0) {
      setState(() {
        _hi--;
        section = _history[_hi];
      });
    } else {
      Navigator.maybePop(context);
    }
  }

  void _goForward() {
    if (_hi < _history.length - 1) {
      setState(() {
        _hi++;
        section = _history[_hi];
        _openPlaylist = null;
        _openAlbum = null;
      });
    }
  }

  void _openSearch(String q) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
          child: SizedBox(
            width: 680,
            height: 560,
            child: SearchPage(
                initial: q.isEmpty ? null : q,
                onOpenAlbum: (a) {
                  Navigator.of(ctx).pop();
                  _openAlbumInline(a);
                }),
          ),
      ),
    );
  }

  void _openAlbumInline(Map<String, dynamic> a) => setState(() {
        _openAlbum = (_openAlbum?['id'] == a['id']) ? null : a;
        _openPlaylist = null;
      });

  void openSettings() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    const Expanded(
                        child: Text('Settings',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold))),
                    IconButton(
                      mouseCursor: SystemMouseCursors.click,
                      tooltip: 'Close',
                      icon: const Icon(Symbols.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                  child: SettingsPane(onSearch: (q) {
                Navigator.of(ctx).pop();
                _openSearch(q);
              })),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final wide = w > 700;
    if (w >= 1100 && _forceExpanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _forceExpanded) setState(() => _forceExpanded = false);
      });
    }
    final sidebarCollapsed =
        (w < 1100 || _forceCollapsed) && !_forceExpanded;
    final store = context.watch<SettingsStore>();
    final glassDecor = store.glass
        ? BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                store.appTheme.seed
                    .withValues(alpha: 0.35 * store.glassOpacity + 0.1),
                Theme.of(context).colorScheme.surface,
              ],
            ),
          )
        : null;
    return Scaffold(
      backgroundColor: store.glass ? Colors.transparent : null,
      body: Container(
        decoration: glassDecor,
        child: Column(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (wide)
                    Sidebar(
                      section: section,
                      collapsed: sidebarCollapsed,
                      onFold: () => setState(() {
                        _forceExpanded = true;
                        _forceCollapsed = false;
                      }),
                      onCollapse: () => setState(() {
                        _forceCollapsed = true;
                        _forceExpanded = false;
                      }),
                      playlistsFuture: _playlistsFuture,
                      playlistsOpen: playlistsOpen,
                      onTogglePlaylists: () =>
                          setState(() => playlistsOpen = !playlistsOpen),
                      onSection: _goSection,
                      onPlaylist: (p) => setState(() {
                        _openPlaylist =
                            (_openPlaylist?['id'] == p['id']) ? null : p;
                        _openAlbum = null;
                      }),
                      openPlaylistId: _openPlaylist?['id'] as String?,
                      onPlaylistsChanged: _reloadPlaylists,
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        TopBar(
                          onSettings: openSettings,
                          onSwitchServer: _switchServer,
                          nowPlaying: _nowPlaying,
                          searchCtl: searchCtl,
                          onSearch: _openSearch,
                          canBack: _hi > 0,
                          canForward: _hi < _history.length - 1,
                          onBack: _goBack,
                          onForward: _goForward,
                        ),
                        Expanded(
                          child: Container(
                            color: Theme.of(context).colorScheme.surfaceContainerLow,
                            child: KeyedSubtree(
                              key: ValueKey(_libraryKey),
                              child: _content(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const PlayerBar(),
            if (!wide)
              NavigationBar(
                selectedIndex: [
                  Section.home,
                  Section.search,
                  Section.songs,
                  Section.favorites,
                  Section.albums,
                  Section.artists,
                  Section.local
                ].indexOf(section).clamp(0, 6),
                onDestinationSelected: (i) => _goSection([
                  Section.home,
                  Section.search,
                  Section.songs,
                  Section.favorites,
                  Section.albums,
                  Section.artists,
                  Section.local
                ][i]),
                destinations: const [
                  NavigationDestination(
                      icon: Icon(Symbols.home),
                      selectedIcon: Icon(Symbols.home),
                      label: 'Home'),
                  NavigationDestination(
                      icon: Icon(Symbols.search),
                      selectedIcon: Icon(Symbols.search),
                      label: 'Search'),
                  NavigationDestination(
                      icon: Icon(Symbols.music_note),
                      selectedIcon: Icon(Symbols.music_note),
                      label: 'Songs'),
                  NavigationDestination(
                      icon: Icon(Symbols.favorite),
                      selectedIcon: Icon(Symbols.favorite),
                      label: 'Fav'),
                  NavigationDestination(
                      icon: Icon(Symbols.album),
                      selectedIcon: Icon(Symbols.album),
                      label: 'Albums'),
                  NavigationDestination(
                      icon: Icon(Symbols.artist),
                      selectedIcon: Icon(Symbols.artist),
                      label: 'Artists'),
                  NavigationDestination(
                      icon: Icon(Symbols.computer),
                      selectedIcon: Icon(Symbols.computer),
                      label: 'Local'),
                ],
              ),
          ],
        )
      ),
    );
  }

  Widget _content() {
    final openAlbum = _openAlbum;
    if (openAlbum != null) {
      return _AlbumInline(
        key: ValueKey('album:${openAlbum['id']}'),
        album: openAlbum,
        onBack: () => setState(() => _openAlbum = null),
        onOpenAlbum: _openAlbumInline,
      );
    }
    final open = _openPlaylist;
    if (open != null) {
      return _PlaylistInline(
        key: ValueKey('playlist:${open['id']}'),
        playlist: open,
        onBack: () => setState(() => _openPlaylist = null),
        onOpenAlbum: _openAlbumInline,
      );
    }
    return switch (section) {
      Section.home => HomeTab(onOpenAlbum: _openAlbumInline),
      Section.radio => const RadioTab(),
      Section.folders => FoldersTab(onOpenAlbum: _openAlbumInline),
      Section.local => LocalTab(onOpenAlbum: _openAlbumInline),
      Section.songs => SongsTab(onOpenAlbum: _openAlbumInline),
      Section.favorites => FavoritesTab(onOpenAlbum: _openAlbumInline),
      Section.albums => AlbumsTab(onOpen: _openAlbumInline),
      Section.artists => ArtistsTab(onOpenAlbum: _openAlbumInline),
      Section.search => SearchViewPage(
          onOpenSearch: _openSearch, onOpenAlbum: _openAlbumInline),
      Section.settings => SettingsPane(onSearch: _openSearch),
    };
  }
}

class _PlaylistInline extends StatefulWidget {
  const _PlaylistInline(
      {super.key,
      required this.playlist,
      required this.onBack,
      this.onOpenAlbum});

  final Map<String, dynamic> playlist;
  final VoidCallback onBack;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<_PlaylistInline> createState() => _PlaylistInlineState();
}

class _PlaylistInlineState extends State<_PlaylistInline> {
  Future<Map<String, dynamic>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool force = false}) {
    final api = context.read<PlayerController>().api!;
    _future = force
        ? TabFutureCache.refresh('playlist:${widget.playlist['id']}',
            () => api.getPlaylist(widget.playlist['id'] as String))
        : TabFutureCache.get('playlist:${widget.playlist['id']}',
            () => api.getPlaylist(widget.playlist['id'] as String));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api!;
    return RefreshIndicator(
      onRefresh: () async => _load(force: true),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
            child: Row(
              children: [
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Back',
                  icon: const Icon(Symbols.arrow_back),
                  onPressed: widget.onBack,
                ),
                Expanded(
                  child: Text('${widget.playlist['name'] ?? 'Playlist'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text('Failed: ${snap.error}'));
                }
                final songs = ((snap.data?['entry'] as List?) ?? [])
                    .cast<Map<String, dynamic>>();
                final total = songs.fold(
                    Duration.zero,
                    (d, s) =>
                        d +
                        Duration(
                            seconds: ((s['duration'] ?? 0) as num).toInt()));
                return SongCollectionView(
                  title: '${widget.playlist['name'] ?? 'Playlist'}',
                  stats: '${songs.length} tracks · ${fmtDuration(total)}',
                  coverUrl: randomCover(api, songs,
                      seed: 'playlist:${widget.playlist['id']}'.hashCode),
                  songs: songs,
                  showNumbers: true,
                  onPlayAll:
                      songs.isEmpty ? null : () => player.playSongs(songs),
                  onDownloadAll: songs.isEmpty
                      ? null
                      : () async {
                          final off = context.read<OfflineStore>();
                          var n = 0;
                          for (final s in songs) {
                            if (await off.downloadTrack(api, s)) n++;
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text(
                                        'Downloaded $n of ${songs.length} tracks')));
                          }
                        },
                  onPlay: (visible, start) =>
                      player.playSongs(visible, start: start),
                  onOpenAlbum: widget.onOpenAlbum,
                  onRemove: (song) async {
                    final idx =
                        songs.indexWhere((s) => s['id'] == song['id']);
                    if (idx < 0) return;
                    await api.updatePlaylist(
                        widget.playlist['id'] as String,
                        songIndexesToRemove: [idx]);
                    _load(force: true);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AlbumInline extends StatefulWidget {
  const _AlbumInline(
      {super.key,
      required this.album,
      required this.onBack,
      this.onOpenAlbum});

  final Map<String, dynamic> album;
  final VoidCallback onBack;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<_AlbumInline> createState() => _AlbumInlineState();
}

class _AlbumInlineState extends State<_AlbumInline> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context
        .read<PlayerController>()
        .api!
        .getAlbumSongs(widget.album['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
          child: Row(
            children: [
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: 'Back',
                icon: const Icon(Symbols.arrow_back),
                onPressed: widget.onBack,
              ),
              Expanded(
                child: Text(
                    '${widget.album['name'] ?? widget.album['title'] ?? 'Album'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Center(child: Text('Failed: ${snap.error}'));
              }
              final songs = snap.data ?? [];
              final total = songs.fold(
                  Duration.zero,
                  (d, s) => d +
                      Duration(
                          seconds: ((s['duration'] ?? 0) as num).toInt()));
              return SongCollectionView(
                title:
                    '${widget.album['name'] ?? widget.album['title'] ?? 'Album'}',
                stats:
                    '${widget.album['artist'] ?? ''} · ${songs.length} tracks · ${fmtDuration(total)}',
                coverUrl: randomCover(api, songs,
                    seed: 'album:${widget.album['id']}'.hashCode),
                songs: songs,
                showNumbers: true,
                onPlayAll:
                    songs.isEmpty ? null : () => player.playSongs(songs),
                onDownloadAll: songs.isEmpty
                    ? null
                    : () async {
                        final off = context.read<OfflineStore>();
                        var n = 0;
                        for (final s in songs) {
                          if (await off.downloadTrack(api, s)) n++;
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(
                                  'Downloaded $n of ${songs.length} tracks')));
                        }
                      },
                onPlay: (visible, start) =>
                    player.playSongs(visible, start: start),
                onOpenAlbum: widget.onOpenAlbum,
              );
            },
          ),
        ),
      ],
    );
  }
}

class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.onSettings,
    required this.onSwitchServer,
    this.nowPlaying = const [],
    required this.searchCtl,
    required this.onSearch,
    required this.canBack,
    required this.canForward,
    required this.onBack,
    required this.onForward,
  });

  final VoidCallback onSettings;
  final Future<void> Function(ServerProfile p) onSwitchServer;
  final List<Map<String, dynamic>> nowPlaying;
  final TextEditingController searchCtl;
  final void Function(String q) onSearch;
  final bool canBack;
  final bool canForward;
  final VoidCallback onBack;
  final VoidCallback onForward;

  @override
  Widget build(BuildContext context) {
    final servers = context.watch<ServerStore>();
    final current = servers.current;
    return DragToMoveArea(
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: LayoutBuilder(
          builder: (context, cons) {
            final compact = cons.maxWidth < 900;
            final btnStyle = IconButton.styleFrom(
              minimumSize: const Size(32, 32),
              padding: const EdgeInsets.all(4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            );
            final iconSize = compact ? 17.0 : 18.0;
            final gap = compact ? 2.0 : 6.0;
            final searchBox = SizedBox(
              width: compact ? 160 : 240,
              child: TextField(
                controller: searchCtl,
                mouseCursor: SystemMouseCursors.text,
                decoration: InputDecoration(
                  hintText: 'Search (Ctrl+F)',
                  prefixIcon: const Icon(Symbols.search, size: 20),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  isDense: true,
                ),
                onSubmitted: onSearch,
              ),
            );
            return Stack(
              children: [
                Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconButton(
                  style: btnStyle,
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Back',
                  icon: Icon(Symbols.arrow_back, size: iconSize),
                  onPressed: canBack ? onBack : null,
                ),
                IconButton(
                  style: btnStyle,
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Forward',
                  icon: Icon(Symbols.arrow_forward, size: iconSize),
                  onPressed: canForward ? onForward : null,
                ),
                const Spacer(),
            if (nowPlaying.isNotEmpty) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: gap),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Now playing (${nowPlaying.length})'),
                        content: SizedBox(
                          width: 420,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final e in nowPlaying)
                                ListTile(
                                  dense: true,
                                  leading: const CircleAvatar(
                                    backgroundColor: Colors.green,
                                    radius: 6,
                                  ),
                                  title: Text('${e['title'] ?? '?'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                      '${e['username'] ?? e['user'] ?? '?'} · ${e['artist'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Close')),
                        ],
                      ),
                    ),
                    child: Tooltip(
                      message:
                          '${nowPlaying.length} live session${nowPlaying.length == 1 ? '' : 's'}',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Colors.greenAccent.shade400,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.greenAccent.withValues(alpha: 0.9),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text('${nowPlaying.length}',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Padding(
              padding: EdgeInsets.symmetric(horizontal: gap),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: PopupMenuButton<String>(
                  tooltip: 'Library source',
                  style: const ButtonStyle(
                    mouseCursor: WidgetStatePropertyAll(
                        SystemMouseCursors.click),
                  ),
                  child: Chip(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding:
                        const EdgeInsets.symmetric(horizontal: 4),
                    visualDensity: VisualDensity.compact,
                    avatar: CircleAvatar(
                        radius: 10,
                        child: Text(
                            (current?.name.isNotEmpty == true
                                    ? current!.name[0]
                                    : 'N')
                                .toUpperCase(),
                            style: const TextStyle(fontSize: 10))),
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(current?.name ?? 'server',
                            style: const TextStyle(fontSize: 12)),
                        const Icon(Symbols.arrow_drop_down, size: 16),
                      ],
                    ),
                  ),
                  onSelected: (v) async {
                    if (v == '__manage__') {
                      if (context.mounted) {
                        await showDialog(
                            context: context,
                            builder: (_) => const ManageServersDialog());
                      }
                      return;
                    }
                    final p = servers.servers.where((s) => s.id == v);
                    if (p.isNotEmpty) await onSwitchServer(p.first);
                  },
                  itemBuilder: (_) => [
                    for (final s in servers.servers)
                      PopupMenuItem(
                        value: s.id,
                        mouseCursor: SystemMouseCursors.click,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Row(
                            children: [
                              if (s.id == servers.currentId)
                                const Icon(Symbols.check, size: 18),
                              if (s.id == servers.currentId)
                                const SizedBox(width: 6),
                              Expanded(
                                  child:
                                      Text('${s.name} (${s.username})')),
                            ],
                          ),
                        ),
                      ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: '__manage__',
                      mouseCursor: SystemMouseCursors.click,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Row(children: [
                          Icon(Symbols.settings, size: 18),
                          SizedBox(width: 6),
                          Text('Manage servers…'),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: gap),
              child: IconButton(
                style: btnStyle,
                mouseCursor: SystemMouseCursors.click,
                icon: Icon(Symbols.settings, size: iconSize),
                tooltip: 'Settings',
                onPressed: onSettings,
              ),
            ),
            const SizedBox(width: 2),
            Container(
              width: 1,
              height: 18,
              color: Theme.of(context).dividerColor,
            ),
            const SizedBox(width: 2),
            IconButton(
              style: btnStyle,
              mouseCursor: SystemMouseCursors.click,
              icon: Icon(Symbols.remove, size: iconSize),
              tooltip: 'Minimize',
              onPressed: () => windowManager.minimize(),
            ),
            IconButton(
              style: btnStyle,
              mouseCursor: SystemMouseCursors.click,
              icon: Icon(Symbols.crop_square, size: iconSize),
              tooltip: 'Maximize',
              onPressed: () async {
                if (await windowManager.isMaximized()) {
                  await windowManager.unmaximize();
                } else {
                  await windowManager.maximize();
                }
              },
            ),
            IconButton(
              style: btnStyle,
              mouseCursor: SystemMouseCursors.click,
              icon: Icon(Symbols.close, size: iconSize),
              tooltip: 'Close',
              onPressed: () => windowManager.close(),
            ),
                  ],
                ),
                Positioned.fill(
                  child: Center(child: searchBox),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class ManageServersDialog extends StatefulWidget {
  const ManageServersDialog({super.key});

  @override
  State<ManageServersDialog> createState() => _ManageServersDialogState();
}

class _ManageServersDialogState extends State<ManageServersDialog> {
  final Map<String, bool> _adminById = {};
  final Set<String> _checkingAdmin = {};
  final Map<String, bool> _restartingById = {};

  Future<void> _ensureAdmin(ServerProfile s) async {
    if (_adminById.containsKey(s.id) || _checkingAdmin.contains(s.id)) return;
    if ((s.password ?? '').isEmpty) {
      _adminById[s.id] = false;
      return;
    }
    _checkingAdmin.add(s.id);
    try {
      final api = SubsonicApi(
          baseUrl: s.baseUrl, username: s.username, password: s.password ?? '');
      final admin = await api.isAdmin();
      if (mounted) setState(() => _adminById[s.id] = admin);
    } catch (_) {
      if (mounted) setState(() => _adminById[s.id] = false);
    } finally {
      _checkingAdmin.remove(s.id);
    }
  }

  Future<void> _restartService(BuildContext context, ServerProfile s) async {
    if (_restartingById[s.id] == true) return;
    setState(() => _restartingById[s.id] = true);
    final api = SubsonicApi(
        baseUrl: s.baseUrl, username: s.username, password: s.password ?? '');
    final ok = await api.startScan();
    if (!context.mounted) return;
    setState(() => _restartingById[s.id] = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Library scan started on ${s.name}'
            : 'Could not restart ${s.name}')));
  }

  Future<void> _edit(
      BuildContext context, ServerStore store, ServerProfile? p) async {
    final name = TextEditingController(text: p?.name ?? '');
    final url =
        TextEditingController(text: p?.baseUrl ?? 'http://YOUR-SERVER:4533');
    final user = TextEditingController(text: p?.username ?? '');
    final pass = TextEditingController(text: p?.password ?? '');
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(p == null ? 'Add server' : 'Edit server'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Name')),
              TextField(
                  controller: url,
                  decoration: const InputDecoration(labelText: 'Server URL')),
              TextField(
                  controller: user,
                  decoration: const InputDecoration(labelText: 'Username')),
              TextField(
                  controller: pass,
                  decoration: const InputDecoration(labelText: 'Password'),
                  obscureText: true),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: () async {
                  final api = SubsonicApi(
                      baseUrl: url.text.trim(),
                      username: user.text.trim(),
                      password: pass.text);
                  setLocal(() => error = null);
                  final okPing = await api.ping();
                  setLocal(() =>
                      error = okPing ? null : 'Could not reach that server');
                  if (okPing && ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Test')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (p == null) {
      await store.add(ServerProfile(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name.text.trim().isEmpty
            ? Uri.tryParse(url.text.trim())?.host ?? 'server'
            : name.text.trim(),
        baseUrl: url.text.trim(),
        username: user.text.trim(),
        password: pass.text.isEmpty ? null : pass.text,
      ));
    } else {
      p.name = name.text.trim();
      p.baseUrl = url.text.trim();
      p.username = user.text.trim();
      p.password = pass.text.isEmpty ? null : pass.text;
      await store.update(p);
      _adminById.remove(p.id);
      _checkingAdmin.remove(p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ServerStore>();
    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Servers')),
          IconButton(
              mouseCursor: SystemMouseCursors.click,
              tooltip: 'Close',
              icon: const Icon(Symbols.close),
              onPressed: () => Navigator.pop(context)),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in store.servers)
              Builder(builder: (ctx) {
                _ensureAdmin(s);
                final isAdmin = _adminById[s.id] == true;
                final restarting = _restartingById[s.id] == true;
                return ListTile(
                  leading: CircleAvatar(
                      child: Text(
                          s.name.isNotEmpty ? s.name[0].toUpperCase() : '?')),
                  title: Text(s.name),
                  subtitle: Text(
                      '${s.username}@${Uri.tryParse(s.baseUrl)?.host ?? s.baseUrl}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isAdmin)
                        restarting
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2))
                            : IconButton(
                                mouseCursor: SystemMouseCursors.click,
                                tooltip: 'Restart service',
                                icon: const Icon(Symbols.refresh),
                                onPressed: () =>
                                    _restartService(context, s)),
                      IconButton(
                          mouseCursor: SystemMouseCursors.click,
                          tooltip: 'Edit',
                          icon: const Icon(Symbols.edit),
                          onPressed: () => _edit(context, store, s)),
                      IconButton(
                          mouseCursor: SystemMouseCursors.click,
                          tooltip: 'Delete',
                          icon: const Icon(Symbols.delete),
                          onPressed: () => store.remove(s.id)),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom().copyWith(
                mouseCursor: const WidgetStatePropertyAll(
                    SystemMouseCursors.click),
              ),
              onPressed: () => _edit(context, store, null),
              icon: const Icon(Symbols.add),
              label: const Text('Add server'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistThumb extends StatefulWidget {
  const _PlaylistThumb({required this.playlistId});

  final String playlistId;

  static final Map<String, Future<List<Map<String, dynamic>>>> _cache = {};

  static void invalidate() => _cache.clear();

  @override
  State<_PlaylistThumb> createState() => _PlaylistThumbState();
}

class _PlaylistThumbState extends State<_PlaylistThumb> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _PlaylistThumb._cache.putIfAbsent(widget.playlistId, () async {
      try {
        final api = context.read<PlayerController>().api!;
        final pl = await api.getPlaylist(widget.playlistId);
        return ((pl['entry'] as List?) ?? []).cast<Map<String, dynamic>>();
      } catch (_) {
        return <Map<String, dynamic>>[];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.watch<PlayerController>().api;
    if (api == null) return const Icon(Symbols.playlist_play, size: 20);
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        final songs = snap.data ?? [];
        if (songs.isEmpty) {
          return const Icon(Symbols.playlist_play, size: 20);
        }
        final base = widget.playlistId.hashCode.abs();
        String urlFor(int k) {
          final list = songs
              .where((s) => (s['coverArt'] ?? s['albumId']) != null)
              .toList();
          final pool = list.isEmpty ? songs : list;
          final pick = pool[(base + k * 7) % pool.length];
          return api.coverUrl(
              ((pick['coverArt'] ?? pick['albumId'] ?? pick['id'])).toString(),
              size: 100);
        }

        Widget thumb(int k, double left) => Positioned(
              left: left,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: Theme.of(context).colorScheme.surface, width: 2),
                ),
                child: Cover(url: urlFor(k), size: 24, radius: 4),
              ),
            );
        return SizedBox(
          width: 56,
          height: 28,
          child: Stack(
            children: [thumb(0, 0), thumb(1, 16), thumb(2, 32)],
          ),
        );
      },
    );
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.section,
    required this.collapsed,
    required this.onFold,
    required this.playlistsFuture,
    required this.playlistsOpen,
    required this.onTogglePlaylists,
    required this.onSection,
    required this.onPlaylist,
    this.openPlaylistId,
    required this.onPlaylistsChanged,
    required this.onCollapse,
  });

  final Section section;
  final bool collapsed;
  final VoidCallback onFold;
  final VoidCallback onCollapse;
  final Future<List<Map<String, dynamic>>>? playlistsFuture;
  final bool playlistsOpen;
  final VoidCallback onTogglePlaylists;
  final void Function(Section s) onSection;
  final void Function(Map<String, dynamic> p) onPlaylist;
  final String? openPlaylistId;
  final VoidCallback onPlaylistsChanged;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    Widget item(Section s, IconData icon, String label, {String? tooltip}) =>
        ListTile(
          mouseCursor: SystemMouseCursors.click,
          dense: true,
          selected: section == s,
          selectedTileColor: color.primaryContainer.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          leading: Icon(icon),
          title: collapsed ? null : Text(label),
          trailing: null,
          onTap: () => onSection(s),
        );
    Widget railBtn(Section s, IconData icon, String label) => IconButton(
          tooltip: label,
          style: section == s
              ? IconButton.styleFrom(
                  backgroundColor:
                      color.primaryContainer.withValues(alpha: 0.4))
              : null,
          icon: Icon(icon),
          onPressed: () => onSection(s),
        );
    return Stack(
      children: [
        SizedBox(
          width: collapsed
              ? 64
              : context.watch<SettingsStore>().sidebarWidth,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Row(
                  children: [
                    const Spacer(),
                    IconButton(
                      mouseCursor: SystemMouseCursors.click,
                      tooltip: collapsed
                          ? 'Expand sidebar'
                          : 'Collapse sidebar',
                      icon: Icon(collapsed
                          ? Symbols.menu_open
                          : Symbols.menu),
                      onPressed: collapsed ? onFold : onCollapse,
                    ),
                  ],
                ),
              ),
          Expanded(
            child: collapsed
                ? ListView(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      IconButton(
                        mouseCursor: SystemMouseCursors.click,
                        tooltip: 'Expand sidebar',
                        icon: const Icon(Symbols.menu_open),
                        onPressed: onFold,
                      ),
                      railBtn(Section.home, Symbols.home, 'Home'),
                      railBtn(Section.radio, Symbols.radio, 'Radio'),
                      railBtn(Section.folders, Symbols.folder, 'Folders'),
                      railBtn(Section.local, Symbols.computer, 'Local'),
                      const Divider(),
                      railBtn(Section.songs, Symbols.music_note, 'Songs'),
                      railBtn(Section.favorites, Symbols.favorite, 'Favorites'),
                      railBtn(Section.albums, Symbols.album, 'Albums'),
                      railBtn(Section.artists, Symbols.artist, 'Artists'),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
                        child: Text('Discover',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      item(Section.home, Symbols.home, 'Home'),
                      item(Section.radio, Symbols.radio, 'Radio'),
                      item(Section.folders, Symbols.folder, 'Folders'),
                      item(Section.local, Symbols.computer, 'Local'),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
                        child: Text('My Music',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      item(Section.songs, Symbols.music_note, 'Songs'),
                      item(Section.favorites, Symbols.favorite, 'Favorites'),
                      item(Section.albums, Symbols.album, 'Albums'),
                      item(Section.artists, Symbols.artist, 'Artists'),
                      ListTile(
                        dense: true,
                        leading: const Icon(Symbols.library_music),
                        title: const Text('Playlists',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              mouseCursor: SystemMouseCursors.click,
                              tooltip: 'New playlist',
                              icon: const Icon(Symbols.add, size: 18),
                              onPressed: () async {
                                final api =
                                    context.read<PlayerController>().api!;
                                final name = TextEditingController();
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('New playlist'),
                                    content: TextField(
                                        controller: name,
                                        decoration: const InputDecoration(
                                            labelText: 'Name'),
                                        autofocus: true),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Create')),
                                    ],
                                  ),
                                );
                                if (ok == true && name.text.trim().isNotEmpty) {
                                  await api.createPlaylist(name.text.trim());
                                  onPlaylistsChanged();
                                }
                              },
                            ),
                            IconButton(
                              mouseCursor: SystemMouseCursors.click,
                              tooltip: playlistsOpen ? 'Collapse' : 'Expand',
                              icon: Icon(
                                  playlistsOpen
                                      ? Symbols.expand_less
                                      : Symbols.expand_more,
                                  size: 18),
                              onPressed: onTogglePlaylists,
                            ),
                          ],
                        ),
                      ),
                      if (playlistsOpen)
                        FutureBuilder<List<Map<String, dynamic>>>(
                          future: playlistsFuture,
                          builder: (context, snap) {
                            final lists = snap.data ?? [];
                            return Column(
                              children: [
                                for (final p in lists)
                                  ListTile(
                                    mouseCursor: SystemMouseCursors.click,
                                    dense: true,
                                    selected:
                                        openPlaylistId == p['id'],
                                    selectedTileColor: color.primaryContainer
                                        .withValues(alpha: 0.4),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(8)),
                                    leading: _PlaylistThumb(
                                        playlistId: p['id'] as String),
                                    title: Text('${p['name'] ?? '?'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    onTap: () => onPlaylist(p),
                                  ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
              ),
            ],
          ),
          ),
          if (!collapsed)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) {
                    final store = context.read<SettingsStore>();
                    store.setSidebarWidth(
                        store.sidebarWidth + d.delta.dx);
                  },
                  child: const SizedBox(width: 8),
                ),
              ),
            ),
        ]
      );
  }
}

// ---------- Settings ----------

class SettingsPane extends StatelessWidget {
  const SettingsPane({super.key, required this.onSearch});

  final void Function(String q)? onSearch;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(icon: Icon(Symbols.tune), text: 'Playback'),
              Tab(icon: Icon(Symbols.palette), text: 'Appearance'),
              Tab(icon: Icon(Symbols.manage_accounts), text: 'Account'),
              Tab(icon: Icon(Symbols.keyboard), text: 'Shortcuts'),
              Tab(icon: Icon(Symbols.info), text: 'About'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                const _PlaybackSettings(),
                const _AppearanceSettings(),
                const _AccountSettings(),
                _ShortcutsSettings(),
                const _AboutSettings(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutsSettings extends StatelessWidget {
  const _ShortcutsSettings();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final h in store.hotkeys)
          ListTile(
            leading: const Icon(Symbols.keyboard),
            title: Text(_hotkeyActionLabels['${h['action']}'] ??
                '${h['action']}'),
            subtitle:
                Text(h['builtin'] == true ? 'Built-in' : 'Custom'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(hotkeyComboText(h)),
                if (h['builtin'] != true)
                  IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    tooltip: 'Remove',
                    icon: const Icon(Symbols.delete, size: 20),
                    onPressed: () => store.removeHotkey('${h['id']}'),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => showDialog(
              context: context,
              builder: (ctx) => const _AddShortcutDialog(),
            ),
            icon: const Icon(Symbols.add, size: 20),
            label: const Text('Add shortcut'),
          ),
        ),
      ],
    );
  }
}

class _AddShortcutDialog extends StatefulWidget {
  const _AddShortcutDialog();

  @override
  State<_AddShortcutDialog> createState() => _AddShortcutDialogState();
}

class _AddShortcutDialogState extends State<_AddShortcutDialog> {
  String _action = 'search';
  int? _keyId;
  String? _label;
  bool _ctrl = false;
  bool _alt = false;
  bool _shift = false;
  bool _meta = false;

  String get _combo {
    final parts = <String>[];
    if (_ctrl) parts.add('Ctrl');
    if (_alt) parts.add('Alt');
    if (_shift) parts.add('Shift');
    if (_meta) parts.add('Meta');
    parts.add(_label ?? '?');
    return parts.join('+');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add shortcut'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _action,
              decoration: const InputDecoration(labelText: 'Action'),
              items: [
                for (final a in SettingsStore.hotkeyActions)
                  DropdownMenuItem(
                    value: a,
                    child: Text(_hotkeyActionLabels[a] ?? a),
                  ),
              ],
              onChanged: (v) =>
                  setState(() => _action = v ?? _action),
            ),
            const SizedBox(height: 12),
            Focus(
              autofocus: true,
              onKeyEvent: (node, e) {
                if (e is KeyDownEvent) {
                  final hw = HardwareKeyboard.instance;
                  final label = e.logicalKey.keyLabel.isEmpty
                      ? '0x${e.logicalKey.keyId.toRadixString(16)}'
                      : e.logicalKey.keyLabel;
                  setState(() {
                    _keyId = e.logicalKey.keyId;
                    _label = label;
                    _ctrl = hw.isControlPressed;
                    _alt = hw.isAltPressed;
                    _shift = hw.isShiftPressed;
                    _meta = hw.isMetaPressed;
                  });
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Press keys',
                  border: OutlineInputBorder(),
                ),
                child: Text(
                  _keyId == null ? 'Click here and press keys' : _combo,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _keyId == null
              ? null
              : () async {
                  final store = context.read<SettingsStore>();
                  final candidate = activatorFor({
                    'keyId': _keyId,
                    'label': _label,
                    'control': _ctrl,
                    'alt': _alt,
                    'shift': _shift,
                    'meta': _meta,
                  });
                  final taken = store.hotkeys.any((h) =>
                      activatorFor(h) == candidate);
                  if (taken) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content:
                              Text('$_combo is already in use')));
                    return;
                  }
                  await store.addHotkey({
                    'id':
                        'custom-${DateTime.now().millisecondsSinceEpoch}',
                    'action': _action,
                    'keyId': _keyId,
                    'label': _label,
                    'control': _ctrl,
                    'alt': _alt,
                    'shift': _shift,
                    'meta': _meta,
                  });
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _PlaybackSettings extends StatelessWidget {
  const _PlaybackSettings();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final store = context.watch<SettingsStore>();
    final offline = context.watch<OfflineStore>();
    const options = {
      0: 'Original',
      128: '128 kbps',
      192: '192 kbps',
      320: '320 kbps'
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 24, 16),
      children: [
        ListTile(
          leading: const Icon(Symbols.tune),
          title: const Text('Player bar look'),
          subtitle: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                  value: 'classic',
                  icon: Icon(Symbols.linear_scale),
                  label: Text('Classic')),
              ButtonSegment(
                  value: 'wave',
                  icon: Icon(Symbols.waves),
                  label: Text('Wave')),
              ButtonSegment(
                  value: 'waveform',
                  icon: Icon(Symbols.graphic_eq),
                  label: Text('Waveform')),
            ],
            selected: {store.barStyle},
            onSelectionChanged: (v) => store.setBarStyle(v.first),
          ),
        ),
        ListTile(
          leading: const Icon(Symbols.play_arrow),
          title: const Text('Player engine'),
          subtitle: const Text(
              'Web streams like a browser, mpv is the native player'),
          trailing: DropdownButton<String>(
            value: store.playerEngine,
            items: const [
              DropdownMenuItem(value: 'web', child: Text('Web')),
              DropdownMenuItem(value: 'mpv', child: Text('MPV')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              await store.setPlayerEngine(v);
              player.setEngine(v);
            },
          ),
        ),
        ListTile(
          leading: const Icon(Symbols.graphic_eq),
          title: const Text('Transcoding'),
          subtitle: const Text('Server-side bitrate limit for streams'),
          trailing: DropdownButton<int>(
            value: options.containsKey(store.maxBitrate) ? store.maxBitrate : 0,
            items: [
              for (final e in options.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) async {
              if (v == null) return;
              await store.setMaxBitrate(v);
              player.setMaxBitrate(v);
            },
          ),
        ),
        ListTile(
          leading: const Icon(Symbols.volume_up),
          title: const Text('Volume'),
          subtitle: Slider(
            mouseCursor: SystemMouseCursors.click,
            value: player.volume,
            onChanged: (v) => player.setVolume(v),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Symbols.shuffle),
          title: const Text('Shuffle'),
          value: player.shuffle,
          onChanged: (_) => player.toggleShuffle(),
        ),
        const Divider(),
        SwitchListTile(
          secondary: const Icon(Symbols.offline_bolt),
          title: const Text('Offline mode'),
          subtitle: const Text('Play only downloaded songs'),
          value: store.offlineMode,
          onChanged: (v) => store.setOfflineMode(v),
        ),
        FutureBuilder<int>(
          future: offline.sizeBytes(),
          builder: (context, snap) {
            final mb = ((snap.data ?? 0) / 1048576).toStringAsFixed(1);
            return ListTile(
              leading: const Icon(Symbols.download),
              title: const Text('Downloaded songs'),
              subtitle: Text('${offline.count} tracks · $mb MB'),
              trailing: TextButton(
                onPressed: offline.count == 0
                    ? null
                    : () async {
                        for (final id in List.of(offline.tracks.keys)) {
                          await offline.remove(id);
                        }
                      },
                child: const Text('Clear all'),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _SchemeCard extends StatelessWidget {
  const _SchemeCard(
      {required this.theme, required this.selected, required this.onTap});

  final AppThemeDef theme;
  final bool selected;
  final VoidCallback onTap;

  static ColorScheme _scheme(AppThemeDef t, Brightness b) =>
      schemeFor(t, b);

  Widget _swatches(ColorScheme s, String tag) {
    return Row(
      children: [
        SizedBox(
            width: 34,
            child: Text(tag,
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
        for (final c in [s.primary, s.secondary, s.tertiary, s.surface])
          Expanded(
            child: Container(
              height: 22,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.4)),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: selected
            ? BorderSide(color: scheme.primary, width: 2)
            : BorderSide(color: Colors.grey.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(theme.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  if (selected)
                    Icon(Symbols.check_circle,
                        size: 18, color: scheme.primary)
                  else
                    Icon(
                        theme.dark ? Symbols.dark_mode : Symbols.light_mode,
                        size: 16),
                ],
              ),
              const SizedBox(height: 6),
              _swatches(_scheme(theme, Brightness.light), 'Light'),
              const SizedBox(height: 4),
              _swatches(_scheme(theme, Brightness.dark), 'Dark'),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings();
  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    Widget opt(ThemeMode mode, IconData icon, String label) =>
        RadioGroup<ThemeMode>(
          groupValue: store.themeMode,
          onChanged: (v) {
            if (v != null) store.setThemeMode(v);
          },
          child: RadioListTile<ThemeMode>(
            secondary: Icon(icon),
            title: Text(label),
            value: mode,
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 24, 16),
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Theme', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate:
              const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260,
                  childAspectRatio: 2.1,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8),
          itemCount: appThemes.length,
          itemBuilder: (_, i) {
            final t = appThemes[i];
            return _SchemeCard(
              theme: t,
              selected: store.appThemeId == t.id,
              onTap: () => store.setAppTheme(t.id),
            );
          },
        ),
        const SizedBox(height: 8),
        opt(ThemeMode.system, Symbols.devices, 'Follow system'),
        opt(ThemeMode.light, Symbols.light_mode, 'Light'),
        opt(ThemeMode.dark, Symbols.dark_mode, 'Dark'),
        const Divider(),
        SwitchListTile(
          secondary: const Icon(Symbols.blur_on),
          title: const Text('Transparency + blur'),
          subtitle: const Text('Frosted surfaces on bars and panels'),
          value: store.glass,
          onChanged: (v) => store.setGlass(v),
        ),
        if (store.glass) ...[
          ListTile(
            leading: const Icon(Symbols.opacity),
            title: Text('Opacity ${(store.glassOpacity * 100).toInt()}%'),
            subtitle: Slider(
              mouseCursor: SystemMouseCursors.click,
              min: 0.2,
              max: 1.0,
              value: store.glassOpacity,
              onChanged: (v) => store.setGlass(true, opacity: v),
            ),
          ),
          ListTile(
            leading: const Icon(Symbols.blur_on),
            title: Text('Blur ${store.glassBlur.toInt()}'),
            subtitle: Slider(
              mouseCursor: SystemMouseCursors.click,
              min: 0,
              max: 30,
              value: store.glassBlur,
              onChanged: (v) => store.setGlass(true, blur: v),
            ),
          ),
        ],
        const Divider(),
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Codec badge',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        SwitchListTile(
          secondary: const Icon(Symbols.visibility),
          title: const Text('Show badge in playbar'),
          subtitle: const Text('Codec pill next to the now-playing title'),
          value: store.badgePlaybar,
          onChanged: (v) => store.setBadgePlaybar(v),
        ),
        SwitchListTile(
          secondary: const Icon(Symbols.auto_awesome),
          title: const Text('Shimmer sweep'),
          subtitle: const Text('Animated shine (off = calm glow sweep)'),
          value: store.badgeShimmer,
          onChanged: (v) => store.setBadgeShimmer(v),
        ),
        SwitchListTile(
          secondary: const Icon(Symbols.format_color_fill),
          title: const Text('Solid background'),
          subtitle: const Text('Filled pill (off = outline)'),
          value: store.badgeSolid,
          onChanged: (v) => store.setBadgeSolid(v),
        ),
      ],
    );
  }
}

class _AccountSettings extends StatelessWidget {
  const _AccountSettings();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final servers = context.watch<ServerStore>();
    final local = context.watch<LocalStore>();
    final pathCtl = TextEditingController();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 24, 16),
      children: [
        const Center(child: HuskyMascot(size: 72)),
        const SizedBox(height: 8),
        const Text('Servers', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final s in servers.servers)
          ListTile(
            mouseCursor: SystemMouseCursors.click,
            leading: CircleAvatar(
                backgroundColor: s.id == servers.currentId
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                child: Text(s.name.isNotEmpty ? s.name[0].toUpperCase() : '?')),
            title: Text(s.name),
            subtitle: Text(
                '${s.username}@${Uri.tryParse(s.baseUrl)?.host ?? s.baseUrl}'),
            trailing:
                s.id == servers.currentId ? const Icon(Symbols.check) : null,
            onTap: () {},
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () async {
              await showDialog(
                  context: context,
                  builder: (_) => const ManageServersDialog());
            },
            icon: const Icon(Symbols.settings),
            label: const Text('Manage servers…'),
          ),
        ),
        const Divider(),
        const Text('This device',
            style: TextStyle(fontWeight: FontWeight.bold)),
        if (local.folders.isEmpty)
          const ListTile(
              leading: Icon(Symbols.computer),
              title: Text('No local folders yet')),
        for (final f in local.folders)
          ListTile(
            leading: const Icon(Symbols.folder),
            title: Text(f),
            trailing: IconButton(
              tooltip: 'Remove',
              icon: const Icon(Symbols.delete),
              onPressed: () => local.removeFolder(f),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: pathCtl,
                decoration: const InputDecoration(
                  hintText: '~/Music',
                  labelText: 'Music folder',
                  border: OutlineInputBorder(),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await local.addFolder(pathCtl.text.trim());
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('$e')));
                  }
                }
              },
              icon: const Icon(Symbols.add),
              label: const Text('Add'),
            ),
          ],
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Symbols.dns),
          title: const Text('Active connection'),
          subtitle: Text(
              '${api?.username ?? ''}@${Uri.tryParse(api?.baseUrl ?? '')?.host ?? ''}'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove('alfarol.server');
            await prefs.remove('alfarol.user');
            await prefs.remove('alfarol.pass');
            player.detach();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const ConnectPage()),
              (_) => false,
            );
          },
          icon: const Icon(Symbols.logout),
          label: const Text('Disconnect'),
        ),
      ],
    );
  }
}

class _AboutSettings extends StatelessWidget {
  const _AboutSettings();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 24, 16),
      children: const [
        Center(child: HuskyMascot(size: 96, happy: true)),
        SizedBox(height: 12),
        Center(
          child: Text('Alfarol 0.1.0',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        Center(child: Text('Personal Navidrome/Subsonic player')),
        SizedBox(height: 12),
        ListTile(
          leading: Icon(Symbols.info),
          title: Text('Playback engine'),
          subtitle: Text('mpv via media_kit'),
        ),
        ListTile(
          leading: Icon(Symbols.dns),
          title: Text('Protocol'),
          subtitle: Text('Subsonic API 1.16.1 + OpenSubsonic'),
        ),
        SizedBox(height: 12),
        Center(child: Text(alfarolBuildTag)),
      ],
    );
  }
}

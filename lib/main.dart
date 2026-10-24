import 'dart:io';
import 'dart:ui';

import 'package:window_manager/window_manager.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api/subsonic_api.dart';
import 'player/player_controller.dart';
import 'offline.dart';
import 'local.dart';
import 'servers.dart';
import 'settings.dart';
import 'ui/now_playing.dart';
import 'ui/widgets.dart';
import 'ui/home_tab.dart';
import 'ui/library_tabs.dart';
import 'ui/collections.dart';
import 'widgets/husky_mascot.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print('alfarol build-20261023E starting'); // ignore: avoid_print
  await windowManager.ensureInitialized();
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
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    // ignore: avoid_print
    print('ASYNC-ERROR: $error\n$stack');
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
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PlayerController()),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: offline),
        ChangeNotifierProvider.value(value: servers),
        ChangeNotifierProvider.value(value: local),
      ],
      child: const AlfarolApp(),
    ),
  );
}

// ignore: unused_element
ServerSocket? _instanceSocket;

Future<bool> _takeInstanceLock() async {
  try {
    _instanceSocket =
        await ServerSocket.bind(InternetAddress.loopbackIPv4, 51231);
    return true;
  } catch (_) {
    return false;
  }
}

class AlfarolApp extends StatelessWidget {  const AlfarolApp({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    final seed = store.appTheme.seed;
    final light = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light),
    );
    final dark = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
    );
    final mode = switch (store.themeMode) {
      ThemeMode.light => ThemeMode.light,
      ThemeMode.dark => ThemeMode.dark,
      _ => store.appTheme.dark ? ThemeMode.dark : ThemeMode.light,
    };
    return MaterialApp(
      title: 'Alfarol',
      theme: light,
      darkTheme: dark,
      themeMode: mode,
      home: const ConnectPage(),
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
      final host = Uri.tryParse(server.text.trim())?.host ?? server.text.trim();      final store = context.read<ServerStore>();
      final existing = store.servers.where(
          (s) => s.baseUrl == server.text.trim() && s.username == user.text.trim());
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
                const Center(child: Text('Alfarol', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold))),
                const SizedBox(height: 4),
                const Center(child: Text('Your husky DJ is ready')),
                const SizedBox(height: 24),
                TextField(controller: server, decoration: const InputDecoration(labelText: 'Server URL', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: user, decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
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

enum Section { home, radio, folders, local, songs, favorites, albums, artists, search, settings }

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  Section section = Section.home;
  final searchCtl = TextEditingController();
  bool playlistsOpen = true;
  bool collapsed = false;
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
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Connect')),
            ],
          ),
        );
      if (ok != true) return;
    }
    final api = SubsonicApi(baseUrl: p.baseUrl, username: p.username, password: passCtl.text);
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
  void initState() {
    super.initState();
    _reloadPlaylists();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlayerController>().setMaxBitrate(
          context.read<SettingsStore>().maxBitrate);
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

  List<Section> get _sections => const [
        Section.home,
        Section.search,
        Section.songs,
        Section.favorites,
        Section.albums,
        Section.artists,
        Section.local,
      ];


  void _goSection(Section s) {
    if (s == section) return;
    setState(() {
      if (_hi < _history.length - 1) {
        _history.removeRange(_hi + 1, _history.length);
      }
      _history.add(s);
      _hi = _history.length - 1;
      section = s;
    });
  }

  void _goBack() {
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
      });
    }
  }

  void _openSearch(String q) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => SearchPage(initial: q.isEmpty ? null : q)));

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
              const Expanded(child: SettingsPane()),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 800;
    final store = context.watch<SettingsStore>();
    final glassDecor = store.glass
        ? BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                store.appTheme.seed.withValues(alpha: 0.35 * store.glassOpacity + 0.1),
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
            TopBar(
              searchCtl: searchCtl,
              onSearch: _openSearch,
              onSettings: openSettings,
              canBack: _hi > 0,
              canForward: _hi < _history.length - 1,
              onBack: _goBack,
              onForward: _goForward,
              onSwitchServer: _switchServer,
              nowPlaying: _nowPlaying,
            ),
            Expanded(
              child: Row(
                children: [
                  if (wide)
                    Sidebar(
                      section: section,
                      collapsed: collapsed,
                      onFold: () => setState(() => collapsed = !collapsed),
                      playlistsFuture: _playlistsFuture,
                      playlistsOpen: playlistsOpen,
                      onTogglePlaylists: () => setState(() => playlistsOpen = !playlistsOpen),
                      onSection: _goSection,
                      onPlaylist: (p) => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => PlaylistPage(playlist: p))),
                      onPlaylistsChanged: _reloadPlaylists,
                    ),
                  Expanded(
                    child: KeyedSubtree(
                      key: ValueKey(_libraryKey),
                      child: _content(),
                    ),
                  ),
                ],
              ),
            ),
            const PlayerBar(),
            if (!wide)
              NavigationBar(
                selectedIndex: [Section.home, Section.search, Section.songs, Section.favorites, Section.albums, Section.artists, Section.local]
                    .indexOf(section)
                    .clamp(0, 6),
                onDestinationSelected: (i) => _goSection(
                    [Section.home, Section.search, Section.songs, Section.favorites, Section.albums, Section.artists, Section.local][i]),
                destinations: const [
                  NavigationDestination(icon: Icon(Symbols.home), selectedIcon: Icon(Symbols.home), label: 'Home'),
                  NavigationDestination(icon: Icon(Symbols.search), selectedIcon: Icon(Symbols.search), label: 'Search'),
                  NavigationDestination(icon: Icon(Symbols.music_note), selectedIcon: Icon(Symbols.music_note), label: 'Songs'),
                  NavigationDestination(icon: Icon(Symbols.favorite), selectedIcon: Icon(Symbols.favorite), label: 'Fav'),
                  NavigationDestination(icon: Icon(Symbols.album), selectedIcon: Icon(Symbols.album), label: 'Albums'),
                  NavigationDestination(icon: Icon(Symbols.artist), selectedIcon: Icon(Symbols.artist), label: 'Artists'),
                  NavigationDestination(icon: Icon(Symbols.computer), selectedIcon: Icon(Symbols.computer), label: 'Local'),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    return switch (section) {
      Section.home => const HomeTab(),
      Section.radio => const RadioTab(),
      Section.folders => const FoldersTab(),
      Section.local => const LocalTab(),
      Section.songs => const SongsTab(),
      Section.favorites => const FavoritesTab(),
      Section.albums => const AlbumsTab(),
      Section.artists => const ArtistsTab(),
      Section.search => SearchViewPage(onOpenSearch: _openSearch),
      Section.settings => const SettingsPane(),
    };
  }
}

class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.searchCtl,
    required this.onSearch,
    required this.onSettings,
    required this.canBack,
    required this.canForward,
    required this.onBack,
    required this.onForward,
    required this.onSwitchServer,
    this.nowPlaying = const [],
  });

  final TextEditingController searchCtl;
  final void Function(String q) onSearch;
  final VoidCallback onSettings;
  final bool canBack;
  final bool canForward;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final Future<void> Function(ServerProfile p) onSwitchServer;
  final List<Map<String, dynamic>> nowPlaying;

  @override
  Widget build(BuildContext context) {
    final servers = context.watch<ServerStore>();
    final current = servers.current;
    return DragToMoveArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          border:
              Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            tooltip: 'Back',
            icon: const Icon(Symbols.arrow_back),
            onPressed: canBack ? onBack : null,
          ),
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            tooltip: 'Forward',
            icon: const Icon(Symbols.arrow_forward),
            onPressed: canForward ? onForward : null,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 300,
            child: TextField(
              controller: searchCtl,
              mouseCursor: SystemMouseCursors.text,
              decoration: InputDecoration(
                hintText: 'Songs, artists and more',
                prefixIcon: const Icon(Symbols.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onSubmitted: onSearch,
            ),
          ),
          const Spacer(),
          if (nowPlaying.isNotEmpty) ...[
            MouseRegion(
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
                  child: Container(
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
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: PopupMenuButton<String>(
              tooltip: 'Library source',
            child: Chip(
              avatar: CircleAvatar(
                  child: Text(
                      (current?.name.isNotEmpty == true ? current!.name[0] : 'N')
                          .toUpperCase(),
                      style: const TextStyle(fontSize: 12))),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(current?.name ?? 'server'),
                  const Icon(Symbols.arrow_drop_down, size: 18),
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
                  child: Row(
                    children: [
                      if (s.id == servers.currentId)
                        const Icon(Symbols.check, size: 18),
                      if (s.id == servers.currentId) const SizedBox(width: 6),
                      Expanded(child: Text('${s.name} (${s.username})')),
                    ],
                  ),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: '__manage__',
                child: Row(children: [
                  Icon(Symbols.settings, size: 18),
                  SizedBox(width: 6),
                  Text('Manage servers…'),
                ]),
              ),
            ],
          ),
          ),
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            icon: const Icon(Symbols.settings),
            tooltip: 'Settings',
            onPressed: onSettings,
          ),
          const SizedBox(width: 4),
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            icon: const Icon(Symbols.remove),
            tooltip: 'Minimize',
            onPressed: () => windowManager.minimize(),
          ),
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            icon: const Icon(Symbols.crop_square),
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
            mouseCursor: SystemMouseCursors.click,
            icon: const Icon(Symbols.close),
            tooltip: 'Close',
            onPressed: () => windowManager.close(),
          ),
          ],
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
  Future<void> _edit(BuildContext context, ServerStore store, ServerProfile? p) async {
    final name = TextEditingController(text: p?.name ?? '');
    final url = TextEditingController(text: p?.baseUrl ?? 'http://YOUR-SERVER:4533');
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
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
              TextField(controller: url, decoration: const InputDecoration(labelText: 'Server URL')),
              TextField(controller: user, decoration: const InputDecoration(labelText: 'Username')),
              TextField(controller: pass, decoration: const InputDecoration(labelText: 'Password'), obscureText: true),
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
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (p == null) {
      await store.add(ServerProfile(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name.text.trim().isEmpty ? Uri.tryParse(url.text.trim())?.host ?? 'server' : name.text.trim(),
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
              ListTile(
                leading: CircleAvatar(child: Text(s.name.isNotEmpty ? s.name[0].toUpperCase() : '?')),
                title: Text(s.name),
                subtitle: Text('${s.username}@${Uri.tryParse(s.baseUrl)?.host ?? s.baseUrl}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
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
        return ((pl['entry'] as List?) ?? [])
            .cast<Map<String, dynamic>>();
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
              ((pick['coverArt'] ?? pick['albumId'] ?? pick['id']))
                  .toString(),
              size: 100);
        }

        Widget thumb(int k, double left) => Positioned(
              left: left,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: Theme.of(context).colorScheme.surface,
                      width: 2),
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
    required this.onPlaylistsChanged,
  });

  final Section section;
  final bool collapsed;
  final VoidCallback onFold;
  final Future<List<Map<String, dynamic>>>? playlistsFuture;
  final bool playlistsOpen;
  final VoidCallback onTogglePlaylists;
  final void Function(Section s) onSection;
  final void Function(Map<String, dynamic> p) onPlaylist;
  final VoidCallback onPlaylistsChanged;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    Widget item(Section s, IconData icon, String label, {String? tooltip}) => ListTile(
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
              ? IconButton.styleFrom(backgroundColor: color.primaryContainer.withValues(alpha: 0.4))
              : null,
          icon: Icon(icon),
          onPressed: () => onSection(s),
        );
    return Container(
      width: collapsed ? 64 : 250,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: collapsed ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
              children: [
                if (!collapsed)
                  const Row(
                    children: [
                      HuskyMascot(size: 32, happy: true),
                      SizedBox(width: 8),
                      Text('Alfarol', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
                  icon: Icon(collapsed ? Symbols.menu : Symbols.menu_open),
                  onPressed: onFold,
                ),
              ],
            ),
          ),
          Expanded(
            child: collapsed
                ? ListView(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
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
                        child: Text('Discover', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      item(Section.home, Symbols.home, 'Home'),
                      item(Section.radio, Symbols.radio, 'Radio'),
                      item(Section.folders, Symbols.folder, 'Folders'),
                      item(Section.local, Symbols.computer, 'Local'),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
                        child: Text('My Music', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      item(Section.songs, Symbols.music_note, 'Songs'),
                      item(Section.favorites, Symbols.favorite, 'Favorites'),
                      item(Section.albums, Symbols.album, 'Albums'),
                      item(Section.artists, Symbols.artist, 'Artists'),
                      ListTile(
                        dense: true,
                        leading: const Icon(Symbols.library_music),
                        title: const Text('Playlists', style: TextStyle(fontWeight: FontWeight.bold)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              mouseCursor: SystemMouseCursors.click,
                              tooltip: 'New playlist',
                              icon: const Icon(Symbols.add, size: 18),
                              onPressed: () async {
                                final api = context.read<PlayerController>().api!;
                                final name = TextEditingController();
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('New playlist'),
                                    content: TextField(
                                        controller: name,
                                        decoration: const InputDecoration(labelText: 'Name'),
                                        autofocus: true),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(ctx, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          onPressed: () => Navigator.pop(ctx, true),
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
                              icon: Icon(playlistsOpen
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
                    leading: _PlaylistThumb(
                        playlistId: p['id'] as String),
                                    title: Text('${p['name'] ?? '?'}',
                                        maxLines: 1, overflow: TextOverflow.ellipsis),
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
    );
  }
}

// ---------- Bottom player bar ----------

class _VolumeControl extends StatefulWidget {
  const _VolumeControl();

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Slider(
      mouseCursor: SystemMouseCursors.click,
      value: (_drag ?? player.volume).clamp(0.0, 1.0),
      onChanged: (v) => setState(() => _drag = v),
      onChangeEnd: (v) async {
        await player.setVolume(v);
        if (mounted) setState(() => _drag = null);
      },
    );
  }
}

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final song = player.currentSong;
    final store = context.watch<SettingsStore>();
    final offline = context.watch<OfflineStore>();
    final playing = player.stateLabel == 'playing';
    final idle = player.currentLabel == null && player.radioLabel == null;
    final coverId = player.currentCoverId;
    final starred = song != null && song['starred'] != null;
    final downloaded = song != null && offline.has(song['id'] as String);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: store.glass
            ? Theme.of(context).colorScheme.surface.withValues(alpha: store.glassOpacity)
            : Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    if (!idle && api != null && coverId != null)
                      InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const NowPlayingPage())),
                        child: Cover(
                            url: api.coverUrl(coverId, size: 100), size: 48, radius: 6),
                      )
                    else
                      HuskyMascot(size: 48, happy: playing),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                              idle
                                  ? 'Nothing playing — pick a song'
                                  : (player.currentLabel ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          if (!idle)
                            Text(player.stateLabel,
                                style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        Expanded(
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Stop',
                  icon: const Icon(Symbols.stop),
                  onPressed: player.stop,
                ),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Shuffle',
                  icon: Icon(
                      player.shuffle ? Symbols.shuffle_on : Symbols.shuffle),
                  color: player.shuffle
                      ? Theme.of(context).colorScheme.primary
                      : null,
                  onPressed: player.toggleShuffle,
                ),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    tooltip: 'Previous',
                    icon: const Icon(Symbols.skip_previous),
                    onPressed: () => player.prev()),
                FilledButton(
                  style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(12)),
                  onPressed: player.toggle,
                  child: Icon(playing ? Symbols.pause : Symbols.play_arrow),
                ),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    tooltip: 'Next',
                    icon: const Icon(Symbols.skip_next),
                    onPressed: () => player.next()),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: switch (player.repeatMode) {
                    1 => 'Repeat all',
                    2 => 'Repeat one',
                    _ => 'Repeat off',
                  },
                  icon: Icon(switch (player.repeatMode) {
                    1 => Symbols.repeat_on,
                    2 => Symbols.repeat_one_on,
                    _ => Symbols.repeat,
                  }),
                  color: player.repeatMode == 0
                      ? null
                      : Theme.of(context).colorScheme.primary,
                  onPressed: player.cycleRepeat,
                ),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    tooltip: 'Queue',
                    icon: const Icon(Symbols.queue_music),
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      builder: (_) => const QueueSheet(),
                    )),
              ],
            ),
          ),
        ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (song != null)
                          IconButton(
                            mouseCursor: SystemMouseCursors.click,
                            tooltip: starred ? 'Unlike' : 'Like',
                            icon: Icon(
                                starred
                                    ? Symbols.favorite
                                    : Symbols.favorite_border,
                                color:
                                    starred ? Colors.pinkAccent : null),
                            onPressed: () => player.toggleStar(song),
                          ),
                        if (song != null && api != null)
                          IconButton(
                            mouseCursor: SystemMouseCursors.click,
                            tooltip:
                                downloaded ? 'Downloaded' : 'Download',
                            icon: Icon(
                                downloaded
                                    ? Symbols.download_done
                                    : Symbols.download,
                                color:
                                    downloaded ? Colors.green : null),
                            onPressed: downloaded
                                ? null
                                : () async {
                                    final ok = await offline
                                        .downloadTrack(api, song);
                                    if (context.mounted && !ok) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  'Download failed')));
                                    }
                                  },
                          ),
                        const Icon(Symbols.volume_up, size: 20),
                        SizedBox(
                          width: 120,
                          child: _VolumeControl(),
                        ),
                        IconButton(
                          mouseCursor: SystemMouseCursors.click,
                          tooltip: 'Lyrics',
                          icon: const Icon(Symbols.lyrics),
                          onPressed: song == null
                              ? null
                              : () async {
                                  final lyrics =
                                      await api!.getLyrics(song['id'] as String);
                                  if (!context.mounted) return;
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('${song['title'] ?? 'Lyrics'}'),
                                      content: SingleChildScrollView(
                                        child: Text(lyrics.isEmpty
                                            ? 'No lyrics found.'
                                            : lyrics),
                                      ),
                                      actions: [
                                        TextButton(
                                            onPressed: () => Navigator.pop(ctx),
                                            child: const Text('Close')),
                                      ],
                                    ),
                                  );
                                },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          LayoutBuilder(builder: (context, cons) {
            final w = cons.maxWidth * 0.3;
            return Center(
              child: SizedBox(
                width: w < 340 ? 340 : w,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _timeLabel(context, true),
                    const SizedBox(width: 8),
                    Expanded(child: _progressBar(context)),
                    const SizedBox(width: 8),
                    _timeLabel(context, false),
                  ],
                ),
              ),
            );
          }),
      ],
      ),
    );
  }

  Widget _timeLabel(BuildContext context, bool position) {
    final player = context.watch<PlayerController>();
    return StreamBuilder<Duration>(
      stream: player.raw.stream.position,
      builder: (context, posSnap) => StreamBuilder<Duration?>(
        stream: player.raw.stream.duration,
        builder: (context, durSnap) {
          final pos = posSnap.data ?? Duration.zero;
          final dur = durSnap.data ?? Duration.zero;
          return Text(fmtDuration(position ? pos : dur),
              style: Theme.of(context).textTheme.bodySmall);
        },
      ),
    );
  }

  Widget _progressBar(BuildContext context) {
    final player = context.watch<PlayerController>();
    final store = context.watch<SettingsStore>();
    final song = player.currentSong;
    final idle = player.currentLabel == null && player.radioLabel == null;
    return StreamBuilder<Duration>(
                stream: player.raw.stream.position,
                builder: (context, posSnap) => StreamBuilder<Duration?>(
                  stream: player.raw.stream.duration,
                  builder: (context, durSnap) {
                    final pos = posSnap.data ?? Duration.zero;
                    final dur = durSnap.data ?? Duration.zero;
                    final frac = dur.inMilliseconds <= 0
                        ? 0.0
                        : (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
                    final color = Theme.of(context).colorScheme.primary;
                    return switch (store.barStyle) {
                      'wave' => GestureDetector(
                          onTapDown: (d) {
                            final box = context.findRenderObject() as RenderBox?;
                            if (box != null && dur.inMilliseconds > 0) {
                              final f = (d.localPosition.dx / box.size.width).clamp(0.0, 1.0);
                              player.seek(Duration(
                                  milliseconds: (dur.inMilliseconds * f).toInt()));
                            }
                          },
                          child: ProgressWave(progress: frac, color: color),
                        ),
                      'waveform' => GestureDetector(
                          onTapDown: (d) {
                            final box = context.findRenderObject() as RenderBox?;
                            if (box != null && dur.inMilliseconds > 0) {
                              final f = (d.localPosition.dx / box.size.width).clamp(0.0, 1.0);
                              player.seek(Duration(
                                  milliseconds: (dur.inMilliseconds * f).toInt()));
                            }
                          },
                          child: ProgressWaveform(
                            progress: frac,
                            color: color,
                            seed: '${song?['id'] ?? 'idle'}',
                          ),
                        ),
                      _ => Slider(
                          mouseCursor: SystemMouseCursors.click,
                          value: frac,
                          onChanged: idle
                              ? null
                              : (v) => player.seek(Duration(
                                  milliseconds: (dur.inMilliseconds * v).toInt())),
                        ),
                    };
                  },
                ),
              );
  }
}

// ---------- Settings ----------

class SettingsPane extends StatelessWidget {
  const SettingsPane({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(icon: Icon(Symbols.tune), text: 'Playback'),
              Tab(icon: Icon(Symbols.palette), text: 'Appearance'),
              Tab(icon: Icon(Symbols.manage_accounts), text: 'Account'),
              Tab(icon: Icon(Symbols.info), text: 'About'),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: [
                _PlaybackSettings(),
                _AppearanceSettings(),
                _AccountSettings(),
                _AboutSettings(),
              ],
            ),
          ),
        ],
      ),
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
    const options = {0: 'Original', 128: '128 kbps', 192: '192 kbps', 320: '320 kbps'};
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 24, 16),
      children: [
        ListTile(
          leading: const Icon(Symbols.tune),
          title: const Text('Player bar look'),
          subtitle: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'classic', icon: Icon(Symbols.linear_scale), label: Text('Classic')),
              ButtonSegment(value: 'wave', icon: Icon(Symbols.waves), label: Text('Wave')),
              ButtonSegment(
                  value: 'waveform', icon: Icon(Symbols.graphic_eq), label: Text('Waveform')),
            ],
            selected: {store.barStyle},
            onSelectionChanged: (v) => store.setBarStyle(v.first),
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

class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    Widget opt(ThemeMode mode, IconData icon, String label) => RadioGroup<ThemeMode>(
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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in appThemes)
              ChoiceChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(backgroundColor: t.seed, radius: 8),
                    const SizedBox(width: 6),
                    Text(t.label),
                  ],
                ),
                selected: store.appThemeId == t.id,
                onSelected: (_) => store.setAppTheme(t.id),
              ),
          ],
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
            subtitle: Text('${s.username}@${Uri.tryParse(s.baseUrl)?.host ?? s.baseUrl}'),
            trailing: s.id == servers.currentId ? const Icon(Symbols.check) : null,
            onTap: () {},
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () async {
              await showDialog(
                  context: context, builder: (_) => const ManageServersDialog());
            },
            icon: const Icon(Symbols.settings),
            label: const Text('Manage servers…'),
          ),
        ),
        const Divider(),
        const Text('This device', style: TextStyle(fontWeight: FontWeight.bold)),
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
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
          subtitle: Text('${api?.username ?? ''}@${Uri.tryParse(api?.baseUrl ?? '')?.host ?? ''}'),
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
          child: Text('Alfarol 0.1.0', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
      ],
    );
  }
}

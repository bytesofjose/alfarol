import 'dart:ui';

import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api/subsonic_api.dart';
import 'player/player_controller.dart';
import 'offline.dart';
import 'settings.dart';
import 'ui/widgets.dart';
import 'ui/home_tab.dart';
import 'ui/library_tabs.dart';
import 'ui/collections.dart';
import 'widgets/husky_mascot.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final settings = SettingsStore();
  await settings.load();
  final offline = OfflineStore();
  await offline.init();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PlayerController()),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: offline),
      ],
      child: const AlfarolApp(),
    ),
  );
}

class AlfarolApp extends StatelessWidget {
  const AlfarolApp({super.key});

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
      Navigator.of(context).pushReplacement(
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

enum Section { home, radio, folders, songs, favorites, albums, artists, settings }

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

  @override
  void initState() {
    super.initState();
    _reloadPlaylists();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlayerController>().setMaxBitrate(
          context.read<SettingsStore>().maxBitrate);
      context.read<PlayerController>().localPathFor =
          (id) => context.read<OfflineStore>().pathFor(id);
    });
  }

  void _reloadPlaylists() {
    _playlistsFuture = context.read<PlayerController>().api!.getPlaylists();
    setState(() {});
  }

  void _openSearch(String q) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => SearchPage(initial: q.isEmpty ? null : q)));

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
            Expanded(
              child: Row(
                children: [
                  if (wide)
                    Sidebar(
                      section: section,
                      collapsed: collapsed,
                      onFold: () => setState(() => collapsed = !collapsed),
                      searchCtl: searchCtl,
                      onSearch: _openSearch,
                      playlistsFuture: _playlistsFuture,
                      playlistsOpen: playlistsOpen,
                      onTogglePlaylists: () => setState(() => playlistsOpen = !playlistsOpen),
                      onSection: (s) => setState(() => section = s),
                      onPlaylist: (p) => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => PlaylistPage(playlist: p))),
                      onPlaylistsChanged: _reloadPlaylists,
                    ),
                  Expanded(child: _content()),
                ],
              ),
            ),
            const PlayerBar(),
            const BottomStatusBar(),
            if (!wide)
            NavigationBar(
              selectedIndex: Section.values.indexOf(section).clamp(0, 6),
              onDestinationSelected: (i) => setState(() => section = Section.values[i]),
              destinations: const [
                NavigationDestination(icon: Icon(Symbols.home), selectedIcon: Icon(Symbols.home), label: 'Home'),
                NavigationDestination(icon: Icon(Symbols.radio), selectedIcon: Icon(Symbols.radio), label: 'Radio'),
                NavigationDestination(icon: Icon(Symbols.folder), selectedIcon: Icon(Symbols.folder), label: 'Folders'),
                NavigationDestination(icon: Icon(Symbols.music_note), selectedIcon: Icon(Symbols.music_note), label: 'Songs'),
                NavigationDestination(icon: Icon(Symbols.favorite), selectedIcon: Icon(Symbols.favorite), label: 'Fav'),
                NavigationDestination(icon: Icon(Symbols.album), selectedIcon: Icon(Symbols.album), label: 'Albums'),
                NavigationDestination(icon: Icon(Symbols.artist), selectedIcon: Icon(Symbols.artist), label: 'Artists'),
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
      Section.songs => const SongsTab(),
      Section.favorites => const FavoritesTab(),
      Section.albums => const AlbumsTab(),
      Section.artists => const ArtistsTab(),
      Section.settings => const SettingsPane(),
    };
  }
}

class BottomStatusBar extends StatelessWidget {
  const BottomStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final store = context.watch<SettingsStore>();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: store.glass
            ? Theme.of(context).colorScheme.surface.withValues(alpha: store.glassOpacity)
            : Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Symbols.arrow_back),
            onPressed: () => Navigator.maybePop(context),
          ),
          const Spacer(),
          if (store.offlineMode)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Chip(
                avatar: Icon(Symbols.offline_bolt, size: 14),
                label: Text('Offline'),
              ),
            ),
          Chip(
            avatar: const CircleAvatar(child: Icon(Symbols.dns, size: 12)),
            label: Text(Uri.tryParse(player.api?.baseUrl ?? '')?.host ?? 'server'),
          ),
          IconButton(
            icon: const Icon(Symbols.refresh),
            tooltip: 'Reload',
            onPressed: () => (context as Element).markNeedsBuild(),
          ),
          IconButton(
            icon: const Icon(Symbols.settings),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Settings')),
                  body: const SettingsPane(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.section,
    required this.collapsed,
    required this.onFold,
    required this.searchCtl,
    required this.onSearch,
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
  final TextEditingController searchCtl;
  final void Function(String q) onSearch;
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
                  tooltip: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
                  icon: Icon(collapsed ? Symbols.menu : Symbols.menu_open),
                  onPressed: onFold,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 12, vertical: 4),
            child: collapsed
                ? IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Symbols.search),
                    onPressed: () => onSearch(''),
                  )
                : TextField(
                    controller: searchCtl,
                    decoration: InputDecoration(
                      hintText: 'Songs, artists and more',
                      prefixIcon: const Icon(Symbols.search),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onSubmitted: onSearch,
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
                                    dense: true,
                                    leading: const Icon(Symbols.playlist_play, size: 20),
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
          StreamBuilder<Duration>(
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
                      value: frac,
                      onChanged: idle
                          ? null
                          : (v) => player.seek(Duration(
                              milliseconds: (dur.inMilliseconds * v).toInt())),
                    ),
                };
              },
            ),
          ),
          Row(
            children: [
              if (!idle && api != null && coverId != null)
                InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const NowPlayingPage())),
                  child:
                      Cover(url: api.coverUrl(coverId, size: 100), size: 48, radius: 6),
                )
              else
                HuskyMascot(size: 48, happy: playing),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                        idle ? 'Nothing playing — pick a song' : (player.currentLabel ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    StreamBuilder<Duration>(
                      stream: player.raw.stream.position,
                      builder: (context, posSnap) => StreamBuilder<Duration?>(
                        stream: player.raw.stream.duration,
                        builder: (context, durSnap) {
                          final pos = posSnap.data ?? Duration.zero;
                          final dur = durSnap.data ?? Duration.zero;
                          return Text(
                              idle ? 'idle' : '${fmtDuration(pos)} / ${fmtDuration(dur)}',
                              style: Theme.of(context).textTheme.bodySmall);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              if (song != null)
                IconButton(
                  tooltip: starred ? 'Unlike' : 'Like',
                  icon: Icon(starred ? Symbols.favorite : Symbols.favorite_border,
                      color: starred ? Colors.pinkAccent : null),
                  onPressed: () => player.toggleStar(song),
                ),
              if (song != null && api != null)
                IconButton(
                  tooltip: downloaded ? 'Downloaded' : 'Download',
                  icon: Icon(downloaded ? Symbols.download_done : Symbols.download,
                      color: downloaded ? Colors.green : null),
                  onPressed: downloaded
                      ? null
                      : () async {
                          final ok = await offline.downloadTrack(api, song);
                          if (context.mounted && !ok) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Download failed')));
                          }
                        },
                ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Shuffle',
                    icon: Icon(player.shuffle ? Symbols.shuffle_on : Symbols.shuffle),
                    color:
                        player.shuffle ? Theme.of(context).colorScheme.primary : null,
                    onPressed: player.toggleShuffle,
                  ),
                  IconButton(
                      tooltip: 'Previous',
                      icon: const Icon(Symbols.skip_previous),
                      onPressed: player.prev),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(12)),
                    onPressed: player.toggle,
                    child: Icon(playing ? Symbols.pause : Symbols.play_arrow),
                  ),
                  IconButton(
                      tooltip: 'Next',
                      icon: const Icon(Symbols.skip_next),
                      onPressed: player.next),
                ],
              ),
            ),
          ),
              const SizedBox(width: 8),
              const Icon(Symbols.volume_up, size: 20),
              SizedBox(
                width: 120,
                child: Slider(
                  value: player.volume,
                  onChanged: (v) => player.setVolume(v),
                ),
              ),
              IconButton(
                tooltip: 'Lyrics',
                icon: const Icon(Symbols.lyrics),
                onPressed: song == null
                    ? null
                    : () async {
                        final lyrics = await api!.getLyrics(song['id'] as String);
                        if (!context.mounted) return;
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('${song['title'] ?? 'Lyrics'}'),
                            content: SingleChildScrollView(
                              child:
                                  Text(lyrics.isEmpty ? 'No lyrics found.' : lyrics),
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
              IconButton(
                tooltip: 'Queue',
                icon: const Icon(Symbols.queue_music),
                onPressed: () => showModalBottomSheet(
                  context: context,
                  builder: (_) => const QueueSheet(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final glass = context.watch<SettingsStore>().glass;
    final blur = context.watch<SettingsStore>().glassBlur;
    Widget body;
    if (player.queue.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Queue is empty'),
      );
    } else {
      body = ListView.builder(
        itemCount: player.queue.length,
        itemBuilder: (_, i) {
          final s = player.queue[i];
          return ListTile(
            mouseCursor: SystemMouseCursors.click,
            dense: true,
            selected: i == player.queueIndex,
            title: Text('${s['title'] ?? '?'}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${s['artist'] ?? ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () {
              player.playSongs(player.queue, start: i);
              Navigator.pop(context);
            },
          );
        },
      );
    }
    if (!glass) return body;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          color: Theme.of(context)
              .colorScheme
              .surface
              .withValues(alpha: context.watch<SettingsStore>().glassOpacity),
          child: body,
        ),
      ),
    );
  }
}
// ---------- Now playing ----------

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final song = player.currentSong;
    final playing = player.stateLabel == 'playing';
    final coverId = player.currentCoverId;
    final offline = context.watch<OfflineStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Now playing')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
          children: [
            if (api != null && coverId != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  api.coverUrl(coverId, size: 600),
                  width: 280,
                  height: 280,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const HuskyMascot(size: 200, happy: true),
                ),
              )
            else
              HuskyMascot(size: 200, happy: playing),
            const SizedBox(height: 16),
            Text(player.currentLabel ?? 'Nothing playing',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (song != null && song['album'] != null) Text(song['album']),
            const SizedBox(height: 8),
            StreamBuilder<Duration>(
              stream: player.raw.stream.position,
              builder: (context, posSnap) => StreamBuilder<Duration?>(
                stream: player.raw.stream.duration,
                builder: (context, durSnap) {
                  final pos = posSnap.data ?? Duration.zero;
                  final dur = durSnap.data ?? Duration.zero;
                  final max = dur.inMilliseconds.toDouble();
                  return Column(
                    children: [
                      Slider(
                        value: max <= 0 ? 0 : pos.inMilliseconds.toDouble().clamp(0, max),
                        max: max <= 0 ? 1 : max,
                        onChanged: (v) => player.seek(Duration(milliseconds: v.toInt())),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [Text(fmtDuration(pos)), Text(fmtDuration(dur))],
                      ),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (song != null)
                  IconButton(
                    icon: Icon((song['starred'] != null) ? Symbols.favorite : Symbols.favorite_border,
                        color: (song['starred'] != null) ? Colors.pinkAccent : null),
                    onPressed: () => player.toggleStar(song),
                  ),
                IconButton(iconSize: 40, icon: const Icon(Symbols.skip_previous), onPressed: player.prev),
                FilledButton(
                  style: FilledButton.styleFrom(
                      shape: const CircleBorder(), padding: const EdgeInsets.all(16)),
                  onPressed: player.toggle,
                  child: Icon(playing ? Symbols.pause : Symbols.play_arrow, size: 32),
                ),
                IconButton(iconSize: 40, icon: const Icon(Symbols.skip_next), onPressed: player.next),
                IconButton(
                  tooltip: 'Add to playlist',
                  icon: const Icon(Symbols.playlist_add),
                  onPressed: song == null ? null : () => showAddToPlaylist(context, song),
                ),
                if (song != null && api != null)
                  Builder(builder: (ctx) {
                    final off = ctx.watch<OfflineStore>();
                    final dl = off.has(song['id'] as String);
                    return IconButton(
                      tooltip: dl ? 'Downloaded' : 'Download',
                      icon: Icon(dl ? Symbols.download_done : Symbols.download,
                          color: dl ? Colors.green : null),
                      onPressed: dl ? null : () => off.downloadTrack(api, song),
                    );
                  }),
              ],
            ),
            if (offline.downloading && offline.progressLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Downloading ${offline.progressLabel}…',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => showModalBottomSheet(
                  context: context,
                  builder: (_) => const QueueSheet(),
                ),
                icon: const Icon(Symbols.queue_music),
                label: const Text('Up next'),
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
      padding: const EdgeInsets.all(16),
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
      padding: const EdgeInsets.all(16),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Center(child: HuskyMascot(size: 96)),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Symbols.dns),
          title: const Text('Server'),
          subtitle: Text(api?.baseUrl ?? ''),
        ),
        ListTile(
          leading: const Icon(Symbols.person),
          title: const Text('User'),
          subtitle: Text(api?.username ?? ''),
        ),
        const SizedBox(height: 16),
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
      padding: const EdgeInsets.all(16),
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

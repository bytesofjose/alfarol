import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api/subsonic_api.dart';
import 'player/player_controller.dart';
import 'ui/widgets.dart';
import 'ui/home_tab.dart';
import 'ui/library_tabs.dart';
import 'ui/collections.dart';
import 'widgets/husky_mascot.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => PlayerController())],
      child: const AlfarolApp(),
    ),
  );
}

class AlfarolApp extends StatelessWidget {
  const AlfarolApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Alfarol',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.deepPurple),
      darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple, brightness: Brightness.dark),
      ),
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
  Future<List<Map<String, dynamic>>>? _playlistsFuture;

  @override
  void initState() {
    super.initState();
    _reloadPlaylists();
  }

  void _reloadPlaylists() {
    _playlistsFuture = context.read<PlayerController>().api!.getPlaylists();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 800;
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            searchCtl: searchCtl,
            onSearch: (q) => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => SearchPage(initial: q))),
          ),
          Expanded(
            child: Row(
              children: [
                if (wide)
                  Sidebar(
                    section: section,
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
          if (!wide)
            NavigationBar(
              selectedIndex: Section.values.indexOf(section).clamp(0, 6),
              onDestinationSelected: (i) => setState(() => section = Section.values[i]),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.radio_outlined), selectedIcon: Icon(Icons.radio), label: 'Radio'),
                NavigationDestination(icon: Icon(Icons.folder_outlined), selectedIcon: Icon(Icons.folder), label: 'Folders'),
                NavigationDestination(icon: Icon(Icons.music_note_outlined), selectedIcon: Icon(Icons.music_note), label: 'Songs'),
                NavigationDestination(icon: Icon(Icons.favorite_outline), selectedIcon: Icon(Icons.favorite), label: 'Fav'),
                NavigationDestination(icon: Icon(Icons.album_outlined), selectedIcon: Icon(Icons.album), label: 'Albums'),
                NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Artists'),
              ],
            ),
        ],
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

class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.searchCtl, required this.onSearch});

  final TextEditingController searchCtl;
  final void Function(String q) onSearch;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.maybePop(context),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: TextField(
              controller: searchCtl,
              decoration: InputDecoration(
                hintText: 'Songs, artists and more',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onSubmitted: onSearch,
            ),
          ),
          const Spacer(),
          Chip(
            avatar: const CircleAvatar(child: Text('N', style: TextStyle(fontSize: 12))),
            label: Text(Uri.tryParse(player.api?.baseUrl ?? '')?.host ?? 'server'),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
            onPressed: () => (context as Element).markNeedsBuild(),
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
    required this.playlistsFuture,
    required this.playlistsOpen,
    required this.onTogglePlaylists,
    required this.onSection,
    required this.onPlaylist,
    required this.onPlaylistsChanged,
  });

  final Section section;
  final Future<List<Map<String, dynamic>>>? playlistsFuture;
  final bool playlistsOpen;
  final VoidCallback onTogglePlaylists;
  final void Function(Section s) onSection;
  final void Function(Map<String, dynamic> p) onPlaylist;
  final VoidCallback onPlaylistsChanged;

  @override
  Widget build(BuildContext context) {
    Widget item(Section s, IconData icon, String label) => ListTile(
          dense: true,
          selected: section == s,
          selectedTileColor: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          leading: Icon(icon),
          title: Text(label),
          onTap: () => onSection(s),
        );
    return Container(
      width: 250,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Row(
              children: [
                HuskyMascot(size: 36, happy: true),
                SizedBox(width: 8),
                Text('Alfarol', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Text('Discover', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                item(Section.home, Icons.home_outlined, 'Home'),
                item(Section.radio, Icons.radio_outlined, 'Radio'),
                item(Section.folders, Icons.folder_outlined, 'Folders'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: Text('My Music', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                item(Section.songs, Icons.music_note_outlined, 'Songs'),
                item(Section.favorites, Icons.favorite_outline, 'Favorites'),
                item(Section.albums, Icons.album_outlined, 'Albums'),
                item(Section.artists, Icons.people_outline, 'Artists'),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.queue_music_outlined),
                  title: const Text('Playlists', style: TextStyle(fontWeight: FontWeight.bold)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.add, size: 18),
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
                        icon: Icon(playlistsOpen ? Icons.expand_less : Icons.expand_more, size: 18),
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
                              leading: const Icon(Icons.playlist_play_outlined, size: 20),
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
          ListTile(
            dense: true,
            selected: section == Section.settings,
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: () => onSection(Section.settings),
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
    final playing = player.stateLabel == 'playing';
    if (player.currentLabel == null && player.radioLabel == null) {
      return const SizedBox.shrink();
    }
    final coverId = player.currentCoverId;
    final starred = song != null && song['starred'] != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: [
          if (api != null && coverId != null)
            InkWell(
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const NowPlayingPage())),
              child: Cover(url: api.coverUrl(coverId, size: 100), size: 48, radius: 6),
            )
          else
            const HuskyMascot(size: 48),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(player.currentLabel ?? '',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                StreamBuilder<Duration>(
                  stream: player.raw.stream.position,
                  builder: (context, posSnap) => StreamBuilder<Duration?>(
                    stream: player.raw.stream.duration,
                    builder: (context, durSnap) {
                      final pos = posSnap.data ?? Duration.zero;
                      final dur = durSnap.data ?? Duration.zero;
                      return Text('${fmtDuration(pos)} / ${fmtDuration(dur)}',
                          style: Theme.of(context).textTheme.bodySmall);
                    },
                  ),
                ),
              ],
            ),
          ),
          if (song != null)
            IconButton(
              icon: Icon(starred ? Icons.favorite : Icons.favorite_border,
                  color: starred ? Colors.pinkAccent : null),
              onPressed: () => player.toggleStar(song),
            ),
          IconButton(
            icon: Icon(player.shuffle ? Icons.shuffle_on : Icons.shuffle),
            color: player.shuffle ? Theme.of(context).colorScheme.primary : null,
            onPressed: player.toggleShuffle,
          ),
          IconButton(icon: const Icon(Icons.skip_previous), onPressed: player.prev),
          FilledButton(
            style: FilledButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(12)),
            onPressed: player.toggle,
            child: Icon(playing ? Icons.pause : Icons.play_arrow),
          ),
          IconButton(icon: const Icon(Icons.skip_next), onPressed: player.next),
          const SizedBox(width: 8),
          const Icon(Icons.volume_up, size: 20),
          SizedBox(
            width: 120,
            child: Slider(
              value: player.volume,
              onChanged: (v) => player.setVolume(v),
            ),
          ),
          TextButton(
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
                          child: Text(lyrics.isEmpty ? 'No lyrics found.' : lyrics),
                        ),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                        ],
                      ),
                    );
                  },
            child: const Text('LRC'),
          ),
          IconButton(
            icon: const Icon(Icons.queue_music),
            onPressed: () => showModalBottomSheet(
              context: context,
              builder: (_) => const QueueSheet(),
            ),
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
    if (player.queue.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Queue is empty'),
      );
    }
    return ListView.builder(
      itemCount: player.queue.length,
      itemBuilder: (_, i) {
        final s = player.queue[i];
        return ListTile(
          dense: true,
          selected: i == player.queueIndex,
          title: Text('${s['title'] ?? '?'}', maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${s['artist'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () {
            player.playSongs(player.queue, start: i);
            Navigator.pop(context);
          },
        );
      },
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
    return Scaffold(
      appBar: AppBar(title: const Text('Now playing')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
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
                    icon: Icon((song['starred'] != null) ? Icons.favorite : Icons.favorite_border,
                        color: (song['starred'] != null) ? Colors.pinkAccent : null),
                    onPressed: () => player.toggleStar(song),
                  ),
                IconButton(iconSize: 40, icon: const Icon(Icons.skip_previous), onPressed: player.prev),
                FilledButton(
                  style: FilledButton.styleFrom(
                      shape: const CircleBorder(), padding: const EdgeInsets.all(16)),
                  onPressed: player.toggle,
                  child: Icon(playing ? Icons.pause : Icons.play_arrow, size: 32),
                ),
                IconButton(iconSize: 40, icon: const Icon(Icons.skip_next), onPressed: player.next),
                IconButton(
                  icon: const Icon(Icons.playlist_add),
                  onPressed: song == null ? null : () => showAddToPlaylist(context, song),
                ),
              ],
            ),
          ],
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
    final player = context.watch<PlayerController>();
    final api = player.api;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Center(child: HuskyMascot(size: 96)),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.dns_outlined),
          title: const Text('Server'),
          subtitle: Text(api?.baseUrl ?? ''),
        ),
        ListTile(
          leading: const Icon(Icons.person_outline),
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
          icon: const Icon(Icons.logout),
          label: const Text('Disconnect'),
        ),
      ],
    );
  }
}

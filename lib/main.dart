import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'api/subsonic_api.dart';
import 'player/player_controller.dart';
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

String fmtDuration(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  final h = d.inHours;
  return h > 0 ? '$h:$m:$s' : '$m:$s';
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
  String? error;
  bool busy = false;

  Future<void> _connect() async {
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
        setState(() => error = 'Wrong username or password');
        return;
      }
      context.read<PlayerController>().attach(api);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeShell()),
      );
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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

// ---------- Shell with tabs ----------

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final pages = const [HomeTab(), ArtistsTab(), SearchTab(), SettingsTab()];
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(padding: EdgeInsets.all(8), child: HuskyMascot(size: 40, happy: true)),
        title: const Text('Alfarol'),
      ),
      body: pages[index],
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (player.currentLabel != null) MiniPlayer(onTap: () => _openNowPlaying(context)),
          NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) => setState(() => index = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Artists'),
              NavigationDestination(icon: Icon(Icons.search_outlined), selectedIcon: Icon(Icons.search), label: 'Search'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
            ],
          ),
        ],
      ),
    );
  }

  void _openNowPlaying(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NowPlayingPage()));
  }
}

// ---------- Shared widgets ----------

class Cover extends StatelessWidget {
  const Cover({super.key, required this.url, this.size = 56, this.radius = 8});

  final String url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.album_outlined),
        ),
      ),
    );
  }
}

class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, this.onTap});

  final Map<String, dynamic> album;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final api = player.api!;
    final coverId = (album['coverArt'] ?? album['id']).toString();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Cover(url: api.coverUrl(coverId), size: double.infinity, radius: 12),
          ),
          const SizedBox(height: 6),
          Text('${album['name'] ?? '?'}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${album['artist'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

void openAlbum(BuildContext context, Map<String, dynamic> album) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => AlbumPage(album: album)));
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final coverId = player.currentCoverId;
    final playing = player.stateLabel == 'playing';
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        child: Row(
          children: [
            if (api != null && coverId != null)
              Cover(url: api.coverUrl(coverId, size: 100), size: 44)
            else
              const HuskyMascot(size: 44, happy: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(player.currentLabel ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(player.stateLabel, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            IconButton(icon: const Icon(Icons.skip_previous), onPressed: player.prev),
            IconButton(
              icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 36),
              onPressed: player.toggle,
            ),
            IconButton(icon: const Icon(Icons.skip_next), onPressed: player.next),
          ],
        ),
      ),
    );
  }
}

// ---------- Home tab ----------

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PlayerController>().api!.getAlbumList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Failed to load: ${snap.error}'),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => setState(() {
                    _future = context.read<PlayerController>().api!.getAlbumList();
                  }),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final albums = snap.data ?? [];
        if (albums.isEmpty) return const Center(child: Text('No albums found'));
        return RefreshIndicator(
          onRefresh: () async => setState(() {
            _future = context.read<PlayerController>().api!.getAlbumList();
          }),
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate:
                const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, childAspectRatio: 0.78, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: albums.length,
            itemBuilder: (_, i) => AlbumCard(album: albums[i], onTap: () => openAlbum(context, albums[i])),
          ),
        );
      },
    );
  }
}

// ---------- Album detail ----------

class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key, required this.album});

  final Map<String, dynamic> album;

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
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
    final coverId = (widget.album['coverArt'] ?? widget.album['id']).toString();
    return Scaffold(
      appBar: AppBar(title: Text('${widget.album['name'] ?? 'Album'}')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
          final songs = snap.data ?? [];
          return ListView.builder(
            itemCount: songs.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Cover(url: api.coverUrl(coverId, size: 400), size: 120, radius: 12),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${widget.album['name'] ?? ''}',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                            Text('${widget.album['artist'] ?? ''}'),
                            Text('${songs.length} tracks',
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: songs.isEmpty ? null : () => player.playSongs(songs),
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Play all'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }
              final s = songs[i - 1];
              final dur = (s['duration'] is num) ? Duration(seconds: (s['duration'] as num).toInt()) : null;
              final isCurrent = player.currentSong?['id'] == s['id'];
              return ListTile(
                selected: isCurrent,
                leading: Text('$i', style: Theme.of(context).textTheme.bodySmall),
                title: Text('${s['title'] ?? '?'}'),
                subtitle: Text('${s['artist'] ?? ''}'),
                trailing: Text(dur != null ? fmtDuration(dur) : ''),
                onTap: () => player.playSongs(songs, start: i - 1),
              );
            },
          );
        },
      ),
      bottomNavigationBar: player.currentLabel != null
          ? MiniPlayer(onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const NowPlayingPage())))
          : null,
    );
  }
}

// ---------- Artists tab ----------

class ArtistsTab extends StatefulWidget {
  const ArtistsTab({super.key});

  @override
  State<ArtistsTab> createState() => _ArtistsTabState();
}

class _ArtistsTabState extends State<ArtistsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PlayerController>().api!.getArtists();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
        final artists = snap.data ?? [];
        return ListView.builder(
          itemCount: artists.length,
          itemBuilder: (_, i) {
            final a = artists[i];
            return ListTile(
              leading: CircleAvatar(child: Text('${a['name'] ?? '?'}'.characters.firstOrNull ?? '?')),
              title: Text('${a['name'] ?? '?'}'),
              subtitle: Text('${a['albumCount'] ?? 0} albums'),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => ArtistPage(artist: a))),
            );
          },
        );
      },
    );
  }
}

class ArtistPage extends StatefulWidget {
  const ArtistPage({super.key, required this.artist});

  final Map<String, dynamic> artist;

  @override
  State<ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends State<ArtistPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context
        .read<PlayerController>()
        .api!
        .getArtistAlbums(widget.artist['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.artist['name'] ?? 'Artist'}')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
          final albums = snap.data ?? [];
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate:
                const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, childAspectRatio: 0.78, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: albums.length,
            itemBuilder: (_, i) => AlbumCard(album: albums[i], onTap: () => openAlbum(context, albums[i])),
          );
        },
      ),
    );
  }
}

// ---------- Search tab ----------

class SearchTab extends StatefulWidget {
  const SearchTab({super.key});

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final query = TextEditingController();
  Future<Map<String, List<Map<String, dynamic>>>>? _future;

  void _run() {
    final q = query.text.trim();
    if (q.isEmpty) return;
    setState(() => _future = context.read<PlayerController>().api!.search(q));
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: query,
            decoration: InputDecoration(
              hintText: 'Songs, albums, artists…',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
            ),
            onSubmitted: (_) => _run(),
          ),
        ),
        Expanded(
          child: _future == null
              ? const Center(child: Text('Search your husky library'))
              : FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
                    final data = snap.data ?? {};
                    final songs = data['songs'] ?? [];
                    final albums = data['albums'] ?? [];
                    final artists = data['artists'] ?? [];
                    if (songs.isEmpty && albums.isEmpty && artists.isEmpty) {
                      return const Center(child: Text('No results'));
                    }
                    return ListView(
                      children: [
                        if (songs.isNotEmpty) ...[
                          const ListTile(title: Text('Songs', style: TextStyle(fontWeight: FontWeight.bold))),
                          for (final s in songs)
                            ListTile(
                              title: Text('${s['title'] ?? '?'}'),
                              subtitle: Text('${s['artist'] ?? ''} — ${s['album'] ?? ''}'),
                              trailing: const Icon(Icons.play_arrow),
                              onTap: () => player.playSongs(songs, start: songs.indexOf(s)),
                            ),
                        ],
                        if (albums.isNotEmpty) ...[
                          const ListTile(title: Text('Albums', style: TextStyle(fontWeight: FontWeight.bold))),
                          for (final a in albums)
                            ListTile(
                              title: Text('${a['name'] ?? a['title'] ?? '?'}'),
                              subtitle: Text('${a['artist'] ?? ''}'),
                              trailing: const Icon(Icons.album_outlined),
                              onTap: () => openAlbum(context, a),
                            ),
                        ],
                        if (artists.isNotEmpty) ...[
                          const ListTile(title: Text('Artists', style: TextStyle(fontWeight: FontWeight.bold))),
                          for (final a in artists)
                            ListTile(
                              title: Text('${a['name'] ?? '?'}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => ArtistPage(artist: a))),
                            ),
                        ],
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ---------- Settings tab ----------

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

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
          onPressed: () {
            player.detach();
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
                IconButton(iconSize: 40, icon: const Icon(Icons.skip_previous), onPressed: player.prev),
                IconButton(
                  iconSize: 64,
                  icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill),
                  onPressed: player.toggle,
                ),
                IconButton(iconSize: 40, icon: const Icon(Icons.skip_next), onPressed: player.next),
              ],
            ),
            const Divider(),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Up next', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (var i = 0; i < player.queue.length; i++)
              ListTile(
                dense: true,
                selected: i == player.queueIndex,
                title: Text('${player.queue[i]['title'] ?? '?'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${player.queue[i]['artist'] ?? ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => player.playSongs(player.queue, start: i),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../servers.dart';
import '../offline.dart';
import 'widgets.dart';
import 'album_page.dart';
import 'player_bar.dart';

class PlaylistsTab extends StatefulWidget {
  const PlaylistsTab({super.key, this.onOpen});

  final void Function(Map<String, dynamic> playlist)? onOpen;

  @override
  State<PlaylistsTab> createState() => _PlaylistsTabState();
}

class _PlaylistsTabState extends State<PlaylistsTab> {
  Future<List<Map<String, dynamic>>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool force = false}) {
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _future = force
        ? TabFutureCache.refresh('playlists:$sid', () => api.getPlaylists())
        : TabFutureCache.get('playlists:$sid', () => api.getPlaylists());
    setState(() {});
  }

  Future<void> _create() async {
    final api = context.read<PlayerController>().api!;
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New playlist'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Name'), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await api.createPlaylist(name.text.trim());
      if (mounted) _load(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
          final lists = snap.data ?? [];
          if (lists.isEmpty) return const Center(child: Text('No playlists yet'));
          return RefreshIndicator(
            onRefresh: () async => _load(force: true),
            child: ListView.builder(
              itemCount: lists.length,
              itemBuilder: (_, i) {
                final p = lists[i];
                final api = context.read<PlayerController>().api!;
                final coverId = (p['coverArt'] ?? p['id']).toString();
                return ListTile(
                  mouseCursor: SystemMouseCursors.click,
                  leading: Cover(url: api.coverUrl(coverId, size: 100), size: 44),
                  title: Text('${p['name'] ?? '?'}'),
                  subtitle: Text('${p['songCount'] ?? 0} songs'),
                  trailing: IconButton(
                    tooltip: 'Delete playlist',
                    icon: const Icon(Symbols.delete),
                    onPressed: () async {
                      await api.deletePlaylist(p['id'] as String);
                      _load(force: true);
                    },
                  ),
                  onTap: () {
                    if (widget.onOpen != null) {
                      widget.onOpen!(p);
                    } else {
                      Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => PlaylistPage(playlist: p)));
                    }
                  },
                );
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _create,
        child: const Icon(Symbols.add),
      ),
    );
  }
}

class PlaylistPage extends StatefulWidget {
  const PlaylistPage({super.key, required this.playlist});

  final Map<String, dynamic> playlist;

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  Future<Map<String, dynamic>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool force = false}) {
    final api = context.read<PlayerController>().api!;
    _future = force
        ? TabFutureCache.refresh(
            'playlist:${widget.playlist['id']}', () => api.getPlaylist(widget.playlist['id'] as String))
        : TabFutureCache.get(
            'playlist:${widget.playlist['id']}', () => api.getPlaylist(widget.playlist['id'] as String));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api!;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.playlist['name'] ?? 'Playlist'}')),
      bottomNavigationBar: const PlayerBar(),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
          final songs = ((snap.data?['entry'] as List?) ?? []).cast<Map<String, dynamic>>();
          final total = songs.fold(Duration.zero,
              (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt()));
          return SongCollectionView(
            title: '${widget.playlist['name'] ?? 'Playlist'}',
            stats: '${songs.length} tracks · ${fmtDuration(total)}',
            coverUrl: randomCover(api, songs,
                seed: 'playlist:${widget.playlist['id']}'.hashCode),
            songs: songs,
            showNumbers: true,
            onPlayAll: songs.isEmpty ? null : () => player.playSongs(songs),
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
                          content:
                              Text('Downloaded $n of ${songs.length} tracks')));
                    }
                  },
            onPlay: (visible, start) => player.playSongs(visible, start: start),
            onRemove: (song) async {
              final idx = songs.indexWhere((s) => s['id'] == song['id']);
              if (idx < 0) return;
              await api.updatePlaylist(widget.playlist['id'] as String,
                  songIndexesToRemove: [idx]);
              _load(force: true);
            },
          );
        },
      ),
    );
  }
}

class RadioTab extends StatefulWidget {
  const RadioTab({super.key});

  @override
  State<RadioTab> createState() => _RadioTabState();
}

class _RadioTabState extends State<RadioTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _future =
        TabFutureCache.get('radio:$sid', () => api.getRadioStations());
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
        final stations = snap.data ?? [];
        if (stations.isEmpty) return const Center(child: Text('No radio stations on the server'));
        return ListView.builder(
          itemCount: stations.length,
          itemBuilder: (_, i) {
            final s = stations[i];
            return ListTile(
              mouseCursor: SystemMouseCursors.click,
              leading: const CircleAvatar(child: Icon(Symbols.radio)),
              title: Text('${s['name'] ?? '?'}'),
              subtitle: Text('${s['genre'] ?? ''} · ${s['bitRate'] ?? ''}kbps'),
              trailing: const Icon(Symbols.play_arrow),
              onTap: () => player.playRadio('${s['streamUrl']}', '${s['name'] ?? 'Radio'}'),
            );
          },
        );
      },
    );
  }
}

class FoldersTab extends StatefulWidget {
  const FoldersTab({super.key, this.onOpenAlbum});

  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<FoldersTab> createState() => _FoldersTabState();
}

class _FoldersTabState extends State<FoldersTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _future =
        TabFutureCache.get('folders:$sid', () => api.getIndexArtists());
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
              mouseCursor: SystemMouseCursors.click,
              leading: const Icon(Symbols.folder),
              title: Text('${a['name'] ?? '?'}'),
              subtitle: Text('${a['albumCount'] ?? 0} albums'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ArtistPage(
                      artist: a, onOpen: widget.onOpenAlbum))),
            );
          },
        );
      },
    );
  }
}

class SearchViewPage extends StatefulWidget {
  const SearchViewPage(
      {super.key, required this.onOpenSearch, this.onOpenAlbum});

  final void Function(String q) onOpenSearch;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<SearchViewPage> createState() => _SearchViewPageState();
}

class _SearchViewPageState extends State<SearchViewPage> {
  final query = TextEditingController();
  Future<Map<String, List<Map<String, dynamic>>>>? _future;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void _run([String? q]) {
    final text = (q ?? query.text).trim();
    if (text.isEmpty) return;
    query.text = text;
    setState(() => _future = context.read<PlayerController>().api!.search(text));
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
              hintText: 'Songs, artists and more',
              prefixIcon: const Icon(Symbols.search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
            onSubmitted: _run,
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
                    final songs = snap.data?['songs'] ?? [];
                if (songs.isEmpty) return const Center(child: Text('No results'));
                return SongCollectionView(
                  title: 'Results',
                  stats: '${songs.length} tracks',
                  songs: songs,
                  onPlayAll: () => player.playSongs(songs),
                  onPlay: (visible, start) => player.playSongs(visible, start: start),
                );
                  },
                ),
        ),
      ],
    );
  }
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initial, this.onOpenAlbum});

  final String? initial;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController query;
  Future<Map<String, List<Map<String, dynamic>>>>? _future;

  @override
  void initState() {
    super.initState();
    query = TextEditingController(text: widget.initial ?? '');
    if (query.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  void _run() {
    final q = query.text.trim();
    if (q.isEmpty) return;
    setState(() => _future = context.read<PlayerController>().api!.search(q));
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: TextField(
          controller: query,
          decoration: const InputDecoration(hintText: 'Songs, artists and more', border: InputBorder.none),
          autofocus: widget.initial == null,
          onSubmitted: (_) => _run(),
        ),
        actions: [
          IconButton(mouseCursor: SystemMouseCursors.click, icon: const Icon(Symbols.search), tooltip: 'Search', onPressed: _run),
          IconButton(mouseCursor: SystemMouseCursors.click, icon: const Icon(Symbols.close), tooltip: 'Close', onPressed: () => Navigator.pop(context)),
        ],
      ),
      body: _future == null
          ? const Center(child: Text('Search your husky library'))
          : FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
                final songs = snap.data?['songs'] ?? [];
                final albums = snap.data?['albums'] ?? [];
                final artists = snap.data?['artists'] ?? [];
                if (songs.isEmpty && albums.isEmpty && artists.isEmpty) {
                  return const Center(child: Text('No results'));
                }
                return ListView(
                  children: [
                    if (songs.isNotEmpty) ...[
                      const ListTile(title: Text('Songs', style: TextStyle(fontWeight: FontWeight.bold))),
                      for (final s in songs)
                        SongRow(song: s, onTap: () => player.playSongs(songs, start: songs.indexOf(s))),
                    ],
                    if (albums.isNotEmpty) ...[
                      const ListTile(title: Text('Albums', style: TextStyle(fontWeight: FontWeight.bold))),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 180, childAspectRatio: 0.78, crossAxisSpacing: 12, mainAxisSpacing: 12),
                        itemCount: albums.length,
                        itemBuilder: (_, i) => AlbumCard(
                          album: albums[i],
                          onTap: widget.onOpenAlbum != null
                              ? () {
                                  final a = albums[i];
                                  Navigator.of(context).pop();
                                  widget.onOpenAlbum!(a);
                                }
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          AlbumPage(album: albums[i]))),
                        ),
                      ),
                    ],
                    if (artists.isNotEmpty) ...[
                      const ListTile(title: Text('Artists', style: TextStyle(fontWeight: FontWeight.bold))),
                      for (final a in artists)
                        ListTile(
                          title: Text('${a['name'] ?? '?'}'),
                          trailing: const Icon(Symbols.chevron_right),
                          onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => ArtistPage(
                                      artist: a,
                                      onOpen: widget.onOpenAlbum == null
                                          ? null
                                          : (album) {
                                              Navigator.of(context).pop();
                                              widget.onOpenAlbum!(album);
                                            }))),
                        ),
                    ],
                  ],
                );
              },
            ),
    );
  }
}

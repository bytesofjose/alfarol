import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../servers.dart';
import '../settings.dart';
import '../offline.dart';
import '../local.dart';
import 'widgets.dart';
import 'album_page.dart';

class SongsTab extends StatefulWidget {
  const SongsTab({super.key, this.onOpenAlbum});

  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends State<SongsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool force = false}) {
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    Future<List<Map<String, dynamic>>> fetch() => api.getAllSongs();
    _future = force
        ? TabFutureCache.refresh('allsongs:$sid', fetch)
        : TabFutureCache.get('allsongs:$sid', fetch);
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final offlineMode = context.watch<SettingsStore>().offlineMode;
    if (offlineMode) {
      final offline = context.watch<OfflineStore>();
      final songs = offline.localSongs();
      if (songs.isEmpty) {
        return const Center(child: Text('No downloads yet — open an album and tap Download'));
      }
      return SongCollectionView(
        title: 'Songs',
        stats:
            '${songs.length} downloaded track${songs.length == 1 ? '' : 's'} · ${fmtDuration(songs.fold(Duration.zero, (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt())))}',
        coverUrl: randomCover(player.api, songs, seed: 'favorites'.hashCode),
        songs: songs,
        showNumbers: true,
        onPlayAll: () => player.playSongs(songs),
        onPlay: (visible, start) => player.playSongs(visible, start: start),
        onOpenAlbum: widget.onOpenAlbum,
      );
    }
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
                Text('Failed: ${snap.error}'),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => setState(_load),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final songs = snap.data ?? [];
        if (songs.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No songs found on this server'),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => setState(_load),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final total = songs.fold(
            Duration.zero, (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt()));
        return RefreshIndicator(
          onRefresh: () async => setState(() => _load(force: true)),
          child: SongCollectionView(
            title: 'Songs',
            stats: '${songs.length} tracks · ${fmtDuration(total)}',
            coverUrl: randomCover(player.api, songs, seed: 'songs'.hashCode),
            songs: songs,
            showNumbers: true,
            pagination: 'paged',
            onPlayAll: songs.isEmpty ? null : () => player.playSongs(songs),
            onDownloadAll: songs.isEmpty
                ? null
                : () async {
                    final off = context.read<OfflineStore>();
                    final api = player.api!;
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
            onOpenAlbum: widget.onOpenAlbum,
          ),
        );
      },
    );
  }
}

class AlbumsTab extends StatefulWidget {
  const AlbumsTab({super.key, this.onOpen});

  final void Function(Map<String, dynamic> album)? onOpen;

  @override
  State<AlbumsTab> createState() => _AlbumsTabState();
}

class _AlbumsTabState extends State<AlbumsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _future = TabFutureCache.get('albums:$sid', () => api.getAlbumList(size: 100));
  }

  Future<void> _reload() async {
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    setState(() {
      _future = TabFutureCache.refresh('albums:$sid', () => api.getAlbumList(size: 100));
    });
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
        final albums = snap.data ?? [];
        return RefreshIndicator(
          onRefresh: _reload,
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180, childAspectRatio: 0.78, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: albums.length,
            itemBuilder: (_, i) => AlbumCard(
              album: albums[i],
              onTap: widget.onOpen != null
                  ? () => widget.onOpen!(albums[i])
                  : () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => AlbumPage(album: albums[i]))),
            ),
          ),
        );
      },
    );
  }
}

class ArtistsTab extends StatefulWidget {
  const ArtistsTab({super.key, this.onOpenAlbum});

  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<ArtistsTab> createState() => _ArtistsTabState();
}

class _ArtistsTabState extends State<ArtistsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _future = TabFutureCache.get('artists:$sid', () => api.getArtists());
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
              leading: CircleAvatar(child: Text('${a['name'] ?? '?'}'.characters.firstOrNull ?? '?')),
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

class FavoritesTab extends StatefulWidget {
  const FavoritesTab({super.key, this.onOpenAlbum});

  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<FavoritesTab> createState() => _FavoritesTabState();
}

class _FavoritesTabState extends State<FavoritesTab> {
  Future<Map<String, List<Map<String, dynamic>>>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool force = false}) {
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _future = force
        ? TabFutureCache.refresh('starred:$sid', () => api.getStarred())
        : TabFutureCache.get('starred:$sid', () => api.getStarred());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
        final songs = snap.data?['songs'] ?? [];
        if (songs.isEmpty) return const Center(child: Text('No favorites yet — tap a heart'));
        final total = songs.fold(
            Duration.zero, (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt()));
        return RefreshIndicator(
          onRefresh: () async => _load(force: true),
          child: SongCollectionView(
            title: 'Favorites',
            stats: '${songs.length} liked track${songs.length == 1 ? '' : 's'} · ${fmtDuration(total)}',
            coverUrl: randomCover(player.api, songs, seed: 'local'.hashCode),
            songs: songs,
            showNumbers: true,
            pagination: 'paged',
            onPlayAll: () => player.playSongs(songs),
            onDownloadAll: () async {
              final off = context.read<OfflineStore>();
              final api = player.api!;
              var n = 0;
              for (final s in songs) {
                if (await off.downloadTrack(api, s)) n++;
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Downloaded $n of ${songs.length} tracks')));
              }
            },
            onPlay: (visible, start) => player.playSongs(visible, start: start),
            onOpenAlbum: widget.onOpenAlbum,
          ),
        );
      },
    );
  }
}

class LocalTab extends StatefulWidget {
  const LocalTab({super.key, this.onOpenAlbum});

  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<LocalTab> createState() => _LocalTabState();
}

class _LocalTabState extends State<LocalTab> {
  final pathCtl = TextEditingController();

  @override
  void dispose() {
    pathCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final local = context.watch<LocalStore>();
    final player = context.watch<PlayerController>();
    final songs = local.songs;
    final total = songs.fold(
        Duration.zero, (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt()));
    if (local.scanning || songs.isEmpty) {
      return Column(
        children: [
          CollectionBanner(
            title: 'This device',
            stats: local.hasLibrary
                ? '${songs.length} local track${songs.length == 1 ? '' : 's'} · ${fmtDuration(total)}'
                : 'Add a music folder to build your local library',
            onPlayAll: songs.isEmpty ? null : () => player.playLocal(songs),
          ),
          _folderControls(context, local, player),
          Expanded(
            child: local.scanning
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('No local audio files found')),
          ),
        ],
      );
    }
    return SongCollectionView(
      title: 'This device',
      stats:
          '${songs.length} local track${songs.length == 1 ? '' : 's'} · ${fmtDuration(total)}',
      songs: songs,
      showNumbers: true,
      onPlayAll: () => player.playLocal(songs),
      onPlay: (visible, start) => player.playLocal(visible, start: start),
      middle: _folderControls(context, local, player),
      onOpenAlbum: widget.onOpenAlbum,
    );
  }

  Widget _folderControls(
      BuildContext context, LocalStore local, PlayerController player) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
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
                    pathCtl.clear();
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
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: 'Rescan',
                icon: const Icon(Symbols.refresh),
                onPressed: local.scanning ? null : () => local.rescan(),
              ),
            ],
          ),
        ),
        if (local.folders.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Wrap(
              spacing: 8,
              children: [
                for (final f in local.folders)
                  Chip(
                    label: Text(f, style: const TextStyle(fontSize: 12)),
                    deleteIcon: const Icon(Symbols.close, size: 14),
                    onDeleted: () => local.removeFolder(f),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

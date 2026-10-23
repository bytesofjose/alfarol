import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../settings.dart';
import '../offline.dart';
import 'widgets.dart';
import 'album_page.dart';

class SongsTab extends StatefulWidget {
  const SongsTab({super.key});

  @override
  State<SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends State<SongsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PlayerController>().api!.getNewestSongs(albumCount: 30);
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
      return SongTable(
        songs: songs,
        showNumbers: true,
        onPlay: (visible, start) => player.playSongs(visible, start: start),
      );
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
        final songs = snap.data ?? [];
        return SongTable(
          songs: songs,
          showNumbers: true,
          onPlay: (visible, start) => player.playSongs(visible, start: start),
        );
      },
    );
  }
}

class AlbumsTab extends StatefulWidget {
  const AlbumsTab({super.key});

  @override
  State<AlbumsTab> createState() => _AlbumsTabState();
}

class _AlbumsTabState extends State<AlbumsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PlayerController>().api!.getAlbumList(size: 100);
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
          onRefresh: () async => setState(() {
            _future = context.read<PlayerController>().api!.getAlbumList(size: 100);
          }),
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180, childAspectRatio: 0.78, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: albums.length,
            itemBuilder: (_, i) => AlbumCard(
              album: albums[i],
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => AlbumPage(album: albums[i]))),
            ),
          ),
        );
      },
    );
  }
}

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
              mouseCursor: SystemMouseCursors.click,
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

class FavoritesTab extends StatefulWidget {
  const FavoritesTab({super.key});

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

  void _load() {
    _future = context.read<PlayerController>().api!.getStarred();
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
        return RefreshIndicator(
          onRefresh: () async => _load(),
          child: SongTable(
            songs: songs,
            onPlay: (visible, start) => player.playSongs(visible, start: start),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import 'widgets.dart';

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
      appBar: AppBar(title: Text('${widget.album['name'] ?? widget.album['title'] ?? 'Album'}')),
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
                            Text('${widget.album['name'] ?? widget.album['title'] ?? ''}',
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
              return SongRow(song: s, number: i, onTap: () => player.playSongs(songs, start: i - 1));
            },
          );
        },
      ),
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
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180, childAspectRatio: 0.78, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: albums.length,
            itemBuilder: (_, i) => AlbumCard(
              album: albums[i],
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => AlbumPage(album: albums[i]))),
            ),
          );
        },
      ),
    );
  }
}

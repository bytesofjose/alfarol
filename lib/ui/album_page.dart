import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../offline.dart';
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
    return Scaffold(
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Failed: ${snap.error}'));
          final songs = snap.data ?? [];
          final total = songs.fold(Duration.zero,
              (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt()));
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
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Text('${widget.album['name'] ?? widget.album['title'] ?? 'Album'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SongCollectionView(
            title: '${widget.album['name'] ?? widget.album['title'] ?? 'Album'}',
            stats:
                '${widget.album['artist'] ?? ''} · ${songs.length} tracks · ${fmtDuration(total)}',
            coverUrl: randomCover(api, songs,
                seed: 'album:${widget.album['id']}'.hashCode),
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
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ArtistPage extends StatefulWidget {
  const ArtistPage({super.key, required this.artist, this.onOpen});

  final Map<String, dynamic> artist;
  final void Function(Map<String, dynamic> album)? onOpen;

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
              onTap: widget.onOpen != null
                  ? () {
                      final a = albums[i];
                      Navigator.of(context).pop();
                      widget.onOpen!(a);
                    }
                  : () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => AlbumPage(album: albums[i]))),
            ),
          );
        },
      ),
    );
  }
}

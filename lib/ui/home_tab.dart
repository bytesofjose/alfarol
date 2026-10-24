import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../servers.dart';
import '../settings.dart';
import '../offline.dart';
import 'widgets.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  late Future<List<Map<String, dynamic>>> _newFuture;
  Future<List<Map<String, dynamic>>>? _recFuture;

  @override
  void initState() {
    super.initState();
    final api = context.read<PlayerController>().api!;
    final sid = context.read<ServerStore>().currentId ?? '';
    _newFuture = TabFutureCache.get(
        'home-new:$sid', () => api.getNewestSongs(albumCount: 12));
    _anotherBatch();
  }

  void _anotherBatch() {
    _recFuture = context.read<PlayerController>().api!.getRandomSongs(size: 9);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final offlineMode = context.watch<SettingsStore>().offlineMode;
    if (offlineMode) {
      final player = context.watch<PlayerController>();
      final songs = context.watch<OfflineStore>().localSongs();
      if (songs.isEmpty) {
        return const Center(child: Text('Offline mode — no downloads yet'));
      }
      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            color: Colors.orange.withValues(alpha: 0.2),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Symbols.offline_bolt, size: 16),
                SizedBox(width: 6),
                Text('Offline mode — local library'),
              ],
            ),
          ),
          Expanded(
            child: SongTable(
              songs: songs,
              showNumbers: true,
              onPlay: (visible, start) => player.playSongs(visible, start: start),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Home', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _newFuture,
          builder: (context, snap) => _section(
            context,
            title: 'Newly added',
            snap: snap,
            onPlayAll: (songs) => context.read<PlayerController>().playSongs(songs),
          ),
        ),
        const SizedBox(height: 16),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _recFuture,
          builder: (context, snap) => _section(
            context,
            title: 'Recommended for You',
            snap: snap,
            onPlayAll: (songs) => context.read<PlayerController>().playSongs(songs),
            trailing: OutlinedButton(onPressed: _anotherBatch, child: const Text('Another batch')),
          ),
        ),
        const SizedBox(height: 24),
        const Center(child: Text("You've reached the bottom")),
      ],
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required AsyncSnapshot<List<Map<String, dynamic>>> snap,
    required void Function(List<Map<String, dynamic>>) onPlayAll,
    Widget? trailing,
  }) {
    final player = context.watch<PlayerController>();
    if (snap.connectionState == ConnectionState.waiting) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (snap.hasError) return Text('Failed: ${snap.error}');
    final songs = snap.data ?? [];
    if (songs.isEmpty) return const SizedBox.shrink();
    final cols = MediaQuery.of(context).size.width > 1100
        ? 3
        : (MediaQuery.of(context).size.width > 700 ? 2 : 1);
    final per = (songs.length / cols).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          onPlayAll: () => onPlayAll(songs),
          trailing: trailing,
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < cols; c++)
              Expanded(
                child: Column(
                  children: [
                    for (var i = c * per; i < (c + 1) * per && i < songs.length; i++)
                        SongRow(
                          song: songs[i],
                          onTap: () => player.playSongs(songs, start: i),
                        ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

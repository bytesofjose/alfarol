import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:math' show sin;
import '../player/player_controller.dart';
import 'widgets.dart';
import '../widgets/husky_mascot.dart';

class CinemaPage extends StatefulWidget {
  const CinemaPage({super.key});

  @override
  State<CinemaPage> createState() => _CinemaPageState();
}

class _CinemaPageState extends State<CinemaPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final song = player.currentSong;
    final coverId = player.currentCoverId;
    final playing = player.stateLabel == 'playing';
    return Scaffold(
      appBar: AppBar(title: const Text('Cinema')),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 360,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (api != null && coverId != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(
                      api.coverUrl(coverId, size: 800),
                      width: 312,
                      height: 312,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const HuskyMascot(size: 200, happy: true),
                    ),
                  )
                else
                  HuskyMascot(size: 200, happy: playing),
                const SizedBox(height: 16),
                Text(player.currentLabel ?? 'Nothing playing',
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold)),
                if (song != null) ...[
                  const SizedBox(height: 4),
                  Text('${song['artist'] ?? ''}',
                      style: Theme.of(context).textTheme.titleMedium),
                  Text('${song['album'] ?? ''}',
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FormatBadge(song: song),
                      const SizedBox(width: 8),
                      Text(fmtBitrate(song['bitRate']),
                          style: Theme.of(context).textTheme.bodyMedium),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              children: [
                TabBar(
                  controller: _tabs,
                  tabs: const [
                    Tab(icon: Icon(Symbols.queue_music), text: 'Up next'),
                    Tab(icon: Icon(Symbols.lyrics), text: 'Lyrics'),
                    Tab(icon: Icon(Symbols.graphic_eq), text: 'Visualizer'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: const [
                      _CinemaQueue(),
                      _CinemaLyrics(),
                      _CinemaVisual(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CinemaQueue extends StatelessWidget {
  const _CinemaQueue();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    if (player.queue.isEmpty) {
      return const Center(child: Text('Queue is empty'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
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
          onTap: () => player.playSongs(player.queue, start: i),
        );
      },
    );
  }
}

class _CinemaLyrics extends StatefulWidget {
  const _CinemaLyrics();

  @override
  State<_CinemaLyrics> createState() => _CinemaLyricsState();
}

class _CinemaLyricsState extends State<_CinemaLyrics> {
  final _scroll = ScrollController();
  bool _follow = true;
  int _line = -1;
  String? _songId;
  Future<String>? _lyrFuture;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeJump(int line, int count) {
    if (line == _line) return;
    _line = line;
    if (!_follow || !_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = (line * 28.0).clamp(
          0.0, (_scroll.position.maxScrollExtent));
      _scroll.jumpTo(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final song = player.currentSong;
    final id = song?['id']?.toString();
    if (api == null || id == null) {
      return const Center(child: Text('Nothing playing'));
    }
    if (id != _songId) {
      _songId = id;
      _line = -1;
      _follow = true;
      _lyrFuture = api.getLyrics(id);
    }
    return FutureBuilder<String>(
      future: _lyrFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Lyrics failed: ${snap.error}'),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => setState(
                      () => _lyrFuture = api.getLyrics(id)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final lines = (snap.data ?? '')
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        if (lines.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${song!['title'] ?? 'This track'}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const Text('No lyrics on the server for this track.'),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => setState(
                      () => _lyrFuture = api.getLyrics(id)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        return StreamBuilder<Duration>(
          stream: player.positionStream,
          builder: (context, posSnap) => StreamBuilder<Duration?>(
            stream: player.durationStream,
            builder: (context, durSnap) {
              final pos = posSnap.data ?? Duration.zero;
              final dur = durSnap.data ?? Duration.zero;
              final frac = dur.inMilliseconds <= 0
                  ? 0.0
                  : (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
              final line =
                  (frac * lines.length).floor().clamp(0, lines.length - 1);
              _maybeJump(line, lines.length);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        Text('${fmtDuration(pos)} / ${fmtDuration(dur)}',
                            style: Theme.of(context).textTheme.bodySmall),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            setState(() => _follow = true);
                            _line = -1;
                            _maybeJump(line, lines.length);
                          },
                          icon: Icon(
                              _follow
                                  ? Symbols.location_on
                                  : Symbols.location_off,
                              size: 16),
                          label: Text(_follow ? 'Following' : 'Follow'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n is UserScrollNotification && _follow) {
                          setState(() => _follow = false);
                        }
                        return false;
                      },
                      child: ListView.builder(
                        controller: _scroll,
                        itemExtent: 28,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        itemCount: lines.length,
                        itemBuilder: (_, i) {
                          final current = i == line;
                          return InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () {
                              if (dur.inMilliseconds > 0) {
                                player.seek(Duration(
                                    milliseconds:
                                        ((i / lines.length) *
                                                dur.inMilliseconds)
                                            .toInt()));
                              }
                            },
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                lines[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: current ? 16 : 14,
                                  fontWeight: current
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: current
                                      ? Theme.of(context)
                                          .colorScheme
                                          .primary
                                      : null,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _CinemaVisual extends StatelessWidget {
  const _CinemaVisual();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final color = Theme.of(context).colorScheme.primary;
    if (player.currentSong == null && player.radioLabel == null) {
      return const Center(child: Text('Nothing playing'));
    }
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, snap) {
        final ms = (snap.data ?? Duration.zero).inMilliseconds.toDouble();
        final live = player.stateLabel == 'playing';
        return Center(
          child: SizedBox(
            height: 220,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 48; i++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        height: live
                            ? 10 +
                                200 *
                                    (sin(i * 0.9 +
                                                    ms /
                                                        340 *
                                                        (1 + (i % 7) * 0.35))
                                                .abs() *
                                        (0.35 + (i % 5) * 0.16))
                                        .clamp(0.0, 1.0)
                            : 10.0,
                        decoration: BoxDecoration(
                          color: color.withValues(
                              alpha: 0.35 + (i % 8) * 0.08),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

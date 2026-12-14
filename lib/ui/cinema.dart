import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:math' show sin;
import 'dart:ui';
import 'package:palette_generator/palette_generator.dart';
import '../player/player_controller.dart';
import 'lyrics.dart';
import 'widgets.dart';
import 'anim_gate.dart';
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
    final coverUrl =
        (api != null && coverId != null) ? api.coverUrl(coverId, size: 800) : null;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Cinema'),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          _CinemaBackdrop(
              key: ValueKey(coverUrl ?? 'noidle'), coverUrl: coverUrl),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 88, 24, 24),
                  children: [
                    Center(
                      child: FractionallySizedBox(
                        widthFactor: 0.7,
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: coverUrl != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Image.network(
                                    coverUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        const HuskyMascot(
                                            size: 200, happy: true),
                                  ),
                                )
                              : const HuskyMascot(size: 200, happy: true),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(player.currentLabel ?? 'Nothing playing',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold)),
                    if (song != null) ...[
                      const SizedBox(height: 4),
                      Text('${song['artist'] ?? ''}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text('${song['album'] ?? ''}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FormatBadge(song: song),
                          const SizedBox(width: 8),
                          Text(fmtBitrate(song['bitRate']),
                              style:
                                  Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 64),
                  child: Column(
                    children: [
                      TabBar(
                        controller: _tabs,
                        tabs: const [
                          Tab(
                              icon: Icon(Symbols.queue_music),
                              text: 'Up next'),
                          Tab(icon: Icon(Symbols.lyrics), text: 'Lyrics'),
                          Tab(
                              icon: Icon(Symbols.graphic_eq),
                              text: 'Visualizer'),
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
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: const _CinemaBar(),
    );
  }
}

class _CinemaBackdrop extends StatelessWidget {
  const _CinemaBackdrop({super.key, required this.coverUrl});

  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    final fallback = Theme.of(context).colorScheme.surface;
    if (coverUrl == null) return Container(color: fallback);
    return FutureBuilder<PaletteGenerator>(
      future: PaletteGenerator.fromImageProvider(NetworkImage(coverUrl!)),
      builder: (context, snap) {
        final pal = snap.data;
        final a = pal?.dominantColor?.color ?? fallback;
        final b = pal?.darkMutedColor?.color ?? a;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [a, b],
            ),
          ),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 42, sigmaY: 42),
            child: Container(
                color: Theme.of(context)
                    .colorScheme
                    .surface
                    .withValues(alpha: 0.45)),
          ),
        );
      },
    );
  }
}

class _CinemaBar extends StatefulWidget {
  const _CinemaBar();

  @override
  State<_CinemaBar> createState() => _CinemaBarState();
}

class _CinemaBarState extends State<_CinemaBar> {
  Timer? _poll;
  bool _busy = false;
  Duration _pos = Duration.zero;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (!mounted || _busy) return;
      _busy = true;
      try {
        final p = await context.read<PlayerController>().freshPosition();
        if (!mounted) return;
        if (p != _pos) setState(() => _pos = p);
      } finally {
        _busy = false;
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final playing = player.stateLabel == 'playing';
    final dur = player.durationNow;
    final max = dur.inMilliseconds.toDouble();
    final v = max <= 0
        ? 0.0
        : _pos.inMilliseconds.toDouble().clamp(0.0, max);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.8,
              child: Row(
                children: [
                  Text(fmtDuration(_pos),
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Slider(
                      mouseCursor: SystemMouseCursors.click,
                      value: v,
                      max: max <= 0 ? 1 : max,
                      onChanged: (nv) {
                        final d = Duration(milliseconds: nv.toInt());
                        setState(() => _pos = d);
                        player.seek(d);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(fmtDuration(dur),
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: 'Stop',
                icon: const Icon(Symbols.stop),
                onPressed: player.stop,
              ),
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: 'Previous',
                icon: const Icon(Symbols.skip_previous),
                onPressed: () => player.prev(),
              ),
              OrbPlayButton(playing: playing, onTap: player.toggle),
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: 'Next',
                icon: const Icon(Symbols.skip_next),
                onPressed: () => player.next()),
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: switch (player.repeatMode) {
                  1 => 'Repeat all',
                  2 => 'Repeat one',
                  _ => 'Repeat off',
                },
                icon: Icon(switch (player.repeatMode) {
                  1 => Symbols.repeat_on,
                  2 => Symbols.repeat_one_on,
                  _ => Symbols.repeat,
                }),
                onPressed: player.cycleRepeat,
              ),
            ],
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
    final scheme = Theme.of(context).colorScheme;
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: player.queue.length,
      itemBuilder: (_, i) {
        final s = player.queue[i];
        final selected = i == player.queueIndex;
        return _CinemaQueueRow(
          selected: selected,
          selectedColor: scheme.primary.withValues(alpha: 0.2),
          title: '${s['title'] ?? '?'}',
          subtitle: '${s['artist'] ?? ''}',
          onTap: () => player.playSongs(player.queue, start: i),
        );
      },
    );
  }
}

class _CinemaQueueRow extends StatefulWidget {
  const _CinemaQueueRow({
    required this.selected,
    required this.selectedColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final Color selectedColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  State<_CinemaQueueRow> createState() => _CinemaQueueRowState();
}

class _CinemaQueueRowState extends State<_CinemaQueueRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        decoration: BoxDecoration(
          color: _hover
              ? Colors.white.withValues(alpha: 0.1)
              : (widget.selected ? widget.selectedColor : null),
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          hoverColor: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          onTap: widget.onTap,
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(widget.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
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
  Future<LyricsData>? _lyrFuture;
  Timer? _poll;
  bool _pollBusy = false;
  Duration? _livePos;
  DateTime? _liveAt;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      if (!mounted || _pollBusy) return;
      _pollBusy = true;
      try {
        final p = await context.read<PlayerController>().freshPosition();
        if (!mounted) return;
        if (_livePos != p) {
          setState(() {
            _livePos = p;
            _liveAt = DateTime.now();
          });
        }
      } catch (_) {
      } finally {
        _pollBusy = false;
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  int _currentLine(LyricsData data, Duration pos, Duration dur) {
    final lines = data.lines;
    if (lines.isEmpty) return 0;
    if (data.synced) {
      var lo = 0;
      var hi = lines.length - 1;
      var best = 0;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        if (lines[mid].at <= pos) {
          best = mid;
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
      }
      return best;
    }
    final frac = dur.inMilliseconds <= 0
        ? 0.0
        : (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
    return (frac * lines.length).floor().clamp(0, lines.length - 1);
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
    if (api == null || id == null || song == null) {
      return const Center(child: Text('Nothing playing'));
    }
    final track = song;
    if (id != _songId) {
      _songId = id;
      _line = -1;
      _follow = true;
      _livePos = null;
      _liveAt = null;
      _lyrFuture = fetchLyrics(api, track);
    }
    return FutureBuilder<LyricsData>(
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
                      () => _lyrFuture = fetchLyrics(api, track)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final data = snap.data ?? const LyricsData([], false);
        final lines = data.lines;
        if (lines.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${track['title'] ?? 'This track'}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const Text('No lyrics found (server + LRCLIB).'),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => setState(
                      () => _lyrFuture = fetchLyrics(api, track)),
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
              final liveOk = _livePos != null &&
                  _liveAt != null &&
                  DateTime.now().difference(_liveAt!) <
                      const Duration(seconds: 1);
              final pos =
                  (liveOk ? _livePos : null) ?? posSnap.data ?? Duration.zero;
              final dur = durSnap.data ?? Duration.zero;
              final line = _currentLine(data, pos, dur);
              _maybeJump(line, lines.length);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        Text('${fmtDuration(pos)} / ${fmtDuration(dur)}',
                            style: Theme.of(context).textTheme.bodySmall),
                        if (data.synced)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Text('synced',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary)),
                          ),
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
                          final target = data.synced
                              ? lines[i].at
                              : (dur.inMilliseconds > 0
                                  ? Duration(
                                      milliseconds: ((i / lines.length) *
                                              dur.inMilliseconds)
                                          .toInt())
                                  : null);
                          return InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: target == null
                                ? null
                                : () => player.seek(target),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                lines[i].text,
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

class _CinemaVisual extends StatefulWidget {
  const _CinemaVisual();

  @override
  State<_CinemaVisual> createState() => _CinemaVisualState();
}

class _CinemaVisualState extends State<_CinemaVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1600));
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final color = Theme.of(context).colorScheme.primary;
    if (player.currentSong == null && player.radioLabel == null) {
      return const Center(child: Text('Nothing playing'));
    }
    final songId = player.currentSong?['id']?.hashCode ?? 0;
    final visualPlaying =
        shouldAnimateVisual(playing: player.stateLabel == 'playing');
    if (visualPlaying) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      if (_clock.isAnimating) _clock.stop();
    }
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, snap) {
        final ms = (snap.data ?? Duration.zero).inMilliseconds.toDouble();
        return AnimatedBuilder(
          animation: _clock,
          builder: (context, _) {
            final t = _clock.value * 6.28318 + ms / 900 + songId % 7;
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
                            margin:
                                const EdgeInsets.symmetric(horizontal: 2),
                            height: 10 +
                                200 *
                                    (sin(t * (1 + (i % 7) * 0.35) + i * 0.9)
                                            .abs() *
                                        (0.35 + (i % 5) * 0.16))
                                        .clamp(0.0, 1.0),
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
      },
    );
  }
}
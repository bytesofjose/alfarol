import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../offline.dart';
import '../settings.dart';
import 'now_playing.dart';
import 'player_bar_layout.dart';
import 'volume_hint.dart';
import 'widgets.dart';
import 'anim_gate.dart';
import '../widgets/husky_mascot.dart';

// ---------- Bottom player bar ----------

class _VolumeControl extends StatefulWidget {
  const _VolumeControl();

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  double? _drag;
  double? _applied;
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final value = (_drag ?? player.volume).clamp(0.0, 1.0);
    final showHint = shouldShowVolumeHint(
        dragging: _drag != null, hovering: _hovering);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Slider(
            mouseCursor: SystemMouseCursors.click,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            value: value,
            onChanged: (v) {
              setState(() => _drag = v);
              if (_applied == null || volumePercentChanged(_applied!, v)) {
                _applied = v;
                player.setVolume(v);
              }
            },
            onChangeEnd: (v) async {
              await player.setVolume(v);
              if (mounted) {
                setState(() {
                  _drag = null;
                  _applied = null;
                });
              }
            },
          ),
          if (showHint)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Text(
                fmtVolumePercent(value),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final song = player.currentSong;
    final store = context.watch<SettingsStore>();
    final offline = context.watch<OfflineStore>();
    final playing = player.stateLabel == 'playing';
    final idle = player.currentLabel == null && player.radioLabel == null;
    final coverId = player.currentCoverId;
    final starred = song != null && song['starred'] != null;
    final downloaded = song != null && offline.has(song['id'] as String);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: store.glass
            ? Theme.of(context).colorScheme.surface.withValues(alpha: store.glassOpacity)
            : Theme.of(context).colorScheme.surfaceContainer,
      ),
      child: IntrinsicHeight(
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: playerBarLeftFlex,
            child: FractionallySizedBox(
              heightFactor: 0.9,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!idle && api != null && coverId != null)
                      InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => openCinema(context),
                        child: Cover(
                            url: api.coverUrl(coverId, size: 100), size: 52, radius: 6),
                      )
                    else
                      HuskyMascot(size: 52, happy: playing),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                              idle
                                  ? const Text('Nothing playing — pick a song',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600))
                                  : Builder(builder: (context) {
                                      final title =
                                          '${song?['title'] ?? ''}';
                                      return _MarqueeTitle(
                                          text: title, maxChars: 20);
                                    }),
                              if (!idle) ...[
                                _MarqueeTitle(
                                  text: '${song?['artist'] ?? ''}',
                                  maxChars: 20,
                                  style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(fontSize: 13) ??
                                      const TextStyle(fontSize: 13),
                                ),
                                _MarqueeTitle(
                                  text: '${song?['album'] ?? ''}',
                                  maxChars: 20,
                                  style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(fontSize: 13) ??
                                      const TextStyle(fontSize: 13),
                                ),
                              ],
                        ],
                      ),
                    ),
                    if (song != null && store.badgePlaybar) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(
                          height: 44,
                          child: VerticalDivider(width: 1, thickness: 1),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FormatBadge(song: song, animated: true),
                          const SizedBox(height: 2),
                              Text(
                                'Bitrate: ${(() {
                                  final b = fmtBitrate(song['bitRate']);
                                  return b.isEmpty ? '–' : b;
                                })()}',
                                maxLines: 1,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontSize: 10),
                              ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              ),
          Expanded(
            flex: playerBarCenterFlex,
            child: Container(
              alignment: Alignment.center,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(30, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  tooltip: 'Stop',
                  icon: const Icon(Symbols.stop),
                  onPressed: player.stop,
                ),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(30, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  tooltip: 'Shuffle',
                  icon: Icon(
                      player.shuffle ? Symbols.shuffle_on : Symbols.shuffle),
                  color: player.shuffle
                      ? Theme.of(context).colorScheme.primary
                      : null,
                  onPressed: player.toggleShuffle,
                ),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(30, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    tooltip: 'Previous',
                    icon: const Icon(Symbols.skip_previous),
                    onPressed: () => player.prev()),
                OrbPlayButton(playing: playing, onTap: player.toggle),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(30, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    tooltip: 'Next',
                    icon: const Icon(Symbols.skip_next),
                    onPressed: () => player.next()),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(30, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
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
                  color: player.repeatMode == 0
                      ? null
                      : Theme.of(context).colorScheme.primary,
                  onPressed: player.cycleRepeat,
                ),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(30, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    tooltip: 'Queue',
                    icon: const Icon(Symbols.queue_music),
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      builder: (_) => const QueueSheet(),
                    )),
              ],
            ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _timeLabel(context, true),
                    const SizedBox(width: 8),
                    Expanded(child: _progressBar(context)),
                    const SizedBox(width: 8),
                    _timeLabel(context, false),
                  ],
                ),
              ],
            ),
          ),
        ),
                Expanded(
                  flex: playerBarRightFlex,
                  child: Container(
                    alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (song != null)
                          IconButton(
                            mouseCursor: SystemMouseCursors.click,
                            tooltip: starred ? 'Unlike' : 'Like',
                            icon: Icon(
                                starred
                                    ? Symbols.favorite
                                    : Symbols.favorite_border,
                                color: starred
                                    ? Colors.pinkAccent
                                    : null,
                                fill: starred ? 1.0 : 0.0),
                            onPressed: () => player.toggleStar(song),
                          ),
                        if (song != null && api != null)
                          IconButton(
                            mouseCursor: SystemMouseCursors.click,
                            tooltip:
                                downloaded ? 'Downloaded' : 'Download',
                            icon: Icon(
                                downloaded
                                    ? Symbols.download_done
                                    : Symbols.download,
                                color:
                                    downloaded ? Colors.green : null),
                            onPressed: downloaded
                                ? null
                                : () async {
                                    final ok = await offline
                                        .downloadTrack(api, song);
                                    if (context.mounted && !ok) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  'Download failed')));
                                    }
                                  },
                          ),
                        IconButton(
                          mouseCursor: SystemMouseCursors.click,
                          style: IconButton.styleFrom(
                            padding: const EdgeInsets.only(
                                left: 4, top: 4, bottom: 4),
                            tapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                          tooltip: player.muted ? 'Unmute' : 'Mute',
                          icon: Icon(
                              player.muted || player.volume <= 0
                                  ? Symbols.volume_off
                                  : Symbols.volume_up,
                              size: 20),
                          onPressed: player.toggleMute,
                        ),
                        SizedBox(
                          width: 104,
                          child: _VolumeControl(),
                        ),
                        IconButton(
                          mouseCursor: SystemMouseCursors.click,
                          tooltip: 'Lyrics',
                          icon: const Icon(Symbols.lyrics),
                          onPressed: song == null
                              ? null
                              : () async {
                                  final lyrics =
                                      await api!.getLyrics(song['id'] as String);
                                  if (!context.mounted) return;
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('${song['title'] ?? 'Lyrics'}'),
                                      content: SingleChildScrollView(
                                        child: Text(lyrics.isEmpty
                                            ? 'No lyrics found.'
                                            : lyrics),
                                      ),
                                      actions: [
                                        TextButton(
                                            onPressed: () => Navigator.pop(ctx),
                                            child: const Text('Close')),
                                      ],
                                    ),
                                  );
                                },
                        ),
                      ],
                    ),
                  ),
                ),
                ],
              ),
            ),
        );
  }
}

class _MarqueeTitle extends StatefulWidget {
  const _MarqueeTitle(
      {required this.text,
      this.style =
          const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      this.maxChars});

  final String text;
  final TextStyle style;
  final int? maxChars;

  @override
  State<_MarqueeTitle> createState() => _MarqueeTitleState();
}

class _MarqueeTitleState extends State<_MarqueeTitle> {
  final _ctrl = ScrollController();
  bool _running = false;
  bool _playing = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _MarqueeTitle old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _running = false;
      if (_ctrl.hasClients) _ctrl.jumpTo(0);
    }
  }

  void _loop(double max) async {
    if (_running) return;
    _running = true;
    while (mounted && _playing) {
      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted || !_playing || !_ctrl.hasClients) break;
      final span = (widget.text.characters.length * 80)
          .clamp(1200, 5000)
          .toInt();
      await _ctrl.animateTo(max,
          duration: Duration(milliseconds: span), curve: Curves.linear);
      if (!mounted || !_playing || !_ctrl.hasClients) break;
      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted || !_playing || !_ctrl.hasClients) break;
      _ctrl.jumpTo(0);
    }
    _running = false;
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final playing = shouldAnimateMarquee(
        playing: context.watch<PlayerController>().isPlaying);
    if (_playing && !playing && _ctrl.hasClients) {
      _ctrl.jumpTo(0);
    }
    _playing = playing;
    return LayoutBuilder(builder: (context, cons) {
      var maxW = cons.maxWidth;
      final mc = widget.maxChars;
      if (mc != null && mc > 0 && widget.text.isNotEmpty) {
        final sample = marqueeSample(widget.text, mc);
        final cap = TextPainter(
            text: TextSpan(text: sample, style: style),
            textDirection: TextDirection.ltr,
            maxLines: 1)
          ..layout();
        if (cap.width > 0 && cap.width < maxW) maxW = cap.width;
      }
      final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: TextDirection.ltr,
          maxLines: 1)
        ..layout();
      if (tp.width <= maxW) {
        return Text(widget.text,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
      }
      if (maxW <= 0) {
        return Text(widget.text,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && playing && _ctrl.hasClients) {
          _loop(_ctrl.position.maxScrollExtent);
        }
      });
      return SizedBox(
        width: maxW,
        child: SingleChildScrollView(
          controller: _ctrl,
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: Text(widget.text, maxLines: 1, style: style),
        ),
      );
    });
  }
}

  Widget _timeLabel(BuildContext context, bool position) {    final player = context.watch<PlayerController>();
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, posSnap) => StreamBuilder<Duration?>(
        stream: player.durationStream,
        builder: (context, durSnap) {
          final pos = posSnap.data ?? Duration.zero;
          final dur = durSnap.data ?? Duration.zero;
          return Text(fmtDuration(position ? pos : dur),
              style: Theme.of(context).textTheme.bodySmall);
        },
      ),
    );
  }

  Widget _progressBar(BuildContext context) {
    final player = context.watch<PlayerController>();
    final store = context.watch<SettingsStore>();
    final song = player.currentSong;
    final idle = player.currentLabel == null && player.radioLabel == null;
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
                    final color = Theme.of(context).colorScheme.primary;
                    return switch (store.barStyle) {
                      'wave' => GestureDetector(
                          onTapDown: (d) {
                            final box = context.findRenderObject() as RenderBox?;
                            if (box != null && dur.inMilliseconds > 0) {
                              final f = (d.localPosition.dx / box.size.width).clamp(0.0, 1.0);
                              player.seek(Duration(
                                  milliseconds: (dur.inMilliseconds * f).toInt()));
                            }
                          },
                          child: ProgressWave(progress: frac, color: color),
                        ),
                      'waveform' => GestureDetector(
                          onTapDown: (d) {
                            final box = context.findRenderObject() as RenderBox?;
                            if (box != null && dur.inMilliseconds > 0) {
                              final f = (d.localPosition.dx / box.size.width).clamp(0.0, 1.0);
                              player.seek(Duration(
                                  milliseconds: (dur.inMilliseconds * f).toInt()));
                            }
                          },
                          child: ProgressWaveform(
                            progress: frac,
                            color: color,
                            seed: '${song?['id'] ?? 'idle'}',
                          ),
                        ),
                      _ => SizedBox(
                          height: 12,
                          child: Slider(
                            mouseCursor: SystemMouseCursors.click,
                            value: frac,
                            onChanged: idle
                                ? null
                                : (v) => player.seek(Duration(
                                    milliseconds:
                                        (dur.inMilliseconds * v).toInt())),
                          ),
                        ),
                    };
                  },
                ),
              );
  }


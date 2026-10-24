import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../offline.dart';
import '../settings.dart';
import 'now_playing.dart';
import 'widgets.dart';
import '../widgets/husky_mascot.dart';

// ---------- Bottom player bar ----------

class _VolumeControl extends StatefulWidget {
  const _VolumeControl();

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Slider(
      mouseCursor: SystemMouseCursors.click,
      value: (_drag ?? player.volume).clamp(0.0, 1.0),
      onChanged: (v) => setState(() => _drag = v),
      onChangeEnd: (v) async {
        await player.setVolume(v);
        if (mounted) setState(() => _drag = null);
      },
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: store.glass
            ? Theme.of(context).colorScheme.surface.withValues(alpha: store.glassOpacity)
            : Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Container(
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!idle && api != null && coverId != null)
                      InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const NowPlayingPage())),
                        child: Cover(
                            url: api.coverUrl(coverId, size: 100), size: 56, radius: 6),
                      )
                    else
                      HuskyMascot(size: 56, happy: playing),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                    idle
                                        ? 'Nothing playing — pick a song'
                                        : _shortTitle(
                                            '${song?['title'] ?? ''}'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600)),
                              ),
                              if (song != null && store.badgePlaybar) ...[
                                FormatBadge(song: song, animated: true),
                              ],
                            ],
                          ),
                          if (!idle) ...[
                            Text('${song?['artist'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontSize: 13)),
                            Text('${song?['album'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontSize: 13)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                  ),
              ),
        Expanded(
          flex: 4,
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
                  tooltip: 'Stop',
                  icon: const Icon(Symbols.stop),
                  onPressed: player.stop,
                ),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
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
                    tooltip: 'Previous',
                    icon: const Icon(Symbols.skip_previous),
                    onPressed: () => player.prev()),
                _PlayButton(playing: playing, onTap: player.toggle),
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
                  color: player.repeatMode == 0
                      ? null
                      : Theme.of(context).colorScheme.primary,
                  onPressed: player.cycleRepeat,
                ),
                IconButton(
                    mouseCursor: SystemMouseCursors.click,
                    tooltip: 'Queue',
                    icon: const Icon(Symbols.queue_music),
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      builder: (_) => const QueueSheet(),
                    )),
              ],
            ),
                const SizedBox(height: 4),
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
                flex: 3,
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
                                color:
                                    starred ? Colors.pinkAccent : null,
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
                        const Icon(Symbols.volume_up, size: 20),
                        SizedBox(
                          width: 120,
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
        );
  }

  String _shortTitle(String t) =>
      t.characters.length > 20 ? '${t.characters.take(20)}…' : t;

  Widget _timeLabel(BuildContext context, bool position) {
    final player = context.watch<PlayerController>();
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
                      _ => Slider(
                          mouseCursor: SystemMouseCursors.click,
                          value: frac,
                          onChanged: idle
                              ? null
                              : (v) => player.seek(Duration(
                                  milliseconds: (dur.inMilliseconds * v).toInt())),
                        ),
                    };
                  },
                ),
              );
  }
}

class _PlayButton extends StatefulWidget {
  const _PlayButton({required this.playing, required this.onTap});

  final bool playing;
  final VoidCallback onTap;

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: widget.playing ? 'Pause' : 'Play',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hover ? 1.1 : 1.0,
            duration: const Duration(milliseconds: 140),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _hover
                    ? Color.lerp(scheme.primary, Colors.white, 0.22)
                    : scheme.primary,
                boxShadow: _hover
                    ? [
                        BoxShadow(
                          color: scheme.primary.withValues(alpha: 0.55),
                          blurRadius: 14,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                widget.playing ? Symbols.pause : Symbols.play_arrow,
                color: scheme.onPrimary,
                size: 24,
                fill: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}


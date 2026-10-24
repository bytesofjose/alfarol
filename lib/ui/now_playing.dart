import 'dart:ui';

import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';
import '../settings.dart';
import '../offline.dart';
import 'widgets.dart';
import '../widgets/husky_mascot.dart';

// ---------- Queue + cinema view ----------

class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final glass = context.watch<SettingsStore>().glass;
    final blur = context.watch<SettingsStore>().glassBlur;
    Widget body;
    if (player.queue.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Queue is empty'),
      );
    } else {
      body = ListView.builder(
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
            onTap: () {
              player.playSongs(player.queue, start: i);
              Navigator.pop(context);
            },
          );
        },
      );
    }
    if (!glass) return body;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          color: Theme.of(context)
              .colorScheme
              .surface
              .withValues(alpha: context.watch<SettingsStore>().glassOpacity),
          child: body,
        ),
      ),
    );
  }
}
// ---------- Now playing ----------

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final song = player.currentSong;
    final playing = player.stateLabel == 'playing';
    final coverId = player.currentCoverId;
    final offline = context.watch<OfflineStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Now playing')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
          children: [
            if (api != null && coverId != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  api.coverUrl(coverId, size: 600),
                  width: 280,
                  height: 280,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const HuskyMascot(size: 200, happy: true),
                ),
              )
            else
              HuskyMascot(size: 200, happy: playing),
            const SizedBox(height: 16),
            Text(player.currentLabel ?? 'Nothing playing',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (song != null && song['album'] != null) Text(song['album']),
            const SizedBox(height: 8),
            StreamBuilder<Duration>(
              stream: player.positionStream,
              builder: (context, posSnap) => StreamBuilder<Duration?>(
                stream: player.durationStream,
                builder: (context, durSnap) {
                  final pos = posSnap.data ?? Duration.zero;
                  final dur = durSnap.data ?? Duration.zero;
                  final max = dur.inMilliseconds.toDouble();
                  return Column(
                    children: [
                      Slider(
                        mouseCursor: SystemMouseCursors.click,
                        value: max <= 0 ? 0 : pos.inMilliseconds.toDouble().clamp(0, max),
                        max: max <= 0 ? 1 : max,
                        onChanged: (v) => player.seek(Duration(milliseconds: v.toInt())),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [Text(fmtDuration(pos)), Text(fmtDuration(dur))],
                      ),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (song != null)
                  IconButton(
                    icon: Icon((song['starred'] != null) ? Symbols.favorite : Symbols.favorite_border,
                        color: (song['starred'] != null) ? Colors.pinkAccent : null,
                        fill: (song['starred'] != null) ? 1.0 : 0.0),
                    onPressed: () => player.toggleStar(song),
                  ),
                IconButton(mouseCursor: SystemMouseCursors.click, iconSize: 40, icon: const Icon(Symbols.skip_previous), onPressed: player.prev),
                FilledButton(
                  style: FilledButton.styleFrom(
                      shape: const CircleBorder(), padding: const EdgeInsets.all(16)),
                  onPressed: player.toggle,
                  child: Icon(playing ? Symbols.pause : Symbols.play_arrow, size: 32),
                ),
                IconButton(mouseCursor: SystemMouseCursors.click, iconSize: 40, icon: const Icon(Symbols.skip_next), onPressed: player.next),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Add to playlist',
                  icon: const Icon(Symbols.playlist_add),
                  onPressed: song == null ? null : () => showAddToPlaylist(context, song),
                ),
                if (song != null && api != null)
                  Builder(builder: (ctx) {
                    final off = ctx.watch<OfflineStore>();
                    final dl = off.has(song['id'] as String);
                    return IconButton(
                      tooltip: dl ? 'Downloaded' : 'Download',
                      icon: Icon(dl ? Symbols.download_done : Symbols.download,
                          color: dl ? Colors.green : null),
                      onPressed: dl ? null : () => off.downloadTrack(api, song),
                    );
                  }),
              ],
            ),
            if (offline.downloading && offline.progressLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Downloading ${offline.progressLabel}…',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => showModalBottomSheet(
                  context: context,
                  builder: (_) => const QueueSheet(),
                ),
                icon: const Icon(Symbols.queue_music),
                label: const Text('Up next'),
              ),
            ),
          ],
        ),
          ),
        ),
      ),
    );
  }
}

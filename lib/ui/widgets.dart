import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../player/player_controller.dart';

String fmtDuration(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  final h = d.inHours;
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

class Cover extends StatelessWidget {
  const Cover({super.key, required this.url, this.size = 56, this.radius = 8});

  final String url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: size == double.infinity ? null : size,
        height: size == double.infinity ? null : size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => AspectRatio(
          aspectRatio: 1,
          child: Container(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Icon(Icons.album_outlined),
          ),
        ),
      ),
    );
  }
}

class SongRow extends StatelessWidget {
  const SongRow({super.key, required this.song, this.onTap, this.number});

  final Map<String, dynamic> song;
  final VoidCallback? onTap;
  final int? number;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final isCurrent = player.currentSong?['id'] == song['id'];
    final starred = song['starred'] != null;
    final dur = (song['duration'] is num)
        ? Duration(seconds: (song['duration'] as num).toInt())
        : null;
    return ListTile(
      selected: isCurrent,
      leading: api == null
          ? null
          : Cover(url: api.coverUrl(((song['coverArt'] ?? song['albumId'] ?? song['id'])).toString(), size: 100), size: 44),
      title: Text('${song['title'] ?? '?'}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${song['artist'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dur != null) Text(fmtDuration(dur), style: Theme.of(context).textTheme.bodySmall),
          IconButton(
            icon: Icon(starred ? Icons.favorite : Icons.favorite_border,
                color: starred ? Colors.pinkAccent : null),
            onPressed: api == null ? null : () => player.toggleStar(song),
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, this.onTap});

  final Map<String, dynamic> album;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final api = context.read<PlayerController>().api!;
    final coverId = (album['coverArt'] ?? album['id']).toString();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Cover(url: api.coverUrl(coverId), size: double.infinity, radius: 12)),
          const SizedBox(height: 6),
          Text('${album['name'] ?? album['title'] ?? '?'}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${album['artist'] ?? ''}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.onPlayAll, this.onTitleTap, this.trailing});

  final String title;
  final VoidCallback? onPlayAll;
  final VoidCallback? onTitleTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          onTap: onTitleTap,
          child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 8),
        if (onPlayAll != null)
          FilledButton(
            style: FilledButton.styleFrom(
              shape: const CircleBorder(),
              padding: const EdgeInsets.all(8),
              minimumSize: const Size(32, 32),
            ),
            onPressed: onPlayAll,
            child: const Icon(Icons.play_arrow, size: 18),
          ),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

void showAddToPlaylist(BuildContext context, Map<String, dynamic> song) async {
  final player = context.read<PlayerController>();
  final api = player.api!;
  final playlists = await api.getPlaylists();
  if (!context.mounted) return;
  final picked = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Add to playlist'),
      children: [
        for (final p in playlists)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, p),
            child: Text('${p['name']} (${p['songCount'] ?? 0})'),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  await api.updatePlaylist(picked['id'] as String, songIdsToAdd: [song['id'] as String]);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added to ${picked['name']}')),
    );
  }
}

import 'package:material_symbols_icons/symbols.dart';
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
            child: const Icon(Symbols.album),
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
            icon: Icon(starred ? Symbols.favorite : Symbols.favorite_border,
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
            child: const Icon(Symbols.play_arrow, size: 18),
          ),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

void showAddToPlaylist(BuildContext context, Map<String, dynamic> song) async {  final player = context.read<PlayerController>();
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

enum SongSort { none, title, artist, album, duration }

class SongTable extends StatefulWidget {
  const SongTable({
    super.key,
    required this.songs,
    required this.onPlay,
    this.showNumbers = false,
    this.onRemove,
  });

  final List<Map<String, dynamic>> songs;
  final void Function(List<Map<String, dynamic>> visible, int start) onPlay;
  final bool showNumbers;
  final Future<void> Function(Map<String, dynamic> song)? onRemove;

  @override
  State<SongTable> createState() => _SongTableState();
}

class _SongTableState extends State<SongTable> {
  final filterCtl = TextEditingController();
  String filter = '';
  SongSort sort = SongSort.none;
  bool showCover = true;
  bool showDuration = true;
  bool showLiked = true;

  @override
  void dispose() {
    filterCtl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get visible {
    var list = widget.songs.where((s) {
      if (filter.isEmpty) return true;
      final hay = '${s['title'] ?? ''} ${s['artist'] ?? ''} ${s['album'] ?? ''}'.toLowerCase();
      return hay.contains(filter.toLowerCase());
    }).toList();
    int cmpTitle(Map<String, dynamic> a, Map<String, dynamic> b) =>
        '${a['title'] ?? ''}'.compareTo('${b['title'] ?? ''}');
    switch (sort) {
      case SongSort.title:
        list.sort(cmpTitle);
      case SongSort.artist:
        list.sort((a, b) => '${a['artist'] ?? ''}'.compareTo('${b['artist'] ?? ''}'));
      case SongSort.album:
        list.sort((a, b) => '${a['album'] ?? ''}'.compareTo('${b['album'] ?? ''}'));
      case SongSort.duration:
        list.sort((a, b) => ((a['duration'] ?? 0) as num).compareTo((b['duration'] ?? 0) as num));
      case SongSort.none:
        break;
    }
    return list;
  }

  Duration get total => visible.fold(
      Duration.zero,
      (d, s) => d + Duration(seconds: ((s['duration'] ?? 0) as num).toInt()));

  @override
  Widget build(BuildContext context) {
    final rows = visible;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: filterCtl,
                  decoration: InputDecoration(
                    hintText: 'Filter ${widget.songs.length} songs…',
                    prefixIcon: const Icon(Symbols.search),
                    suffixIcon: filter.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Symbols.close),
                            onPressed: () => setState(() {
                              filterCtl.clear();
                              filter = '';
                            }),
                          ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: (v) => setState(() => filter = v),
                ),
              ),
              PopupMenuButton<SongSort>(
                tooltip: 'Sort',
                icon: const Icon(Symbols.sort),
                initialValue: sort,
                onSelected: (v) => setState(() => sort = v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: SongSort.none, child: Text('Unsorted')),
                  PopupMenuItem(value: SongSort.title, child: Text('Title')),
                  PopupMenuItem(value: SongSort.artist, child: Text('Artist')),
                  PopupMenuItem(value: SongSort.album, child: Text('Album')),
                  PopupMenuItem(value: SongSort.duration, child: Text('Duration')),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'Columns',
                icon: const Icon(Symbols.view_column),
                onSelected: (v) => setState(() {
                  if (v == 'cover') showCover = !showCover;
                  if (v == 'duration') showDuration = !showDuration;
                  if (v == 'liked') showLiked = !showLiked;
                }),
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(value: 'cover', checked: showCover, child: const Text('Cover')),
                  CheckedPopupMenuItem(value: 'duration', checked: showDuration, child: const Text('Duration')),
                  CheckedPopupMenuItem(value: 'liked', checked: showLiked, child: const Text('Liked')),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${rows.length} track${rows.length == 1 ? '' : 's'} · ${fmtDuration(total)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final row = _SongTableRow(
                song: rows[i],
                number: widget.showNumbers ? i + 1 : null,
                showCover: showCover,
                showDuration: showDuration,
                showLiked: showLiked,
                onTap: () => widget.onPlay(rows, i),
              );
              if (widget.onRemove == null) return row;
              return Dismissible(
                key: ValueKey('${rows[i]['id']}_$i'),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: Colors.red,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 16),
                  child: const Icon(Symbols.delete, color: Colors.white),
                ),
                onDismissed: (_) => widget.onRemove!(rows[i]),
                child: row,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SongTableRow extends StatelessWidget {
  const _SongTableRow({
    required this.song,
    this.number,
    required this.showCover,
    required this.showDuration,
    required this.showLiked,
    this.onTap,
  });

  final Map<String, dynamic> song;
  final int? number;
  final bool showCover;
  final bool showDuration;
  final bool showLiked;
  final VoidCallback? onTap;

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
      leading: showCover && api != null
          ? Cover(
              url: api.coverUrl(
                  ((song['coverArt'] ?? song['albumId'] ?? song['id'])).toString(),
                  size: 100),
              size: 44)
          : (number != null
              ? Text('$number', style: Theme.of(context).textTheme.bodySmall)
              : null),
      title: Text('${song['title'] ?? '?'}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${song['artist'] ?? ''} · ${song['album'] ?? ''}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDuration && dur != null)
            Text(fmtDuration(dur), style: Theme.of(context).textTheme.bodySmall),
          if (showLiked)
            IconButton(
              tooltip: starred ? 'Unlike' : 'Like',
              icon: Icon(starred ? Symbols.favorite : Symbols.favorite_border,
                  color: starred ? Colors.pinkAccent : null),
              onPressed: api == null ? null : () => player.toggleStar(song),
            ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Symbols.more_vert),
            onSelected: (v) {
              if (v == 'add' && onTap != null) showAddToPlaylist(context, song);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'add', child: Text('Add to playlist')),
            ],
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

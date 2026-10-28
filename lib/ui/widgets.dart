import 'dart:ui';

import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../player/player_controller.dart';
import '../settings.dart';
import '../api/subsonic_api.dart';
import 'cinema.dart';
import 'song_menu.dart';

/// Tab-level future cache: survives remounts (tab navigation) so lists
/// don't refetch on every visit. Cleared on server switch.
class TabFutureCache {
  static final Map<String, dynamic> _c = {};

  static T get<T>(String key, T Function() build) {
    final existing = _c[key];
    if (existing != null) return existing as T;
    final v = build();
    _c[key] = v;
    if (v is Future) {
      v.catchError((_) => _c.remove(key));
    }
    return v;
  }

  static T refresh<T>(String key, T Function() build) {
    _c.remove(key);
    return get(key, build);
  }

  static void clear() => _c.clear();
}

String? randomCover(SubsonicApi? api, List<Map<String, dynamic>> songs,
    {int? seed}) {
  if (api == null || songs.isEmpty) return null;
  final pool =
      songs.where((s) => (s['coverArt'] ?? s['albumId']) != null).toList();
  final list = pool.isEmpty ? songs : pool;
  final pick = list[
      ((seed ?? DateTime.now().microsecondsSinceEpoch).abs()) % list.length];
  return api.coverUrl(
      ((pick['coverArt'] ?? pick['albumId'] ?? pick['id'])).toString(),
      size: 400);
}

void openCinema(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const CinemaPage()));
}

String fmtDuration(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  final h = d.inHours;
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String fmtBitrate(dynamic v) {
  if (v == null) return '';
  final kbps = (v as num).toInt();
  if (kbps <= 0) return '';
  return '$kbps kbps';
}

String formatOf(Map<String, dynamic> song) =>
    '${song['suffix'] ?? ''}'.toUpperCase();

String codecOf(Map<String, dynamic> song) {
  final ct = '${song['contentType'] ?? ''}';
  if (ct.contains('/')) return ct.split('/').last.toUpperCase();
  return formatOf(song);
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

class FormatBadge extends StatefulWidget {
  const FormatBadge({super.key, required this.song, this.animated = false});

  final Map<String, dynamic> song;
  final bool animated;

  static const _colors = {
    'flac': Color(0xFFD4A017),
    'm4a': Color(0xFFC39BD3),
    'mp3': Color(0xFF5DADE2),
    'wav': Color(0xFF66BB6A),
  };

  @override
  State<FormatBadge> createState() => _FormatBadgeState();
}

class _FormatBadgeState extends State<FormatBadge>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctl;

  @override
  void initState() {
    super.initState();
    if (widget.animated) {
      _ctl = AnimationController(
          vsync: this, duration: const Duration(milliseconds: 2800))
        ..repeat();
    }
  }

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = formatOf(widget.song);
    if (fmt.isEmpty) return const SizedBox.shrink();
    final store = context.watch<SettingsStore>();
    final pill = badgePill(context, widget.song);
    final ctl = _ctl;
    if (!widget.animated || ctl == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(' '),
          pill,
        ],
      );
    }
    if (!store.badgeShimmer) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(' '),
          pill,
        ],
      );
    }
    return ShimmerFormatBadge(song: widget.song);
  }
}

Widget badgePill(BuildContext context, Map<String, dynamic> song) {
  final fmt = formatOf(song);
  final color = FormatBadge._colors[fmt.toLowerCase()] ??
      Theme.of(context).colorScheme.outline;
  final solid = context.watch<SettingsStore>().badgeSolid;
  if (solid) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(fmt,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold, color: Colors.white)),
    );
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      border: Border.all(color: color.withValues(alpha: 0.7)),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(fmt,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(fontWeight: FontWeight.bold, color: color)),
  );
}

// ignore: unused_element
class _BadgeSheen extends CustomPainter {
  _BadgeSheen({required this.phase});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bandW = w * 0.45;
    final travel = w + bandW;
    final slant = h * 0.7;
    canvas.save();
    canvas.clipRRect(RRect.fromLTRBR(
        1, 1, w - 1, h - 1, const Radius.circular(3)));
    for (final x0 in [
      -bandW + phase * travel,
      -bandW + phase * travel - travel,
    ]) {
      final outer = Path()
        ..moveTo(x0 + slant, -2)
        ..lineTo(x0 + bandW + slant, -2)
        ..lineTo(x0 + bandW, h + 2)
        ..lineTo(x0, h + 2)
        ..close();
      canvas.drawPath(
          outer,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      final coreW = bandW * 0.35;
      final cx0 = x0 + (bandW - coreW) / 2;
      final core = Path()
        ..moveTo(cx0 + slant, -2)
        ..lineTo(cx0 + coreW + slant, -2)
        ..lineTo(cx0 + coreW, h + 2)
        ..lineTo(cx0, h + 2)
        ..close();
      canvas.drawPath(core,
          Paint()..color = Colors.white.withValues(alpha: 0.75));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BadgeSheen old) => old.phase != phase;
}

class ShimmerFormatBadge extends StatelessWidget {
  const ShimmerFormatBadge({super.key, required this.song});

  final Map<String, dynamic> song;

  @override
  Widget build(BuildContext context) {
    final fmt = formatOf(song);
    if (fmt.isEmpty) return const SizedBox.shrink();
    final color = FormatBadge._colors[fmt.toLowerCase()] ??
        Theme.of(context).colorScheme.outline;
    final solid = context.watch<SettingsStore>().badgeSolid;
    final labelStyle = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(fontWeight: FontWeight.bold, color: solid ? Colors.white : color);
    final label = solid
        ? Shimmer.fromColors(
            baseColor: Colors.white,
            highlightColor:
                Color.lerp(color, Colors.white, 0.55) ?? Colors.white,
            period: const Duration(milliseconds: 2800),
            child: Text(fmt, style: labelStyle),
          )
        : Text(fmt, style: labelStyle);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(' '),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: solid ? color.withValues(alpha: 0.85) : null,
            border: solid
                ? null
                : Border.all(color: color.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: solid
              ? label
              : Shimmer.fromColors(
                  baseColor: color,
                  highlightColor: Colors.white,
                  period: const Duration(milliseconds: 2800),
                  child: label,
                ),
        ),
      ],
    );
  }
}

class HoverCover extends StatefulWidget {
  const HoverCover({
    super.key,
    required this.url,
    required this.size,
    this.radius = 6,
    this.onPlay,
    this.onOpen,
  });

  final String url;
  final double size;
  final double radius;
  final VoidCallback? onPlay;
  final VoidCallback? onOpen;

  @override
  State<HoverCover> createState() => _HoverCoverState();
}

class _HoverCoverState extends State<HoverCover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Cover(url: widget.url, size: widget.size, radius: widget.radius),
            if (_hover)
              Container(
                width: widget.size == double.infinity ? null : widget.size,
                height: widget.size == double.infinity ? null : widget.size,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(widget.radius),
                ),
                child: IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Play',
                  icon: const Icon(Symbols.play_arrow, color: Colors.white),
                  onPressed: widget.onPlay,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SongRow extends StatelessWidget {
  const SongRow(
      {super.key, required this.song, this.onTap, this.number, this.onOpenAlbum});

  final Map<String, dynamic> song;
  final VoidCallback? onTap;
  final int? number;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final isCurrent = player.currentSong?['id'] == song['id'];
    final starred = song['starred'] != null;
    final dur = (song['duration'] is num)
        ? Duration(seconds: (song['duration'] as num).toInt())
        : null;
    return GestureDetector(
      onSecondaryTap: api == null
          ? null
          : () => showSongMenu(context,
              song: song, onOpenAlbum: onOpenAlbum),
      child: ListTile(
      hoverColor: Colors.white.withValues(alpha: 0.1),
      selected: isCurrent,
      leading: api == null
          ? null
          : HoverCover(
              url: api.coverUrl(
                  ((song['coverArt'] ?? song['albumId'] ?? song['id']))
                      .toString(),
                  size: 100),
              size: 44,
              onPlay: onTap,
              onOpen: () => openCinema(context),
            ),
      title: Row(
        children: [
          Expanded(
            child: Text('${song['title'] ?? '?'}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          FormatBadge(song: song),
        ],
      ),
      subtitle: Text('${song['artist'] ?? ''}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dur != null)
            Text(fmtDuration(dur),
                style: Theme.of(context).textTheme.bodySmall),
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            tooltip: starred ? 'Unlike' : 'Like',
            icon: Icon(starred ? Symbols.favorite : Symbols.favorite_border,
                color: starred ? Colors.pinkAccent : null,
                fill: starred ? 1.0 : 0.0),
            onPressed: api == null ? null : () => player.toggleStar(song),
          ),
        ],
      ),
      onTap: onTap,
      ),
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
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: Cover(
                  url: api.coverUrl(coverId),
                  size: double.infinity,
                  radius: 12)),
          const SizedBox(height: 6),
          Text('${album['name'] ?? album['title'] ?? '?'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${album['artist'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(
      {super.key,
      required this.title,
      this.onPlayAll,
      this.onTitleTap,
      this.trailing});

  final String title;
  final VoidCallback? onPlayAll;
  final VoidCallback? onTitleTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTitleTap,
          borderRadius: BorderRadius.circular(6),
          child: Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 8),
        if (onPlayAll != null)
          OrbPlayButton(playing: false, onTap: onPlayAll!, size: 32),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class OrbPlayButton extends StatefulWidget {
  const OrbPlayButton(
      {super.key, required this.playing, required this.onTap, this.size = 44});

  final bool playing;
  final VoidCallback onTap;
  final double size;

  @override
  State<OrbPlayButton> createState() => _OrbPlayButtonState();
}

class _OrbPlayButtonState extends State<OrbPlayButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconSize = widget.size * 0.55;
    return Tooltip(
      message: widget.playing ? 'Pause' : 'Play',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
          onTap: () {
            widget.onTap();
            FocusManager.instance.primaryFocus?.unfocus();
          },
          child: AnimatedScale(
            scale: _hover ? 1.1 : 1.0,
            duration: const Duration(milliseconds: 140),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _hover
                    ? Color.lerp(scheme.primary, Colors.white, 0.22)
                    : scheme.primary,
              ),
              child: Icon(
                widget.playing ? Symbols.pause : Symbols.play_arrow,
                color: Colors.white,
                size: iconSize,
                fill: 1.0,
              ),
            ),
          ),
        ),
      ),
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
  await api.updatePlaylist(picked['id'] as String,
      songIdsToAdd: [song['id'] as String]);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added to ${picked['name']}')),
    );
  }
}

// ---------- Song table v2 ----------

class SongColumn {
  const SongColumn(this.id, this.label, this.sortable);

  final String id;
  final String label;
  final bool sortable;
}

String fmtAdded(dynamic v) {
  if (v == null) return '';
  final s = '$v';
  if (s.length >= 10) return s.substring(0, 10);
  return s;
}

const songColumns = [
  SongColumn('index', '#', false),
  SongColumn('cover', 'Cover', false),
  SongColumn('title', 'Title', true),
  SongColumn('artist', 'Artist', true),
  SongColumn('album', 'Album', true),
  SongColumn('year', 'Year', true),
  SongColumn('genre', 'Genre', true),
  SongColumn('added', 'Added', true),
  SongColumn('format', 'Format', true),
  SongColumn('codec', 'Codec', false),
  SongColumn('bitrate', 'Bitrate', true),
  SongColumn('duration', 'Duration', true),
  SongColumn('liked', 'Fav', false),
  SongColumn('more', '⋯', false),
];

dynamic _cellKey(Map<String, dynamic> s, String col) => switch (col) {
      'title' => '${s['title'] ?? ''}',
      'artist' => '${s['artist'] ?? ''}',
      'album' => '${s['album'] ?? ''}',
      'year' => (s['year'] ?? 0) as Object,
      'genre' => '${s['genre'] ?? ''}',
      'added' => '${s['created'] ?? ''}',
      'format' => formatOf(s),
      'bitrate' => ((s['bitRate'] ?? 0) as num).toInt(),
      'duration' => ((s['duration'] ?? 0) as num).toInt(),
      _ => '',
    };

class SongTable extends StatefulWidget {
  const SongTable({
    super.key,
    required this.songs,
    required this.onPlay,
    this.showNumbers = false,
    this.onRemove,
    this.pagination,
    this.onOpenAlbum,
  });

  final List<Map<String, dynamic>> songs;
  final void Function(List<Map<String, dynamic>> visible, int start) onPlay;
  final bool showNumbers;
  final Future<void> Function(Map<String, dynamic> song)? onRemove;

  /// Overrides the global table pagination mode ('paged' | 'infinite').
  final String? pagination;

  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<SongTable> createState() => _SongTableState();
}

class _HoverRowBg extends StatefulWidget {
  const _HoverRowBg({required this.base, required this.bottomBorder, required this.child});

  final Color? base;
  final BorderSide? bottomBorder;
  final Widget child;

  @override
  State<_HoverRowBg> createState() => _HoverRowBgState();
}

class _HoverRowBgState extends State<_HoverRowBg> {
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
              : widget.base,
          border: widget.bottomBorder == null
              ? null
              : Border(bottom: widget.bottomBorder!),
        ),
        child: widget.child,
      ),
    );
  }
}

class _SongTableState extends State<SongTable> {
  final filterCtl = TextEditingController();
  final _hCtrl = ScrollController();
  String filter = '';
  int page = 0;

  @override
  void dispose() {
    filterCtl.dispose();
    _hCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get filtered {
    var list = widget.songs.where((s) {
      if (filter.isEmpty) return true;
      final hay =
          '${s['title'] ?? ''} ${s['artist'] ?? ''} ${s['album'] ?? ''} ${s['genre'] ?? ''}'
              .toLowerCase();
      return hay.contains(filter.toLowerCase());
    }).toList();
    final cfg = context.read<SettingsStore>().table;
    if (cfg.sortColumn != 'none') {
      list.sort((a, b) {
        final ka = _cellKey(a, cfg.sortColumn);
        final kb = _cellKey(b, cfg.sortColumn);
        final c =
            ka is num && kb is num ? ka.compareTo(kb) : '$ka'.compareTo('$kb');
        return cfg.sortAsc ? c : -c;
      });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.watch<SettingsStore>().table;
    final rows = filtered;
    final pageSize = cfg.pageSize;
    final pageCount = rows.isEmpty ? 1 : ((rows.length - 1) ~/ pageSize) + 1;
    final cur = page.clamp(0, pageCount - 1);
    final paged = widget.pagination ?? cfg.pagination;
    final visible = paged == 'paged'
        ? rows.sublist(
            cur * pageSize, (cur * pageSize + pageSize).clamp(0, rows.length))
        : rows;
    final density = switch (cfg.density) {
      'compact' => 36.0,
      'large' => 64.0,
      _ => 48.0,
    };
    final vPad = switch (cfg.density) {
      'compact' => 0.0,
      'large' => 6.0,
      _ => 2.0,
    };
    final titleSize = switch (cfg.density) {
      'compact' => 13.0,
      'large' => 16.0,
      _ => 14.0,
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Flexible(
                flex: 3,
                fit: FlexFit.tight,
                child: TextField(
                  controller: filterCtl,
                  decoration: InputDecoration(
                    hintText: 'Filter ${widget.songs.length} songs…',
                    prefixIcon: const Icon(Symbols.search),
                    suffixIcon: filter.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Symbols.close),
                            onPressed: () => setState(() {
                              filterCtl.clear();
                              filter = '';
                              page = 0;
                            }),
                          ),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: (v) => setState(() {
                    filter = v;
                    page = 0;
                  }),
                ),
              ),
              const Spacer(flex: 7),
              IconButton(
                mouseCursor: SystemMouseCursors.click,
                tooltip: 'Configure table',
                icon: const Icon(Symbols.tune),
                onPressed: () async {
                  await showDialog(
                    context: context,
                    builder: (_) => const TableConfigureDialog(),
                  );
                  if (mounted) setState(() => page = 0);
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: cfg.display == 'grid'
              ? _gridBody(context, cfg, visible, density)
              : LayoutBuilder(builder: (ctx, cons) {
                  final dataCols =
                      cfg.columns.where((c) => c != 'more').toList();
                  final hasMore = cfg.columns.contains('more');
                  final resolved = _resolvedWidths(
                      cfg, dataCols, cons.maxWidth, visible, titleSize);
                  var total = 0.0;
                  for (var i = 0; i < dataCols.length; i++) {
                    total += resolved[dataCols[i]]!;
                    if (i < dataCols.length - 1) total += 8;
                  }
                  final width = total < cons.maxWidth ? cons.maxWidth : total;
                  return Column(
                    children: [
                      if (cfg.showHeader)
                        Container(
                          decoration: cfg.columnBorders
                              ? BoxDecoration(
                                  border: Border(
                                      bottom: BorderSide(
                                          color:
                                              Theme.of(context).dividerColor)))
                              : null,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  controller: _hCtrl,
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: width,
                                    child: _headerCells(
                                        context, cfg, dataCols, resolved),
                                  ),
                                ),
                              ),
                              if (hasMore)
                                SizedBox(
                                  width: _widthFor(cfg, 'more'),
                                  child: _headerCell(context, cfg, 'more'),
                                ),
                            ],
                          ),
                        ),
                      Expanded(
                          child: _tableList(context, cfg, rows, visible,
                              density, vPad, titleSize, dataCols, hasMore, resolved)),
                    ],
                  );
                }),
        ),
        if (paged == 'paged' && pageCount > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Previous page',
                  icon: const Icon(Symbols.chevron_left),
                  onPressed:
                      cur > 0 ? () => setState(() => page = cur - 1) : null,
                ),
                Text('Page ${cur + 1} of $pageCount'),
                IconButton(
                  mouseCursor: SystemMouseCursors.click,
                  tooltip: 'Next page',
                  icon: const Icon(Symbols.chevron_right),
                  onPressed: cur < pageCount - 1
                      ? () => setState(() => page = cur + 1)
                      : null,
                ),
              ],
            ),
          ),
      ],
    );
  }

  static const _flexWeights = {'title': 3.0, 'artist': 2.0, 'album': 2.0};
  static const _fitLabels = {
    'title': 'Title',
    'artist': 'Artist',
    'album': 'Album',
    'genre': 'Genre',
  };

  static String _cellText(Map<String, dynamic> s, String id) {
    return switch (id) {
      'title' => '${s['title'] ?? ''}',
      'artist' => '${s['artist'] ?? ''}',
      'album' => '${s['album'] ?? ''}',
      'genre' => '${s['genre'] ?? ''}',
      _ => '',
    };
  }

  static double _textWidth(String text, TextStyle style) {
    final tp = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1)
      ..layout();
    return tp.width;
  }

  Map<String, double> _resolvedWidths(TableConfig cfg, List<String> cols,
      double maxWidth, List<Map<String, dynamic>> rows, double titleSize) {
    final base = <String, double>{for (final id in cols) id: _widthFor(cfg, id)};
    if (cfg.autoFit) {
      for (final id in cols) {
        if (!_fitLabels.containsKey(id)) continue;
        if (cfg.manualWidths.contains(id)) continue;
        final headerStyle =
            const TextStyle(fontSize: 13, fontWeight: FontWeight.bold);
        var w = _textWidth(_fitLabels[id]!, headerStyle);
        final cellStyle = TextStyle(fontSize: id == 'title' ? titleSize : 14);
        for (final s in rows) {
          final cw = _textWidth(_cellText(s, id), cellStyle);
          if (cw > w) w = cw;
        }
        if (id == 'title') w += 76;
        base[id] = (w + 20).clamp(48.0, 480.0);
      }
    }
    var total = 0.0;
    for (var i = 0; i < cols.length; i++) {
      total += base[cols[i]]!;
      if (i < cols.length - 1) total += 8;
    }
    if (total >= maxWidth) return base;
    final flexIds = cols.where((id) => _flexWeights.containsKey(id)).toList();
    if (flexIds.isEmpty) return base;
    final totalW = flexIds.fold(0.0, (d, id) => d + _flexWeights[id]!);
    final extra = maxWidth - total;
    for (final id in flexIds) {
      base[id] = base[id]! + extra * (_flexWeights[id]! / totalW);
    }
    return base;
  }

  double _widthFor(TableConfig cfg, String id) => ((cfg.widths[id] ??
          const {
            'index': 36.0,
            'cover': 48.0,
            'title': 220.0,
            'artist': 160.0,
            'album': 180.0,
            'year': 52.0,
            'genre': 120.0,
            'added': 96.0,
            'format': 64.0,
            'codec': 70.0,
            'bitrate': 76.0,
            'duration': 52.0,
            'liked': 48.0,
            'more': 48.0,
          }[id] ??
          48.0))
      .clamp(28.0, 600.0)
      .toDouble();

  Widget _wrapCell(TableConfig cfg, String id, Widget content,
      {Map<String, double>? widths}) {
    final w = widths != null && widths.containsKey(id)
        ? widths[id]!
        : _widthFor(cfg, id);
    return SizedBox(width: w, child: content);
  }

  void _moveColumn(TableConfig cfg, String from, String to) {
    final cols = cfg.columns;
    final fromIdx = cols.indexOf(from);
    final toIdx = cols.indexOf(to);
    if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) return;
    final v = cols.removeAt(fromIdx);
    cols.insert(toIdx, v);
    context.read<SettingsStore>().saveTable();
  }

  Widget _resizeHandle(TableConfig cfg, String id, double current) {
    return Positioned(
      right: 0,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        onHorizontalDragUpdate: (d) {
          final base = cfg.manualWidths.contains(id) ? _widthFor(cfg, id) : current;
          cfg.widths[id] = base + d.delta.dx;
          if (!cfg.manualWidths.contains(id)) cfg.manualWidths.add(id);
          context.read<SettingsStore>().saveTable();
          setState(() {});
        },
        onHorizontalDragEnd: (_) =>
            context.read<SettingsStore>().saveTable(),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: Container(
            width: 9,
            alignment: Alignment.centerRight,
            child: Container(
              width: 1,
              height: 18,
              color: Theme.of(context).dividerColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerCells(BuildContext context, TableConfig cfg,
      List<String> cols, Map<String, double> widths) {
    Widget label(String id, String text) {
      final col = songColumns.firstWhere((c) => c.id == id);
      final active = cfg.sortColumn == id;
      final inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(text,
                style: Theme.of(context).textTheme.labelSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          if (active)
            Icon(cfg.sortAsc ? Symbols.arrow_upward : Symbols.arrow_downward,
                size: 14),
        ],
      );
      if (!col.sortable) return inner;
      return InkWell(
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(4),
        onTap: () {
          final store = context.read<SettingsStore>();
          if (store.table.sortColumn == id) {
            store.table.sortAsc = !store.table.sortAsc;
          } else {
            store.table.sortColumn = id;
            store.table.sortAsc = true;
          }
          store.saveTable();
        },
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6), child: inner),
      );
    }

    Widget headerCell(String id) {
      final def = songColumns.firstWhere((c) => c.id == id);
      final w = widths[id] ?? _widthFor(cfg, id);
      final headerLabel = id == 'liked'
          ? Center(child: label(id, def.label))
          : label(id, def.label);
      if (id == 'index' || id == 'cover' || id == 'more' || id == 'liked') {
        return Stack(
          children: [
            SizedBox(width: w, child: headerLabel),
            _resizeHandle(cfg, id, w),
          ],
        );
      }
      final drag = Draggable<String>(
        data: id,
        feedback: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(def.label),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: headerLabel),
        child: headerLabel,
      );
      final target = DragTarget<String>(
        onAcceptWithDetails: (d) {
          _moveColumn(cfg, d.data, id);
          context.read<SettingsStore>().saveTable();
          setState(() {});
        },
        builder: (ctx, _, __) => drag,
      );
      return Stack(
        children: [
          SizedBox(width: w, child: target),
          _resizeHandle(cfg, id, widths[id] ?? _widthFor(cfg, id)),
        ],
      );
    }

    return Row(
      children: [
        for (var i = 0; i < cols.length; i++) ...[
          headerCell(cols[i]),
          if (i < cols.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _headerCell(BuildContext context, TableConfig cfg, String id) {
    return _headerCells(context, cfg, [id], {id: _widthFor(cfg, id)});
  }

  Widget _tableList(
      BuildContext context,
      TableConfig cfg,
      List<Map<String, dynamic>> rows,
      List<Map<String, dynamic>> visible,
      double density,
      double vPad,
      double titleSize,
      List<String> dataCols,
      bool hasMore,
      Map<String, double> widths) {
    final cols = dataCols;
    String? lastAlbum;
    return Container(
      decoration: cfg.columnBorders
          ? BoxDecoration(
              border: Border(
                  left: BorderSide(color: Theme.of(context).dividerColor)))
          : null,
      child: ListView.builder(
        itemCount: visible.length,
        itemBuilder: (_, vi) {
          final s = visible[vi];
          final gi = rows.indexOf(s);
          Widget? groupHeader;
          if (cfg.groupByAlbum) {
            final album = '${s['album'] ?? 'Unknown album'}';
            if (album != lastAlbum) {
              lastAlbum = album;
              groupHeader = Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                alignment: Alignment.centerLeft,
                child: Text(album,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              );
            }
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (groupHeader != null) groupHeader,
              _dataRow(
                  context, cfg, s, gi, visible, density, vPad, titleSize, cols, hasMore, widths),
            ],
          );
        },
      ),
    );
  }

  Widget _dataRow(
      BuildContext context,
      TableConfig cfg,
      Map<String, dynamic> s,
      int gi,
      List<Map<String, dynamic>> visible,
      double density,
      double vPad,
      double titleSize,
      List<String> cols,
      bool hasMore,
      Map<String, double> widths) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    final isCurrent = player.currentSong?['id'] == s['id'];
    final starred = s['starred'] != null;
    final dur = (s['duration'] is num)
        ? Duration(seconds: (s['duration'] as num).toInt())
        : null;
    final coverSize =
        cfg.thumb == 'tiny' ? 28.0 : (density - 8).clamp(28.0, 64.0);

    Widget content(String id) {
      switch (id) {
        case 'index':
          return Text(widget.showNumbers ? '${gi + 1}' : '•',
              style: Theme.of(context).textTheme.bodySmall);
        case 'cover':
          if (api == null) return const SizedBox.shrink();
          return HoverCover(
            url: api.coverUrl(
                ((s['coverArt'] ?? s['albumId'] ?? s['id'])).toString(),
                size: 100),
            size: coverSize,
            onPlay: () => widget.onPlay(visible, visible.indexOf(s)),
            onOpen: () => openCinema(context),
          );
        case 'title':
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text('${s['title'] ?? '?'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: titleSize,
                        fontWeight: FontWeight.w600)),
              ),
              FormatBadge(song: s),
            ],
          );
        case 'artist':
          return Text('${s['artist'] ?? ''}',
              maxLines: 1, overflow: TextOverflow.ellipsis);
        case 'album':
          return Text('${s['album'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall);
        case 'year':
          return Text('${s['year'] ?? ''}',
              style: Theme.of(context).textTheme.bodySmall);
        case 'genre':
          return Text('${s['genre'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall);
        case 'added':
          return Text(fmtAdded(s['created']),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall);
        case 'format':
          return FormatBadge(song: s);
        case 'codec':
          return Text(codecOf(s), style: Theme.of(context).textTheme.bodySmall);
        case 'bitrate':
          return Text(fmtBitrate(s['bitRate']),
              style: Theme.of(context).textTheme.bodySmall);
        case 'duration':
          return Text(dur != null ? fmtDuration(dur) : '',
              style: Theme.of(context).textTheme.bodySmall);
        case 'liked':
          return IconButton(
            mouseCursor: SystemMouseCursors.click,
            tooltip: starred ? 'Unlike' : 'Like',
            icon: Icon(starred ? Symbols.favorite : Symbols.favorite_border,
                color: starred ? Colors.pinkAccent : null,
                fill: starred ? 1.0 : 0.0),
            onPressed: api == null ? null : () => player.toggleStar(s),
          );
        case 'more':
          return IconButton(
            mouseCursor: SystemMouseCursors.click,
            tooltip: 'More options',
            icon: const Icon(Symbols.more_vert, size: 20),
            onPressed: api == null
                ? null
                : () => showSongMenu(context,
                    song: s, onOpenAlbum: widget.onOpenAlbum),
          );
        default:
          return const SizedBox.shrink();
      }
    }

    final row = GestureDetector(
      onSecondaryTap: api == null
          ? null
          : () => showSongMenu(context,
              song: s, onOpenAlbum: widget.onOpenAlbum),
      child: InkWell(
      mouseCursor: SystemMouseCursors.click,
      hoverColor: Colors.transparent,
      onTap: () => widget.onPlay(visible, visible.indexOf(s)),
      child: _HoverRowBg(
        base: cfg.alternateRows && gi.isOdd
            ? Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.35)
            : (isCurrent
                ? Theme.of(context)
                    .colorScheme
                    .primaryContainer
                    .withValues(alpha: 0.35)
                : null),
        bottomBorder: cfg.rowBorders
            ? BorderSide(
                color:
                    Theme.of(context).dividerColor.withValues(alpha: 0.4))
            : null,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: vPad),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _hCtrl,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < cols.length; i++) ...[
                        _wrapCell(cfg, cols[i], content(cols[i]),
                            widths: widths),
                        if (i < cols.length - 1) const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
              if (hasMore)
                SizedBox(
                  width: _widthFor(cfg, 'more'),
                  child: Center(child: content('more')),
                ),
            ],
          ),
        ),
      ),
      ),
    );
    if (widget.onRemove == null) return row;
    return Dismissible(
      key: ValueKey('${s['id']}_$gi'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Symbols.delete, color: Colors.white),
      ),
      onDismissed: (_) => widget.onRemove!(s),
      child: row,
    );
  }

  Widget _gridBody(BuildContext context, TableConfig cfg,
      List<Map<String, dynamic>> visible, double density) {
    final player = context.watch<PlayerController>();
    final api = player.api;
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cfg.thumb == 'tiny' ? 110 : 180,
          childAspectRatio: 0.8,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12),
      itemCount: visible.length,
      itemBuilder: (_, i) {
        final s = visible[i];
        final coverId = ((s['coverArt'] ?? s['albumId'] ?? s['id'])).toString();
        return GestureDetector(
          onSecondaryTap: api == null
              ? null
              : () => showSongMenu(context,
                  song: s, onOpenAlbum: widget.onOpenAlbum),
          child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(12),
          hoverColor:
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.28),
          onTap: () => widget.onPlay(visible, i),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: api == null
                    ? const SizedBox.shrink()
                    : InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => openCinema(context),
                        child: Cover(
                            url: api.coverUrl(coverId),
                            size: double.infinity,
                            radius: 12),
                      ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text('${s['title'] ?? '?'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  FormatBadge(song: s),
                ],
              ),
              Text('${s['artist'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          ),
        );
      },
    );
  }
}

// ---------- Configure dialog ----------

class TableConfigureDialog extends StatefulWidget {
  const TableConfigureDialog({super.key});

  @override
  State<TableConfigureDialog> createState() => _TableConfigureDialogState();
}

class _TableConfigureDialogState extends State<TableConfigureDialog> {
  late TableConfig draft;

  @override
  void initState() {
    super.initState();
    final t = context.read<SettingsStore>().table;
    draft = TableConfig.fromJson(t.toJson());
  }

  void _touch([void Function()? mut]) {
    if (mut != null) mut();
    final store = context.read<SettingsStore>();
    store.table = TableConfig.fromJson(draft.toJson());
    store.saveTable();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<SettingsStore>();
    final glass = store.glass;
    final blur = store.glassBlur;
    final opacity = store.glassOpacity;
    Widget toggleRow(String label, bool value, void Function(bool) set) => Row(
          children: [
            Expanded(child: Text(label)),
            Switch(
                mouseCursor: SystemMouseCursors.click,
                value: value,
                onChanged: (v) {
                  set(v);
                  _touch();
                }),
          ],
        );
    final dialog = AlertDialog(
      backgroundColor: glass
          ? Theme.of(context).colorScheme.surface.withValues(alpha: opacity)
          : null,
      title: Row(
        children: [
          const Expanded(child: Text('Configure')),
          IconButton(
            mouseCursor: SystemMouseCursors.click,
            tooltip: 'Close',
            icon: const Icon(Symbols.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(right: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _rowLabel('Display type'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'table',
                      icon: Icon(Symbols.table_view),
                      label: Text('Table')),
                  ButtonSegment(
                      value: 'grid',
                      icon: Icon(Symbols.grid_view),
                      label: Text('Grid')),
                ],
                selected: {draft.display},
                onSelectionChanged: (v) =>
                    _touch(() => draft.display = v.first),
              ),
              const SizedBox(height: 8),
              _rowLabel('Pagination'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'infinite', label: Text('Infinite')),
                  ButtonSegment(value: 'paged', label: Text('Paginated')),
                ],
                selected: {draft.pagination},
                onSelectionChanged: (v) =>
                    _touch(() => draft.pagination = v.first),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Items per page'),
                  const SizedBox(width: 8),
                  Chip(label: Text('${draft.pageSize}')),
                  Expanded(
                    child: Slider(
                      mouseCursor: SystemMouseCursors.click,
                      min: 10,
                      max: 200,
                      divisions: 19,
                      value: draft.pageSize.toDouble(),
                      onChanged: (v) =>
                          _touch(() => draft.pageSize = v.toInt()),
                    ),
                  ),
                ],
              ),
              _rowLabel('Size'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'compact', label: Text('Compact')),
                  ButtonSegment(value: 'default', label: Text('Default')),
                  ButtonSegment(value: 'large', label: Text('Large')),
                ],
                selected: {draft.density},
                onSelectionChanged: (v) =>
                    _touch(() => draft.density = v.first),
              ),
              const SizedBox(height: 8),
              _rowLabel('Thumbnails'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'big',
                      icon: Icon(Symbols.photo_size_select_large),
                      label: Text('Big')),
                  ButtonSegment(
                      value: 'tiny',
                      icon: Icon(Symbols.photo_size_select_small),
                      label: Text('Tiny')),
                ],
                selected: {draft.thumb},
                onSelectionChanged: (v) => _touch(() => draft.thumb = v.first),
              ),
              const SizedBox(height: 8),
              toggleRow(
                  'Show header', draft.showHeader, (v) => draft.showHeader = v),
              toggleRow('Row hover highlight', draft.hoverHighlight,
                  (v) => draft.hoverHighlight = v),
              toggleRow('Alternate row colors', draft.alternateRows,
                  (v) => draft.alternateRows = v),
              toggleRow(
                  'Row borders', draft.rowBorders, (v) => draft.rowBorders = v),
              toggleRow('Column borders', draft.columnBorders,
                  (v) => draft.columnBorders = v),
              toggleRow('Auto fit columns', draft.autoFit, (v) {
                draft.autoFit = v;
                if (v) draft.manualWidths.clear();
              }),
              Row(
                children: [
                  const Expanded(
                      child: Text('Album Group configuration',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  FilledButton(
                    onPressed: () async {
                      var group = draft.groupByAlbum;
                      await showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Album groups'),
                          content: StatefulBuilder(
                            builder: (ctx, setLocal) => SwitchListTile(
                              title: const Text('Group rows by album'),
                              value: group,
                              onChanged: (v) => setLocal(() => group = v),
                            ),
                          ),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Done')),
                          ],
                        ),
                      );
                      _touch(() => draft.groupByAlbum = group);
                    },
                    child: const Text('Edit'),
                  ),
                ],
              ),
              const Divider(),
              Row(
                children: [
                  const Text('Table columns',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  SizedBox(
                    width: 160,
                    child: TextField(
                      decoration: const InputDecoration(
                          hintText: 'Search',
                          isDense: true,
                          contentPadding: EdgeInsets.all(8)),
                      onChanged: (_) {},
                    ),
                  ),
                ],
              ),
              for (var i = 0; i < draft.columns.length; i++)
                Builder(builder: (_) {
                  final id = draft.columns[i];
                  final def = songColumns.firstWhere((c) => c.id == id,
                      orElse: () => SongColumn(id, id, false));
                  final locked = id == 'index' || id == 'cover';
                  return Row(
                    children: [
                      Icon(locked ? Symbols.lock : Symbols.drag_handle,
                          size: 18),
                      Checkbox(
                        value: true,
                        onChanged: locked
                            ? null
                            : (_) {
                                if (draft.columns.length > 1) {
                                  _touch(() => draft.columns.removeAt(i));
                                }
                              },
                      ),
                      Expanded(child: Text(def.label)),
                      IconButton(
                        mouseCursor: SystemMouseCursors.click,
                        tooltip: 'Move up',
                        icon: const Icon(Symbols.arrow_upward, size: 18),
                        onPressed: (i > 0 && !locked)
                            ? () => _touch(() {
                                  final v = draft.columns.removeAt(i);
                                  draft.columns.insert(i - 1, v);
                                })
                            : null,
                      ),
                      IconButton(
                        mouseCursor: SystemMouseCursors.click,
                        tooltip: 'Move down',
                        icon: const Icon(Symbols.arrow_downward, size: 18),
                        onPressed: (i < draft.columns.length - 1 && !locked)
                            ? () => _touch(() {
                                  final v = draft.columns.removeAt(i);
                                  draft.columns.insert(i + 1, v);
                                })
                            : null,
                      ),
                    ],
                  );
                }),
              const Divider(),
              const Text('Hidden columns',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in songColumns
                      .where((c) => !draft.columns.contains(c.id)))
                    ActionChip(
                      label: Text(c.label),
                      onPressed: () => _touch(() => draft.columns.add(c.id)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    );
    if (!glass) return dialog;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      child: dialog,
    );
  }

  Widget _rowLabel(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

// ---------- Collection banner ----------

class CollectionBanner extends StatefulWidget {
  const CollectionBanner({
    super.key,
    required this.title,
    required this.stats,
    this.coverUrl,
    this.onPlayAll,
    this.onShuffleAll,
    this.onDownloadAll,
  });

  final String title;
  final String stats;
  final String? coverUrl;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffleAll;
  final VoidCallback? onDownloadAll;

  @override
  State<CollectionBanner> createState() => _CollectionBannerState();
}

class _CollectionBannerState extends State<CollectionBanner> {
  Future<PaletteGenerator>? _pal;
  String? _palUrl;

  @override
  Widget build(BuildContext context) {
    if (widget.coverUrl != _palUrl) {
      _palUrl = widget.coverUrl;
      _pal = _palUrl == null
          ? null
          : PaletteGenerator.fromImageProvider(NetworkImage(_palUrl!));
    }
    final surface = Theme.of(context).colorScheme.surface;
    return FutureBuilder<PaletteGenerator>(
      future: _pal,
      builder: (context, snap) {
        final seed = snap.data?.dominantColor?.color ??
            Theme.of(context).colorScheme.primary;
        return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            seed.withValues(alpha: 0.45),
            seed.withValues(alpha: 0.08),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 56,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      surface.withValues(alpha: 0.0),
                      surface,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                if (widget.coverUrl != null)
                  Cover(url: widget.coverUrl!, size: 120, radius: 12)
                else
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surface
                          .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Symbols.library_music, size: 60),
                  ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title,
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(widget.stats,
                          style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          IconButton.filled(
                            mouseCursor: SystemMouseCursors.click,
                            tooltip: 'Play all',
                            onPressed: widget.onPlayAll,
                            icon: const Icon(Symbols.play_arrow),
                          ),
                          if (widget.onShuffleAll != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              mouseCursor: SystemMouseCursors.click,
                              tooltip: 'Shuffle all',
                              onPressed: widget.onShuffleAll,
                              icon: const Icon(Symbols.shuffle),
                            ),
                          ],
                          if (widget.onDownloadAll != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              mouseCursor: SystemMouseCursors.click,
                              tooltip: 'Download all',
                              onPressed: widget.onDownloadAll,
                              icon: const Icon(Symbols.download),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
        );
      },
    );
  }
}

// ---------- Shared song collection skeleton ----------

class SongCollectionView extends StatelessWidget {
  const SongCollectionView({
    super.key,
    required this.title,
    required this.stats,
    required this.songs,
    required this.onPlay,
    this.coverUrl,
    this.onPlayAll,
    this.onShuffleAll,
    this.onDownloadAll,
    this.showNumbers = false,
    this.pagination,
    this.onRemove,
    this.middle,
    this.onOpenAlbum,
  });

  final String title;
  final String stats;
  final List<Map<String, dynamic>> songs;
  final void Function(List<Map<String, dynamic>> visible, int start) onPlay;
  final String? coverUrl;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffleAll;
  final VoidCallback? onDownloadAll;
  final bool showNumbers;
  final String? pagination;
  final Future<void> Function(Map<String, dynamic> song)? onRemove;
  final Widget? middle;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        CollectionBanner(
          title: title,
          stats: stats,
          coverUrl: coverUrl,
          onPlayAll: onPlayAll,
          onShuffleAll: onShuffleAll ??
              (songs.isEmpty
                  ? null
                  : () {
                      final order = [...songs]..shuffle();
                      onPlay(order, 0);
                    }),
          onDownloadAll: onDownloadAll,
        ),
        if (middle != null) middle!,
        Expanded(
          child: SongTable(
            songs: songs,
            showNumbers: showNumbers,
            pagination: pagination,
            onRemove: onRemove,
            onPlay: onPlay,
            onOpenAlbum: onOpenAlbum,
          ),
        ),
      ],
    );
  }
}

// ---------- Progress painters ----------

class ProgressWave extends StatelessWidget {
  const ProgressWave({super.key, required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WavePainter(progress: progress.clamp(0.0, 1.0), color: color),
      size: const Size(double.infinity, 28),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final midY = size.height / 2;
    Path full = Path();
    for (var x = 0.0; x <= size.width; x += 2) {
      final y = midY +
          (size.height / 2 - 2) *
              0.7 *
              (0.6 * _sin(x * 0.05) + 0.4 * _sin(x * 0.13));
      if (x == 0) {
        full.moveTo(x, y);
      } else {
        full.lineTo(x, y);
      }
    }
    canvas.drawPath(full, bg);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
    canvas.drawPath(full, fg);
    canvas.restore();
  }

  double _sin(double x) {
    final y = x % (2 * 3.14159265);
    final y2 = y * y;
    return y - y2 * y / 6 + y2 * y2 * y / 120;
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) =>
      old.progress != progress || old.color != color;
}

class ProgressWaveform extends StatelessWidget {
  const ProgressWaveform(
      {super.key,
      required this.progress,
      required this.color,
      required this.seed});

  final double progress;
  final Color color;
  final String seed;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WaveformPainter(
          progress: progress.clamp(0.0, 1.0),
          color: color,
          seed: seed.hashCode),
      size: const Size(double.infinity, 28),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(
      {required this.progress, required this.color, required this.seed});

  final double progress;
  final Color color;
  final int seed;

  double _pseudo(int i) {
    var x = (seed ^ (i * 2654435761)) & 0x7fffffff;
    x = (x * 1103515245 + 12345) & 0x7fffffff;
    return (x % 1000) / 1000;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 48;
    final gap = 2.0;
    final bw = (size.width - gap * (bars - 1)) / bars;
    for (var i = 0; i < bars; i++) {
      final h = 4 + _pseudo(i) * (size.height - 4);
      final x = i * (bw + gap);
      final played = (i + 0.5) / bars <= progress;
      canvas.drawRRect(
        RRect.fromLTRBR(x, (size.height - h) / 2, x + bw, (size.height + h) / 2,
            const Radius.circular(1.5)),
        Paint()..color = played ? color : color.withValues(alpha: 0.25),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.progress != progress || old.color != color || old.seed != seed;
}

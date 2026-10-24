import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../player/player_controller.dart';
import '../offline.dart';
import 'widgets.dart';
import 'album_page.dart';

Future<void> showSongMenu(BuildContext context,
    {required Map<String, dynamic> song,
    void Function(Map<String, dynamic> album)? onOpenAlbum}) {
  return showDialog(
    context: context,
    builder: (ctx) => _SongMenuDialog(song: song, onOpenAlbum: onOpenAlbum),
  );
}

class _SongMenuDialog extends StatefulWidget {
  const _SongMenuDialog({required this.song, this.onOpenAlbum});

  final Map<String, dynamic> song;
  final void Function(Map<String, dynamic> album)? onOpenAlbum;

  @override
  State<_SongMenuDialog> createState() => _SongMenuDialogState();
}

class _SongMenuDialogState extends State<_SongMenuDialog> {
  int _sel = -1;
  bool _armed = false;
  Timer? _closeTimer;
  Timer? _hoverTimer;
  int _hoverRow = -1;
  Offset? _hoverPos;
  int _hoverMoves = 0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _armed = true);
    });
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _hoverTimer?.cancel();
    super.dispose();
  }

  void _cancelClose() {
    _closeTimer?.cancel();
    _closeTimer = null;
  }

  void _scheduleClose() {
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _sel = -1);
    });
  }

  Map<String, dynamic> get song => widget.song;

  @override
  Widget build(BuildContext context) {
    context.watch<PlayerController>();
    final starred = song['starred'] != null;
    final opts = [
      _Opt(Symbols.play_arrow, 'Play', true),
      _Opt(Symbols.radio, 'Album radio', false),
      _Opt(Symbols.playlist_add, 'Add to Playlist', true),
      _Opt(starred ? Symbols.favorite : Symbols.favorite_border,
          starred ? 'Unfavorite' : 'Favorite', false),
      _Opt(Symbols.star, 'Set rating', true),
      _Opt(Symbols.download, 'Download', false),
      _Opt(Symbols.share, 'Share item', false),
      _Opt(Symbols.arrow_outward, 'Go to', true),
      _Opt(Symbols.edit, 'Edit Metadata', false),
      _Opt(Symbols.info, 'Get info', false),
    ];
    return Dialog(
      child: SizedBox(
        width: 620,
        height: 440,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 250,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: opts.length,
                itemBuilder: (_, i) {
                  final o = opts[i];
                  return MouseRegion(
                    onHover: (e) {
                      if (!_armed) return;
                      _cancelClose();
                      if (!o.sub) {
                        _hoverTimer?.cancel();
                        _hoverRow = -1;
                        _hoverMoves = 0;
                        return;
                      }
                      if (_hoverRow != i) {
                        _hoverRow = i;
                        _hoverPos = e.position;
                        _hoverMoves = 0;
                        _hoverTimer?.cancel();
                        _hoverTimer = Timer(
                            const Duration(milliseconds: 150), () {
                          if (mounted &&
                              _armed &&
                              _hoverRow == i &&
                              _hoverMoves >= 2 &&
                              _sel != i) {
                            setState(() => _sel = i);
                          }
                        });
                      } else if (e.position != _hoverPos) {
                        _hoverPos = e.position;
                        _hoverMoves++;
                      }
                    },
                    onExit: (_) {
                      _hoverTimer?.cancel();
                      if (_hoverRow == i) {
                        _hoverRow = -1;
                        _hoverMoves = 0;
                      }
                      if (o.sub) _scheduleClose();
                    },
                    child: ListTile(
                    mouseCursor: SystemMouseCursors.click,
                    dense: true,
                    selected: _sel == i,
                    leading: Icon(o.icon,
                        size: 20,
                        fill: o.label == 'Favorite' ||
                                o.label == 'Unfavorite'
                            ? 1.0
                            : 0.0,
                        color: o.label == 'Favorite' ||
                                o.label == 'Unfavorite'
                            ? Colors.pinkAccent
                            : null),
                    title: Text(o.label),
                    trailing: o.sub
                        ? const Icon(Symbols.chevron_right, size: 18)
                        : null,
                    onTap: () {
                      if (o.sub) {
                        setState(() => _sel = i);
                      } else {
                        _run(opts[i].label);
                      }
                    },
                    ),
                  );
                },
              ),
            ),
            if (_sel >= 0) ...[
              const VerticalDivider(width: 1),
              Expanded(
                child: MouseRegion(
                  onEnter: (_) => _cancelClose(),
                  onExit: (_) => setState(() => _sel = -1),
                  child: _submenu(context, opts[_sel].label),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _submenu(BuildContext context, String label) {
    switch (label) {
      case 'Play':
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            _sub(Symbols.play_arrow, 'Play',
                () => _act((p) => p.playSongs([song]))),
            _sub(Symbols.skip_next, 'Next',
                () => _act((p) => p.queueNext(song))),
            _sub(Symbols.skip_previous, 'Last',
                () => _act((p) => p.queueLast(song))),
            _sub(Symbols.shuffle, 'Play (shuffled)',
                () => _act((p) => p.playSongs([song]))),
            _sub(Symbols.shuffle_on, 'Next (shuffled)',
                () => _act((p) => p.queueNext(song))),
            _sub(Symbols.shuffle_on, 'Last (shuffled)',
                () => _act((p) => p.queueLast(song))),
          ],
        );
      case 'Add to Playlist':
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: context.read<PlayerController>().api!.getPlaylists(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final lists = snap.data ?? [];
            if (lists.isEmpty) {
              return const Center(child: Text('No playlists'));
            }
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: lists.length,
              itemBuilder: (_, i) {
                final pl = lists[i];
                return ListTile(
                  mouseCursor: SystemMouseCursors.click,
                  dense: true,
                  title: Text('${pl['name'] ?? '?'}',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${pl['songCount'] ?? 0} tracks'),
                  onTap: () async {
                    final api = context.read<PlayerController>().api!;
                    final messenger = ScaffoldMessenger.of(context);
                    final plName = '${pl['name'] ?? '?'}';
                    Navigator.of(context).pop();
                    try {
                      await api.updatePlaylist(pl['id'] as String,
                          songIdsToAdd: [song['id'] as String]);
                      messenger.showSnackBar(
                          SnackBar(content: Text('Added to $plName')));
                    } catch (e) {
                      messenger.showSnackBar(
                          SnackBar(content: Text('Failed: $e')));
                    }
                  },
                );
              },
            );
          },
        );
      case 'Set rating':
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (var n = 5; n >= 1; n--)
              ListTile(
                mouseCursor: SystemMouseCursors.click,
                dense: true,
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var k = 0; k < n; k++)
                      const Icon(Symbols.star, size: 16, fill: 1.0),
                  ],
                ),
                title: Text('$n'),
                onTap: () async {
                  final p = context.read<PlayerController>();
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.of(context).pop();
                  try {
                    if (n >= 3) {
                      await p.star(song);
                    } else {
                      await p.unstar(song);
                    }
                    messenger.showSnackBar(
                        SnackBar(content: Text('Rated $n/5')));
                  } catch (e) {
                    messenger.showSnackBar(
                        SnackBar(content: Text('Failed: $e')));
                  }
                },
              ),
          ],
        );
      case 'Go to':
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            _sub(Symbols.artist, 'Artist', () {
              final aid = song['artistId'] ?? song['artist_id'];
              final nav = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final songName = '${song['artist'] ?? '?'}';
              nav.pop();
              if (aid == null) {
                messenger.showSnackBar(const SnackBar(
                    content: Text('No artist id on this track')));
                return;
              }
              nav.push(MaterialPageRoute(
                  builder: (_) => ArtistPage(artist: {
                        'id': '$aid',
                        'name': songName,
                      })));
            }),
            _sub(Symbols.album, 'Album', () {
              final aid = song['albumId'] ?? song['album_id'];
              final nav = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final openAlbum = widget.onOpenAlbum;
              final album = {
                'id': '$aid',
                'name': '${song['album'] ?? '?'}',
                'artist': '${song['artist'] ?? ''}'
              };
              nav.pop();
              if (aid == null) {
                messenger.showSnackBar(const SnackBar(
                    content: Text('No album id on this track')));
                return;
              }
              if (openAlbum != null) {
                openAlbum(album);
              } else {
                nav.push(MaterialPageRoute(
                    builder: (_) => AlbumPage(album: album)));
              }
            }),
          ],
        );
      default:
        return const Center(child: Text('Pick an action on the left'));
    }
  }

  Widget _sub(IconData icon, String label, VoidCallback onTap) {
    return ListTile(
      mouseCursor: SystemMouseCursors.click,
      dense: true,
      leading: Icon(icon, size: 20),
      title: Text(label),
      onTap: onTap,
    );
  }

  Future<void> _act(
      Future<void> Function(PlayerController p) fn) async {
    final p = context.read<PlayerController>();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    try {
      await fn(p);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _run(String label) async {
    final p = context.read<PlayerController>();
    final messenger = ScaffoldMessenger.of(context);
    final parentCtx = context;
    void say(String text) {
      messenger.showSnackBar(SnackBar(content: Text(text)));
    }

    final api = p.api;
    switch (label) {
      case 'Album radio':
        Navigator.of(context).pop();
        if (api == null) return;
        try {
          final similar =
              await api.getSimilarSongs(song['id'] as String);
          if (similar.isEmpty) {
            say('No similar tracks on the server');
            return;
          }
          await p.playSongs(similar);
          say('Album radio: ${similar.length} tracks');
        } catch (e) {
          say('Failed: $e');
        }
        return;
      case 'Favorite':
      case 'Unfavorite':
        Navigator.of(context).pop();
        try {
          await p.toggleStar(song);
        } catch (e) {
          say('Failed: $e');
        }
        return;
      case 'Download':
        Navigator.of(context).pop();
        if (api == null) return;
        try {
          final ok = await parentCtx
              .read<OfflineStore>()
              .downloadTrack(api, song);
          say(ok ? 'Downloaded' : 'Download failed');
        } catch (e) {
          say('Failed: $e');
        }
        return;
      case 'Share item':
        Navigator.of(context).pop();
        if (api == null) return;
        await Clipboard.setData(
            ClipboardData(text: api.streamUrl(song['id'] as String)));
        say('Stream link copied');
        return;
      case 'Edit Metadata':
        Navigator.of(context).pop();
        say('Metadata editing is not supported by the server');
        return;
      case 'Get info':
        Navigator.of(context).pop();
        _info(parentCtx);
        return;
    }
  }

  void _info(BuildContext parent) {
    final rows = <String, String>{
      'Title': '${song['title'] ?? ''}',
      'Artist': '${song['artist'] ?? ''}',
      'Album': '${song['album'] ?? ''}',
      'Genre': '${song['genre'] ?? ''}',
      'Year': '${song['year'] ?? ''}',
      'Duration': fmtDuration(Duration(
          seconds: ((song['duration'] ?? 0) as num).toInt())),
      'Format': formatOf(song),
      'Bitrate': fmtBitrate(song['bitRate']),
      'Size': '${song['size'] ?? ''}',
      'Path': '${song['path'] ?? ''}',
    };
    showDialog(
      context: parent,
      builder: (ctx) => AlertDialog(
        title: const Text('Track info'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in rows.entries)
                if (e.value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                            width: 90,
                            child: Text(e.key,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold))),
                        Expanded(
                            child: Text(e.value,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close')),
        ],
      ),
    );
  }
}

class _Opt {
  const _Opt(this.icon, this.label, this.sub);

  final IconData icon;
  final String label;
  final bool sub;
}

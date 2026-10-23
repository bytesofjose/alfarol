import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import '../api/subsonic_api.dart';

class PlayerController extends ChangeNotifier {
  PlayerController() {
    _player = Player();
    _player.stream.playing.listen((playing) {
      if (_disposed) return;
      if (stateLabel == 'loading') return;
      stateLabel = playing ? 'playing' : 'paused';
      notifyListeners();
    });
    _player.stream.completed.listen((done) {
      if (done == true) next();
    });
    _player.stream.error.listen((e) {
      stateLabel = 'error: $e';
      notifyListeners();
    });
  }

  late final Player _player;
  bool _disposed = false;
  SubsonicApi? api;
  String? currentLabel;
  String? currentCoverId;
  String stateLabel = 'idle';
  List<Map<String, dynamic>> queue = [];
  int queueIndex = 0;

  Player get raw => _player;

  void attach(SubsonicApi next) {
    api = next;
    notifyListeners();
  }

  void detach() {
    api = null;
    queue = [];
    queueIndex = 0;
    currentLabel = null;
    currentCoverId = null;
    stateLabel = 'idle';
    _player.stop();
    notifyListeners();
  }

  Map<String, dynamic>? get currentSong =>
      queue.isEmpty ? null : queue[queueIndex.clamp(0, queue.length - 1)];

  Future<void> playSongs(List<Map<String, dynamic>> songs, {int start = 0}) async {
    final client = api;
    if (client == null || songs.isEmpty) return;
    queue = songs;
    await _playIndex(start.clamp(0, songs.length - 1));
  }

  Future<void> playAlbum(String albumId, {String? label}) async {
    final client = api;
    if (client == null) return;
    currentLabel = label ?? albumId;
    stateLabel = 'loading';
    notifyListeners();
    try {
      final songs = await client.getAlbumSongs(albumId);
      if (songs.isEmpty) {
        stateLabel = 'empty album';
        notifyListeners();
        return;
      }
      await playSongs(songs);
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> _playIndex(int i) async {
    final client = api;
    if (client == null || i < 0 || i >= queue.length) return;
    queueIndex = i;
    final song = queue[i];
    currentLabel = '${song['title'] ?? '?'} — ${song['artist'] ?? ''}';
    currentCoverId = (song['coverArt'] ?? song['albumId'])?.toString();
    stateLabel = 'loading';
    notifyListeners();
    try {
      await _player.open(Media(client.streamUrl(song['id'] as String)));
      await _player.play();
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> next() => _playIndex(queueIndex + 1);
  Future<void> prev() async {
    if (_player.state.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
    } else {
      await _playIndex(queueIndex - 1);
    }
  }

  Future<void> toggle() async {
    if (_player.state.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> seek(Duration d) => _player.seek(d);

  @override
  void dispose() {
    _disposed = true;
    _player.dispose();
    super.dispose();
  }
}

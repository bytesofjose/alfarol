import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import '../api/subsonic_api.dart';

class PlayerController extends ChangeNotifier {
  PlayerController() {
    _player = Player(
        configuration: const PlayerConfiguration(logLevel: MPVLogLevel.info));
    _player.stream.playing.listen((playing) {
      if (_disposed) return;
      stateLabel = playing ? 'playing' : 'paused';
      notifyListeners();
    });
    _player.stream.completed.listen((done) async {
      if (done == true) {
        final song = currentSong;
        final id = song?['id']?.toString() ?? '';
        if (song != null && radioLabel == null && !id.startsWith('local:')) {
          try {
            api?.scrobble(song['id'] as String);
          } catch (_) {}
        }
        if (repeatMode == 2 && radioLabel == null) {
          await _player.seek(Duration.zero);
          await _player.play();
          return;
        }
        next(auto: true);
      }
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
  bool shuffle = false;
  double volume = 1.0;
  int maxBitrate = 0;
  int repeatMode = 0;
  String? radioLabel;
  String? Function(String id)? localPathFor;

  void setMaxBitrate(int kbps) {
    maxBitrate = kbps;
  }

  Player get raw => _player;

  void attach(SubsonicApi next) {
    api = next;
    notifyListeners();
  }

  void detach() {
    api = null;
    queue = [];
    queueIndex = 0;
    radioLabel = null;
    shuffle = false;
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
    radioLabel = null;
    queue = songs;
    await _playIndex(start.clamp(0, songs.length - 1));
  }

  Future<void> playLocal(List<Map<String, dynamic>> songs, {int start = 0}) async {
    if (songs.isEmpty) return;
    radioLabel = null;
    queue = songs;
    queueIndex = start.clamp(0, songs.length - 1);
    await _playLocalIndex(queueIndex);
  }

  Future<void> _playLocalIndex(int i) async {
    if (i < 0 || i >= queue.length) return;
    queueIndex = i;
    final song = queue[i];
    currentLabel = '${song['title'] ?? '?'} — ${song['artist'] ?? ''}';
    currentCoverId = (song['coverArt'] ?? song['albumId'])?.toString();
    stateLabel = 'loading';
    notifyListeners();
    try {
      await _player.open(Media('file://${song['path']}'));
      await _player.play();
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> playRadio(String streamUrl, String name) async {
    radioLabel = name;
    queue = [];
    queueIndex = 0;
    currentLabel = name;
    currentCoverId = null;
    stateLabel = 'loading';
    notifyListeners();
    try {
      await _player.open(Media(streamUrl));
      await _player.play();
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> toggleStar(Map<String, dynamic> song) async {
    final client = api;
    if (client == null) return;
    final id = song['id'] as String;
    try {
      if (song['starred'] != null) {
        await client.unstar(id);
        song.remove('starred');
      } else {
        await client.star(id);
        song['starred'] = DateTime.now().toIso8601String();
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0.0, 1.0);
    // media_kit/mpv volume scale is 0..100, ours is 0..1.
    await _player.setVolume(volume * 100);
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    stateLabel = shuffle ? 'shuffle on' : 'playing';
    notifyListeners();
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
    final qid = queue[i]['id']?.toString() ?? '';
    if (qid.startsWith('local:') || queue[i]['local'] == true) {
      return _playLocalIndex(i);
    }
    queueIndex = i;
    final song = queue[i];
    currentLabel = '${song['title'] ?? '?'} — ${song['artist'] ?? ''}';
    currentCoverId = (song['coverArt'] ?? song['albumId'])?.toString();
    stateLabel = 'loading';
    notifyListeners();
    try {
      final id = song['id'] as String;
      final local = localPathFor?.call(id);
      final media = local != null ? Media('file://$local') : Media(client.streamUrl(id,
          maxBitRate: maxBitrate == 0 ? null : maxBitrate));
      await _player.open(media);
      await _player.play();
      client.scrobble(id, submission: false);
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> next({bool auto = false}) {
    if (radioLabel != null) return Future.value();
    if (queue.length <= 1) {
      if (queue.length == 1 && repeatMode == 1 && auto) return _playIndex(0);
      return Future.value();
    }
    if (shuffle) {
      var n = queueIndex;
      while (n == queueIndex) {
        n = DateTime.now().microsecondsSinceEpoch % queue.length;
      }
      return _playIndex(n);
    }
    var n = queueIndex + 1;
    if (n >= queue.length) {
      if (repeatMode != 1) return Future.value();
      n = 0;
    }
    return _playIndex(n);
  }
  Future<void> prev() async {
    if (_player.state.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
    } else {
      await _playIndex(queueIndex - 1);
    }
  }

  Future<void> stop() async {
    await _player.stop();
    stateLabel = 'stopped';
    notifyListeners();
  }

  void cycleRepeat() {
    repeatMode = (repeatMode + 1) % 3;
    notifyListeners();
  }

  void setRepeatMode(int mode) {
    repeatMode = mode.clamp(0, 2);
    notifyListeners();
  }

  void setShuffle(bool v) {
    shuffle = v;
    notifyListeners();
  }

  Future<void> toggle() async {
    if (queue.isEmpty && radioLabel == null) return;
    if (stateLabel == 'stopped' && queue.isNotEmpty) {
      await _playIndex(queueIndex);
      return;
    }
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

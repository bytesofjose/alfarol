import 'package:audioplayers/audioplayers.dart' as ap;
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import '../api/subsonic_api.dart';
import 'queue_math.dart';

/// Playback engines. 'mpv' = media_kit (native mpv). 'web' = audioplayers
/// (plain HTTP streaming like a browser <audio> element, Feishin-style).
class PlayerController extends ChangeNotifier {
  PlayerController() {
    _player = Player(
        configuration: const PlayerConfiguration(logLevel: MPVLogLevel.info));
    _player.stream.duration.listen((_) {
      if (_disposed || engine != 'mpv') return;
      notifyListeners();
    });
    _player.stream.playing.listen((playing) {
      if (_disposed || engine != 'mpv') return;
      stateLabel = playing ? 'playing' : 'paused';
      notifyListeners();
    });
    _player.stream.completed.listen((done) async {
      if (_disposed || engine != 'mpv') return;
      if (done == true) _onTrackEnded();
    });
    _player.stream.error.listen((e) {
      if (_disposed || engine != 'mpv') return;
      stateLabel = 'error: $e';
      notifyListeners();
    });
    _web.onPlayerStateChanged.listen((s) {
      if (_disposed || engine != 'web') return;
      if (s == ap.PlayerState.playing) {
        stateLabel = 'playing';
        notifyListeners();
      } else if (s == ap.PlayerState.paused) {
        stateLabel = 'paused';
        notifyListeners();
      } else if (s == ap.PlayerState.stopped) {
        if (stateLabel == 'playing' || stateLabel == 'paused') {
          stateLabel = 'stopped';
          notifyListeners();
        }
      }
    });
    _web.onPlayerComplete.listen((_) {
      if (_disposed || engine != 'web') return;
      _onTrackEnded();
    });
    _web.onLog.listen((msg) {
      if (_disposed || engine != 'web') return;
      final m = msg.toLowerCase();
      if (m.contains('error') || m.contains('failed') || m.contains('missing')) {
        stateLabel = 'error: $msg';
        notifyListeners();
      }
    });
    _web.onPositionChanged.listen((p) {
      _webPosition = p;
    });
    _web.onDurationChanged.listen((d) {
      _webDuration = d;
      if (_disposed || engine != 'web') return;
      notifyListeners();
    });
  }

  late final Player _player;
  final ap.AudioPlayer _web = ap.AudioPlayer();
  bool _disposed = false;
  SubsonicApi? api;
  String? currentLabel;
  String? currentCoverId;
  String stateLabel = 'idle';
  List<Map<String, dynamic>> queue = [];
  int queueIndex = 0;
  bool shuffle = false;
  double volume = 1.0;
  bool muted = false;
  double _preMuteVolume = 1.0;
  int maxBitrate = 0;
  int repeatMode = 0;
  String? radioLabel;
  String engine = 'web';
  String? Function(String id)? localPathFor;
  Duration _webPosition = Duration.zero;
  Duration _webDuration = Duration.zero;

  void setMaxBitrate(int kbps) {
    maxBitrate = kbps;
  }

  void setEngine(String e) {
    final next = (e == 'mpv') ? 'mpv' : 'web';
    if (next == engine) return;
    engine = next;
    _player.stop();
    _web.stop();
    stateLabel = 'idle';
    notifyListeners();
  }

  Player get raw => _player;

  Stream<Duration> get positionStream => engine == 'web'
      ? _web.onPositionChanged
      : _player.stream.position;

  Stream<Duration?> get durationStream => engine == 'web'
      ? _web.onDurationChanged
      : _player.stream.duration;

  Duration get positionNow => engine == 'web'
      ? _webPosition
      : _player.state.position;

  Future<Duration> freshPosition() async {
    if (engine == 'web') {
      try {
        return await _web.getCurrentPosition() ?? _webPosition;
      } catch (_) {
        return _webPosition;
      }
    }
    return _player.state.position;
  }

  Duration get durationNow => engine == 'web'
      ? _webDuration
      : _player.state.duration;

  bool get isPlaying => engine == 'web'
      ? stateLabel == 'playing'
      : _player.state.playing;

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
    _web.stop();
    notifyListeners();
  }

  Map<String, dynamic>? get currentSong =>
      queue.isEmpty ? null : queue[queueIndex.clamp(0, queue.length - 1)];

  Future<void> _onTrackEnded() async {
    final song = currentSong;
    final id = song?['id']?.toString() ?? '';
    if (song != null && radioLabel == null && !id.startsWith('local:')) {
      try {
        api?.scrobble(song['id'] as String);
      } catch (_) {}
    }
    if (replayCurrentOnEnd(repeatMode: repeatMode, isRadio: radioLabel != null)) {
      await _openCurrent(fromStart: true);
      return;
    }
    final advanced = await next(auto: true);
    if (!advanced && radioLabel == null && queue.isNotEmpty) {
      stateLabel = 'stopped';
      notifyListeners();
      try {
        await _playIndex(queueIndex);
        if (engine == 'web') {
          await _web.pause();
        } else {
          await _player.pause();
        }
        stateLabel = 'stopped';
        notifyListeners();
        await seek(Duration.zero);
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> _openUrl(String url) async {
    if (engine == 'web') {
      await _web.play(ap.UrlSource(url));
    } else {
      await _player.open(Media(url));
      await _player.play();
    }
  }

  Future<void> _openFile(String path) async {
    if (engine == 'web') {
      await _web.play(ap.DeviceFileSource(path));
    } else {
      await _player.open(Media('file://$path'));
      await _player.play();
    }
  }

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
      await _openFile(song['path'] as String);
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
      await _openUrl(streamUrl);
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> star(Map<String, dynamic> song) async {
    final client = api;
    if (client == null || song['starred'] != null) return;
    final id = song['id'] as String;
    try {
      await client.star(id);
      song['starred'] = DateTime.now().toIso8601String();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> unstar(Map<String, dynamic> song) async {
    final client = api;
    if (client == null || song['starred'] == null) return;
    final id = song['id'] as String;
    try {
      await client.unstar(id);
      song.remove('starred');
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggleStar(Map<String, dynamic> song) async {
    if (song['starred'] != null) {
      await unstar(song);
    } else {
      await star(song);
    }
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0.0, 1.0);
    if (volume > 0) muted = false;
    if (engine == 'web') {
      await _web.setVolume(volume);
    } else {
      // media_kit/mpv volume scale is 0..100, ours is 0..1.
      await _player.setVolume(volume * 100);
    }
    notifyListeners();
  }

  Future<void> toggleMute() async {
    if (muted) {
      muted = false;
      await setVolume(_preMuteVolume);
      return;
    }
    _preMuteVolume = volume <= 0 ? 1.0 : volume;
    muted = true;
    volume = 0;
    if (engine == 'web') {
      await _web.setVolume(0);
    } else {
      await _player.setVolume(0);
    }
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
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
      if (local != null) {
        await _openFile(local);
      } else {
        await _openUrl(client.streamUrl(id,
            maxBitRate: maxBitrate == 0 ? null : maxBitrate));
      }
      client.scrobble(id, submission: false);
    } catch (e) {
      stateLabel = 'error: $e';
      notifyListeners();
    }
  }

  Future<void> _openCurrent({bool fromStart = false}) async {
    if (engine == 'web') {
      if (fromStart) await _web.seek(Duration.zero);
      await _web.resume();
    } else {
      if (fromStart) await _player.seek(Duration.zero);
      await _player.play();
    }
  }

  Future<bool> next({bool auto = false}) async {
    if (radioLabel != null) return false;
    final n = nextIndexFor(
      length: queue.length,
      current: queueIndex,
      repeatMode: repeatMode,
      auto: auto,
      shuffle: shuffle,
      randomBelow: (bound) => DateTime.now().microsecondsSinceEpoch % bound,
    );
    if (n == null) return false;
    await _playIndex(n);
    return true;
  }
  Future<void> prev() async {
    if (positionNow > const Duration(seconds: 3)) {
      await seek(Duration.zero);
    } else {
      await _playIndex(queueIndex - 1);
    }
  }

  Future<void> stop() async {
    try {
      if (engine == 'web') {
        await _web.stop();
        await _web.seek(Duration.zero);
      } else {
        await _player.stop();
        await _player.seek(Duration.zero);
      }
    } catch (_) {}
    stateLabel = 'stopped';
    notifyListeners();
  }

  Future<void> queueNext(Map<String, dynamic> song) async {
    if (queue.isEmpty) {
      await playSongs([song]);
      return;
    }
    queue.insert((queueIndex + 1).clamp(0, queue.length), song);
    notifyListeners();
  }

  Future<void> queueLast(Map<String, dynamic> song) async {
    if (queue.isEmpty) {
      await playSongs([song]);
      return;
    }
    queue.add(song);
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
    if (isPlaying) {
      if (engine == 'web') {
        await _web.pause();
      } else {
        await _player.pause();
      }
    } else {
      await _openCurrent();
    }
  }

  Future<void> seek(Duration d) {
    if (engine == 'web') return _web.seek(d);
    return _player.seek(d);
  }

  @override
  void dispose() {
    _disposed = true;
    _player.dispose();
    _web.dispose();
    super.dispose();
  }
}

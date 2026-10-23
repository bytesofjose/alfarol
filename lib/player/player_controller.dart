import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../api/subsonic_api.dart';

class PlayerController extends ChangeNotifier {
  PlayerController() : _player = AudioPlayer() {
    _player.playerStateStream.listen((s) {
      stateLabel = s.playing
          ? 'playing'
          : (s.processingState == ProcessingState.completed ? 'done' : 'paused');
      notifyListeners();
    });
  }

  final AudioPlayer _player;
  SubsonicApi? api;
  String? currentLabel;
  String stateLabel = 'idle';
  List<Map<String, dynamic>> queue = [];
  int queueIndex = 0;

  AudioPlayer get raw => _player;

  void attach(SubsonicApi next) {
    api = next;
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
      queue = songs;
      queueIndex = 0;
      await _playIndex(0);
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
    stateLabel = 'loading';
    notifyListeners();
    await _player.setUrl(client.streamUrl(song['id'] as String));
    await _player.play();
  }

  Future<void> next() => _playIndex(queueIndex + 1);
  Future<void> prev() => _playIndex(queueIndex - 1);
  Future<void> toggle() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }
}

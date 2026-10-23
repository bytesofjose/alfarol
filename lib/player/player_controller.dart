import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../api/subsonic_api.dart';

class PlayerController extends ChangeNotifier {
  PlayerController() : _player = AudioPlayer();

  final AudioPlayer _player;
  SubsonicApi? api;
  String? currentLabel = 'preview';
  String stateLabel = 'idle';

  void attach(SubsonicApi next) {
    api = next;
    notifyListeners();
  }

  Future<void> playAlbum(String albumId) async {
    currentLabel = albumId;
    stateLabel = 'loading';
    notifyListeners();
    stateLabel = 'ready (wire streamUrl -> just_audio in next step)';
    notifyListeners();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }
}

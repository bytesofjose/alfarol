import 'package:dbus/dbus.dart';

import 'player/player_controller.dart';

/// MPRIS D-Bus interface so desktop widgets (Serpentinum Cava, playerctl,
/// browser media keys) detect Alfarol as a playing source.
///
/// Bus name: org.mpris.MediaPlayer2.alfarol
/// Object:   /org/mpris/MediaPlayer2
class MprisService {
  MprisService(this._player);

  final PlayerController _player;
  DBusClient? _client;
  _MprisObject? _object;

  String _lastStatus = '';
  String _lastTrackKey = '';
  int _lastDurUs = -1;
  double _lastVolume = -1;
  bool _lastShuffle = false;
  String _lastLoop = '';

  Future<void> start() async {
    try {
      final client = DBusClient.session();
      _client = client;
      final reply = await client.requestName(
        'org.mpris.MediaPlayer2.alfarol',
        flags: {DBusRequestNameFlag.doNotQueue},
      );
      if (reply != DBusRequestNameReply.primaryOwner) {
        print('MPRIS: bus name already owned ($reply), shell will see the other instance'); // ignore: avoid_print
        await client.close();
        _client = null;
        return;
      }
      _object = _MprisObject(_player);
      await client.registerObject(_object!);
      _player.addListener(_push);
      _push();
      print('MPRIS: org.mpris.MediaPlayer2.alfarol registered'); // ignore: avoid_print
    } catch (e) {
      print('MPRIS: registration failed: $e'); // ignore: avoid_print
      _client = null;
    }
  }

  void _push() {
    final obj = _object;
    if (obj == null) return;
    final status = obj.playbackStatus;
    if (status != _lastStatus) {
      _lastStatus = status;
      obj.emitPropertiesChanged(
        'org.mpris.MediaPlayer2.Player',
        changedProperties: {'PlaybackStatus': DBusString(status)},
      );
    }
    final trackKey =
        '${_player.currentSong?['id']}:${_player.radioLabel ?? ''}';
    final durUs = _player.durationNow.inMicroseconds;
    final durKnown = durUs > 0 && _lastDurUs <= 0;
    _lastDurUs = durUs;
    final trackChanged = trackKey != _lastTrackKey;
    if (trackChanged || durKnown) {
      _lastTrackKey = trackKey;
      obj.emitPropertiesChanged(
        'org.mpris.MediaPlayer2.Player',
        changedProperties: {
          'Metadata': DBusDict.stringVariant(obj.metadataMap)
        },
      );
      if (trackChanged) {
        obj.emitSignal('org.mpris.MediaPlayer2.Player', 'Seeked',
            [DBusInt64(_player.positionNow.inMicroseconds)]);
      }
    }
    if (_player.volume != _lastVolume) {
      _lastVolume = _player.volume;
      obj.emitPropertiesChanged(
        'org.mpris.MediaPlayer2.Player',
        changedProperties: {'Volume': DBusDouble(_player.volume)},
      );
    }
    if (_player.shuffle != _lastShuffle) {
      _lastShuffle = _player.shuffle;
      obj.emitPropertiesChanged(
        'org.mpris.MediaPlayer2.Player',
        changedProperties: {'Shuffle': DBusBoolean(_player.shuffle)},
      );
    }
    final loop = obj.loopStatus;
    if (loop != _lastLoop) {
      _lastLoop = loop;
      obj.emitPropertiesChanged(
        'org.mpris.MediaPlayer2.Player',
        changedProperties: {'LoopStatus': DBusString(loop)},
      );
    }
  }

  Future<void> stop() async {
    _player.removeListener(_push);
    await _client?.close();
    _client = null;
  }
}

class _MprisObject extends DBusObject {
  _MprisObject(this.player)
      : super(DBusObjectPath('/org/mpris/MediaPlayer2'));

  final PlayerController player;

  static const _rootIface = 'org.mpris.MediaPlayer2';
  static const _playerIface = 'org.mpris.MediaPlayer2.Player';

  String get playbackStatus {
    if (player.stateLabel == 'playing') return 'Playing';
    if (player.currentSong != null || player.radioLabel != null) {
      return 'Paused';
    }
    return 'Stopped';
  }

  String get loopStatus => switch (player.repeatMode) {
        1 => 'Playlist',
        2 => 'Track',
        _ => 'None',
      };

  String get _trackId {
    final id = '${player.currentSong?['id'] ?? player.radioLabel ?? 'idle'}';
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    return '/org/alfarol/track/$safe';
  }

  Map<String, DBusValue> get metadataMap {
    final song = player.currentSong;
    final dur = player.durationNow;
    final m = <String, DBusValue>{
      'mpris:trackid': DBusObjectPath(_trackId),
      'mpris:length': DBusInt64(dur.inMicroseconds),
    };
    if (player.radioLabel != null) {
      m['xesam:title'] = DBusString(player.radioLabel!);
      m['xesam:artist'] = DBusArray.string(['Radio']);
    } else if (song != null) {
      m['xesam:title'] = DBusString('${song['title'] ?? '?'}');
      m['xesam:artist'] =
          DBusArray.string(['${song['artist'] ?? ''}']);
      m['xesam:album'] = DBusString('${song['album'] ?? ''}');
      final Object? art = song['coverArt'] ?? song['albumId'];
      final coverId = art ?? song['id'];
      if (coverId != null && player.api != null) {
        m['mpris:artUrl'] =
            DBusString(player.api!.coverUrl(coverId.toString(), size: 300));
      }
    }
    return m;
  }

  DBusValue _rootProp(String name) {
    switch (name) {
      case 'Identity':
        return DBusString('Alfarol');
      case 'DesktopEntry':
        return DBusString('alfarol');
      case 'SupportedUriSchemes':
        return DBusArray.string(['file', 'http', 'https']);
      case 'SupportedMimeTypes':
        return DBusArray.string([
          'audio/mpeg',
          'audio/flac',
          'audio/mp4',
          'audio/ogg',
          'audio/opus',
          'audio/x-wav',
        ]);
      case 'CanQuit':
        return DBusBoolean(false);
      case 'CanRaise':
        return DBusBoolean(false);
      case 'HasTrackList':
        return DBusBoolean(false);
      case 'CanSetFullscreen':
        return DBusBoolean(false);
      default:
        throw DBusMethodErrorResponse.unknownProperty();
    }
  }

  DBusValue _playerProp(String name) {
    final pos = player.positionNow;
    switch (name) {
      case 'PlaybackStatus':
        return DBusString(playbackStatus);
      case 'LoopStatus':
        return DBusString(loopStatus);
      case 'Rate':
        return DBusDouble(1.0);
      case 'Shuffle':
        return DBusBoolean(player.shuffle);
      case 'Metadata':
        return DBusDict.stringVariant(metadataMap);
      case 'Volume':
        return DBusDouble(player.volume);
      case 'Position':
        return DBusInt64(pos.inMicroseconds);
      case 'MinimumRate':
        return DBusDouble(1.0);
      case 'MaximumRate':
        return DBusDouble(1.0);
      case 'CanGoNext':
        return DBusBoolean(true);
      case 'CanGoPrevious':
        return DBusBoolean(true);
      case 'CanPlay':
        return DBusBoolean(true);
      case 'CanPause':
        return DBusBoolean(true);
      case 'CanSeek':
        return DBusBoolean(true);
      case 'CanControl':
        return DBusBoolean(true);
      default:
        throw DBusMethodErrorResponse.unknownProperty();
    }
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    try {
      if (interface == _rootIface) {
        return DBusGetPropertyResponse(_rootProp(name));
      }
      if (interface == _playerIface) {
        return DBusGetPropertyResponse(_playerProp(name));
      }
    } on DBusMethodResponse catch (r) {
      return r;
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> setProperty(
      String interface, String name, DBusValue value) async {
    if (interface == _playerIface) {
      if (name == 'Volume' && value is DBusDouble) {
        await player.setVolume(value.value);
        return DBusMethodSuccessResponse();
      }
      if (name == 'LoopStatus' && value is DBusString) {
        player.setRepeatMode(switch (value.value) {
          'Playlist' => 1,
          'Track' => 2,
          _ => 0,
        });
        return DBusMethodSuccessResponse();
      }
      if (name == 'Shuffle' && value is DBusBoolean) {
        player.setShuffle(value.value);
        return DBusMethodSuccessResponse();
      }
      if (name == 'Rate') return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    const rootProps = [
      'Identity',
      'DesktopEntry',
      'SupportedUriSchemes',
      'SupportedMimeTypes',
      'CanQuit',
      'CanRaise',
      'HasTrackList',
      'CanSetFullscreen',
    ];
    const playerProps = [
      'PlaybackStatus',
      'LoopStatus',
      'Rate',
      'Shuffle',
      'Metadata',
      'Volume',
      'Position',
      'MinimumRate',
      'MaximumRate',
      'CanGoNext',
      'CanGoPrevious',
      'CanPlay',
      'CanPause',
      'CanSeek',
      'CanControl',
    ];
    if (interface == _rootIface) {
      return DBusGetAllPropertiesResponse(
          {for (final p in rootProps) p: _rootProp(p)});
    }
    if (interface == _playerIface) {
      return DBusGetAllPropertiesResponse(
          {for (final p in playerProps) p: _playerProp(p)});
    }
    return DBusGetAllPropertiesResponse({});
  }

  @override
  List<DBusIntrospectInterface> introspect() {
    DBusIntrospectMethod m(String name, [List<DBusIntrospectArgument> args = const []]) =>
        DBusIntrospectMethod(name, args: args);
    DBusIntrospectArgument a(String type,
            [DBusArgumentDirection dir = DBusArgumentDirection.in_]) =>
        DBusIntrospectArgument(DBusSignature(type), dir);
    DBusIntrospectProperty p(String name, String type,
            [DBusPropertyAccess access = DBusPropertyAccess.read]) =>
        DBusIntrospectProperty(name, DBusSignature(type), access: access);
    return [
      DBusIntrospectInterface(_rootIface, methods: [
        m('Raise'),
        m('Quit'),
      ], properties: [
        p('Identity', 's'),
        p('DesktopEntry', 's'),
        p('SupportedUriSchemes', 'as'),
        p('SupportedMimeTypes', 'as'),
        p('CanQuit', 'b'),
        p('CanRaise', 'b'),
        p('HasTrackList', 'b'),
        p('CanSetFullscreen', 'b'),
      ]),
      DBusIntrospectInterface(_playerIface, methods: [
        m('Next'),
        m('Previous'),
        m('Pause'),
        m('PlayPause'),
        m('Stop'),
        m('Play'),
        m('Seek', [a('x')]),
        m('SetPosition', [a('o'), a('x')]),
        m('OpenUri', [a('s')]),
      ], signals: [
        DBusIntrospectSignal('Seeked', args: [a('x', DBusArgumentDirection.out)]),
      ], properties: [
        p('PlaybackStatus', 's'),
        p('LoopStatus', 's', DBusPropertyAccess.readwrite),
        p('Rate', 'd', DBusPropertyAccess.readwrite),
        p('Shuffle', 'b', DBusPropertyAccess.readwrite),
        p('Metadata', 'a{sv}'),
        p('Volume', 'd', DBusPropertyAccess.readwrite),
        p('Position', 'x'),
        p('MinimumRate', 'd'),
        p('MaximumRate', 'd'),
        p('CanGoNext', 'b'),
        p('CanGoPrevious', 'b'),
        p('CanPlay', 'b'),
        p('CanPause', 'b'),
        p('CanSeek', 'b'),
        p('CanControl', 'b'),
      ]),
    ];
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    try {
      if (call.interface == _rootIface) {
        return DBusMethodSuccessResponse();
      }
      if (call.interface == _playerIface) {
        await _handlePlayer(call);
        return DBusMethodSuccessResponse();
      }
    } on DBusMethodResponse catch (r) {
      return r;
    } catch (e) {
      return DBusMethodErrorResponse('org.alfarol.Error', [DBusString('$e')]);
    }
    return super.handleMethodCall(call);
  }

  Future<void> _handlePlayer(DBusMethodCall call) async {
    switch (call.name) {
      case 'Next':
        await player.next();
      case 'Previous':
        await player.prev();
      case 'Pause':
        if (player.stateLabel == 'playing') await player.toggle();
      case 'PlayPause':
        await player.toggle();
      case 'Stop':
        await player.stop();
      case 'Play':
        if (player.stateLabel != 'playing') await player.toggle();
      case 'Seek':
        final offset = (call.values[0] as DBusInt64).value;
        final pos = player.positionNow;
        await player.seek(pos + Duration(microseconds: offset));
      case 'SetPosition':
        final pos = (call.values[1] as DBusInt64).value;
        await player.seek(Duration(microseconds: pos));
      case 'OpenUri':
        final uri = call.values.isNotEmpty
            ? (call.values[0] as DBusString).value
            : '';
        if (uri.isNotEmpty) await player.playRadio(uri, uri);
        break;
    }
  }
}

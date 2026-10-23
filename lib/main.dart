import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/subsonic_api.dart';
import 'player/player_controller.dart';
import 'widgets/husky_mascot.dart';

void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PlayerController()),
      ],
      child: const SonaPlayerApp(),
    ),
  );
}

class SonaPlayerApp extends StatelessWidget {
  const SonaPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Alfarol',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.deepPurple),
      darkTheme: ThemeData.dark(useMaterial3: true),
      home: const ConnectPage(),
    );
  }
}

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final server = TextEditingController(text: 'http://YOUR-SERVER:4533');
  final user = TextEditingController();
  final pass = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> _connect() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = SubsonicApi(
        baseUrl: server.text.trim(),
        username: user.text.trim(),
        password: pass.text,
      );
      final ok = await api.ping();
      if (!mounted) return;
      if (!ok) {
        setState(() => error = 'Wrong username or password');
        return;
      }
      context.read<PlayerController>().attach(api);
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const LibraryPage()),
      );
    } catch (e) {
      setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(
          padding: EdgeInsets.all(8),
          child: HuskyMascot(size: 40),
        ),
        title: const Text('Alfarol — connect'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const HuskyMascot(size: 120, happy: true),
            const SizedBox(height: 8),
            const Text('Your husky DJ is ready'),
            const SizedBox(height: 8),
            TextField(controller: server, decoration: const InputDecoration(labelText: 'Server URL')),
            TextField(controller: user, decoration: const InputDecoration(labelText: 'Username')),
            TextField(controller: pass, decoration: const InputDecoration(labelText: 'Password'), obscureText: true),
            const SizedBox(height: 16),
            if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
            ElevatedButton(onPressed: busy ? null : _connect, child: Text(busy ? 'Connecting…' : 'Connect')),
          ],
        ),
      ),
    );
  }
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  List<Map<String, dynamic>> albums = [];
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<PlayerController>().api!;
      final list = await api.getAlbumList();
      if (mounted) setState(() => albums = list);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(
          padding: EdgeInsets.all(8),
          child: HuskyMascot(size: 40, happy: true),
        ),
        title: const Text('Library — recent albums'),
      ),
      body: error != null
          ? Center(child: Text(error!))
          : ListView.builder(
              itemCount: albums.length,
              itemBuilder: (_, i) {
                final a = albums[i];
                return ListTile(
                  title: Text('${a['name'] ?? '?'}'),
                  subtitle: Text('${a['artist'] ?? ''}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.play_arrow),
                    onPressed: () => player.playAlbum(
                      a['id'] as String,
                      label: '${a['name'] ?? '?'} — ${a['artist'] ?? ''}',
                    ),
                  ),
                );
              },
            ),
      bottomNavigationBar: player.currentLabel != null
          ? ListTile(
              leading: HuskyMascot(size: 40, happy: player.stateLabel == 'playing'),
              title: Text(player.currentLabel!),
              subtitle: Text(player.stateLabel),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(icon: const Icon(Icons.skip_previous), onPressed: player.prev),
                  IconButton(
                    icon: Icon(player.stateLabel == 'playing' ? Icons.pause : Icons.play_arrow),
                    onPressed: player.toggle,
                  ),
                  IconButton(icon: const Icon(Icons.skip_next), onPressed: player.next),
                ],
              ),
            )
          : null,
    );
  }
}

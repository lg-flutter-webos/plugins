import 'package:flutter/material.dart';

import 'back_button_handler.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final ValueNotifier<String> _lastBack = ValueNotifier<String>('-');
  late final BackButtonHandler _backButton = BackButtonHandler(
    _navigatorKey,
    onHandled: (String result) => _lastBack.value = result,
  );

  @override
  void initState() {
    super.initState();
    _backButton.attach();
  }

  @override
  void dispose() {
    _backButton.detach();
    _lastBack.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'webos_navigation example',
      navigatorKey: _navigatorKey,
      home: const HomePage(),
      builder: (BuildContext context, Widget? child) => Stack(
        children: <Widget>[
          child!,
          Positioned(
            left: 24,
            bottom: 24,
            child: Material(
              color: Colors.black87,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ValueListenableBuilder<String>(
                  valueListenable: _lastBack,
                  builder: (_, String value, __) => Text(
                    'Last Back: $value',
                    style: const TextStyle(color: Colors.yellow, fontSize: 24),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('webos_navigation example')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: <Widget>[
          const Text(
            'Press Back on this first screen to see the system exit popup.',
            style: TextStyle(fontSize: 20),
          ),
          const SizedBox(height: 16),
          _menuButton(context, 'Open a second page',
              autofocus: true,
              onPressed: () => _push(context, const DetailPage(level: 2))),
          _menuButton(context, 'Open a dialog',
              onPressed: () => _openDialog(context)),
          _menuButton(context, 'Open a page that blocks Back (PopScope)',
              onPressed: () => _push(context, const BlockedPage())),
          _menuButton(context, 'Open a page with a text field',
              onPressed: () => _push(context, const TextFieldPage())),
        ],
      ),
    );
  }
}

class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.level});

  final int level;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Page $level')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: <Widget>[
          Text('Press Back to go back to page ${level - 1}.',
              style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 16),
          _menuButton(context, 'Open page ${level + 1}',
              autofocus: true,
              onPressed: () => _push(context, DetailPage(level: level + 1))),
        ],
      ),
    );
  }
}

class BlockedPage extends StatelessWidget {
  const BlockedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('Back is blocked')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            const Text('Back does nothing here. Use the button to leave.',
                style: TextStyle(fontSize: 20)),
            const SizedBox(height: 16),
            _menuButton(context, 'Leave this page',
                autofocus: true, onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

class TextFieldPage extends StatelessWidget {
  const TextFieldPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Text field')),
      body: const Padding(
        padding: EdgeInsets.all(24),
        child: TextField(
          autofocus: true,
          decoration: InputDecoration(labelText: 'Type here'),
        ),
      ),
    );
  }
}

Widget _menuButton(BuildContext context, String label,
    {required VoidCallback onPressed, bool autofocus = false}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: ElevatedButton(
      autofocus: autofocus,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(label, style: const TextStyle(fontSize: 20)),
      ),
    ),
  );
}

void _push(BuildContext context, Widget page) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (BuildContext context) => page));
}

void _openDialog(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('Dialog'),
      content: const Text('Press Back to close this dialog.'),
      actions: <Widget>[
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

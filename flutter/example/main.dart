import 'package:boopify/boopify.dart';
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: BoopifyExample()));

class BoopifyExample extends StatefulWidget {
  const BoopifyExample({super.key});
  @override
  State<BoopifyExample> createState() => _BoopifyExampleState();
}

class _BoopifyExampleState extends State<BoopifyExample> {
  BopState _state = BopState.idle;
  int _playKey = 0;

  Future<void> _save() async {
    setState(() => _state = BopState.pending);
    // Replace this local demonstration delay with your application operation.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _state = BopState.success);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Boopify native Flutter')),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BopIcon(
            'heart',
            size: 72,
            style: BopStyle.enamel,
            label: 'Like',
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _state == BopState.pending ? null : _save,
            icon: BopIcon('save-as', state: _state, label: 'Save status'),
            label: const Text('Save'),
          ),
          const SizedBox(height: 24),
          BopIcon(
            'bell',
            size: 48,
            trigger: BopTrigger.manual,
            playKey: _playKey,
            label: 'Notification',
          ),
          TextButton(
            onPressed: () => setState(() => _playKey++),
            child: const Text('Replay bell'),
          ),
        ],
      ),
    ),
  );
}

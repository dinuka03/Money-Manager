import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import 'security_page.dart';

class ReceiptPage extends ConsumerStatefulWidget {
  const ReceiptPage({super.key, required this.entry});
  final int entry;

  @override
  ConsumerState<ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends ConsumerState<ReceiptPage> {
  Uint8List? _image;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool pick = false}) async {
    final ledger = ref.read(ledgerProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (pick) {
        final image = await protectedFiles.invokeMethod<Uint8List>('receipt');
        if (image != null) await ledger.saveReceipt(widget.entry, image);
      }
      final image = await ledger.receipt(widget.entry);
      if (mounted) setState(() => _image = image);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load this receipt photo.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt photo')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Text(_error!),
            if (image != null)
              Image.memory(
                image,
                fit: BoxFit.contain,
                semanticLabel: 'Receipt photo',
                errorBuilder: (_, _, _) =>
                    const Text('This photo could not be displayed.'),
              )
            else if (!_busy && _error == null)
              const Text('No receipt attached.'),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _load(pick: true),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(image == null ? 'Attach photo' : 'Replace photo'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _protection = MethodChannel('moneytrack/protection');
const protectedFiles = MethodChannel('moneytrack/protected-files');

Future<Map<String, Object?>> _call(String method, [Object? data]) async =>
    (await _protection.invokeMapMethod<String, Object?>(method, data))!;

bool validPin(String pin) => RegExp(r'^[0-9]{6,12}$').hasMatch(pin);

class ProtectionGate extends StatefulWidget {
  const ProtectionGate({super.key, required this.child});
  final Widget child;

  @override
  State<ProtectionGate> createState() => ProtectionGateState();
}

class ProtectionGateState extends State<ProtectionGate>
    with WidgetsBindingObserver {
  Map<String, Object?>? _state;
  final _pin = TextEditingController();
  bool _active = true;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pin.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      await refresh();
      if (mounted && WidgetsBinding.instance.lifecycleState == state) {
        setState(() => _active = true);
      }
    } else if (state != AppLifecycleState.inactive) {
      setState(() => _active = false);
    }
  }

  Future<void> refresh() async {
    try {
      final state = await _call('state');
      if (mounted) setState(() => _state = state);
    } on PlatformException {
      if (mounted) setState(() => _state = null);
    } on MissingPluginException {
      if (mounted) setState(() => _state = null);
    }
  }

  Future<void> _unlock(bool biometric) async {
    if (_busy) return;
    final pin = _pin.text;
    _pin.clear();
    if (!biometric && !validPin(pin)) {
      setState(() => _message = 'Enter your 6–12 digit PIN.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final state = await (biometric
          ? _call('biometric')
          : _call('unlock', {'pin': pin}));
      if (!mounted) return;
      final wait = state['waitSeconds'] as int;
      setState(() {
        _state = state;
        if (state['locked'] == true) {
          _message = wait > 0
              ? 'Try again in $wait seconds.'
              : 'The PIN is incorrect.';
        }
      });
    } on PlatformException {
      if (mounted) setState(() => _message = 'Unlock failed. Try your PIN.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _active && _state?['locked'] == false;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: !visible,
          child: ExcludeFocus(excluding: !visible, child: widget.child),
        ),
        if (!visible)
          Scaffold(
            body: SafeArea(
              child: !_active
                  ? const SizedBox.shrink()
                  : Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Icon(Icons.lock_outline, size: 32),
                              const SizedBox(height: 16),
                              Text(
                                'Unlock MoneyTrack',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (_state == null)
                                TextButton(
                                  onPressed: refresh,
                                  child: const Text('Check security status'),
                                ),
                              if (_state?['locked'] == true) ...[
                                _pinField(
                                  _pin,
                                  'PIN',
                                  submitted: (_) => _unlock(false),
                                ),
                                if (_message != null) Text(_message!),
                                FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _unlock(false),
                                  child: const Text('Unlock'),
                                ),
                                if (_state?['bio'] == true &&
                                    _state?['available'] == true)
                                  OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _unlock(true),
                                    child: const Text('Use biometrics'),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
      ],
    );
  }
}

Widget _pinField(
  TextEditingController controller,
  String label, {
  ValueChanged<String>? submitted,
}) => TextField(
  controller: controller,
  obscureText: true,
  autocorrect: false,
  enableSuggestions: false,
  keyboardType: TextInputType.number,
  inputFormatters: [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(12),
  ],
  decoration: InputDecoration(labelText: label),
  onSubmitted: submitted,
);

class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key, required this.refreshGate});
  final Future<void> Function() refreshGate;

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  Map<String, Object?>? _state;
  int _minutes = 0;
  bool _bio = false;
  bool _busy = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _perform('state');
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _perform(String method, [Object? data]) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final state = await _call(method, data);
      if (!mounted) return;
      setState(() {
        _state = state;
        _minutes = state['minutes'] as int;
        _bio = state['bio'] == true && state['available'] == true;
        if (method == 'configure') _message = 'Security settings saved.';
      });
      await widget.refreshGate();
    } on PlatformException {
      if (mounted) {
        setState(
          () => _message =
              'Security settings could not be changed. Check your PIN and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save(bool disable) {
    final enabled = _state?['enabled'] == true;
    final pin = _next.text;
    final changePin = !enabled || pin.isNotEmpty || _repeat.text.isNotEmpty;
    if ((enabled && !validPin(_current.text)) ||
        (!disable && changePin && (!validPin(pin) || pin != _repeat.text))) {
      setState(
        () => _message =
            'Enter the current PIN when required. New PINs must match and contain 6–12 digits.',
      );
      return;
    }
    final data = {
      'current': _current.text,
      'next': changePin ? pin : null,
      'minutes': _minutes,
      'bio': _bio,
      'disable': disable,
    };
    _current.clear();
    _next.clear();
    _repeat.clear();
    _perform('configure', data);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _state?['enabled'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_message != null) Text(_message!),
            if (_state == null)
              TextButton(
                onPressed: _busy ? null : () => _perform('state'),
                child: const Text('Reload security settings'),
              )
            else ...[
              if (enabled) _pinField(_current, 'Current PIN'),
              _pinField(_next, enabled ? 'New PIN (optional)' : 'New PIN'),
              _pinField(_repeat, 'Confirm new PIN'),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _minutes,
                decoration: const InputDecoration(
                  labelText: 'Lock after leaving the app',
                ),
                items: [
                  for (final minutes in [0, 1, 5, 15])
                    DropdownMenuItem(
                      value: minutes,
                      child: Text(
                        minutes == 0 ? 'Immediately' : '$minutes min',
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _minutes = value!),
              ),
              SwitchListTile(
                title: const Text('Allow biometric unlock'),
                subtitle: _state?['available'] == true
                    ? null
                    : const Text(
                        'Requires an enrolled strong biometric on Android 11 or later.',
                      ),
                value: _bio,
                onChanged: _busy || _state?['available'] != true
                    ? null
                    : (value) => setState(() => _bio = value),
              ),
              FilledButton(
                onPressed: _busy ? null : () => _save(false),
                child: const Text('Save'),
              ),
              if (enabled) ...[
                OutlinedButton(
                  onPressed: _busy ? null : () => _perform('lock'),
                  child: const Text('Lock now'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _save(true),
                  child: const Text('Turn off app lock'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

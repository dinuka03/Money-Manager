import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('moneytrack/updates');
const _abis = {'armeabi-v7a': 1000, 'arm64-v8a': 2000};

typedef AvailableUpdate = ({
  String tag,
  String asset,
  int code,
  String? digest,
});

AvailableUpdate? selectRelease(
  Map<String, Object?> release,
  int installed,
  List<String> supported,
) {
  final tag = release['tag_name'];
  if (tag is! String ||
      release['draft'] == true ||
      release['prerelease'] == true) {
    return null;
  }
  final match = RegExp(r'^v\d+\.\d+\.\d+\+([1-9]\d{0,2})$').firstMatch(tag);
  if (match == null) return null;
  final base = int.parse(match[1]!);
  if (base <= installed % 1000) return null;
  final available = (release['assets'] as List? ?? []).whereType<Map>();
  final installedOffset = installed - installed % 1000;
  for (final abi in supported) {
    final offset = _abis[abi];
    if (offset == null || (installedOffset != 0 && installedOffset != offset)) {
      continue;
    }
    final asset = 'MoneyTrack-$abi.apk';
    for (final item in available) {
      if (item['name'] != asset || item['state'] != 'uploaded') continue;
      final value = item['digest'];
      final digest = value is String
          ? RegExp(r'^sha256:([a-f0-9]{64})$').firstMatch(value)?.group(1)
          : null;
      return (tag: tag, asset: asset, code: base + offset, digest: digest);
    }
  }
  return null;
}

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  bool loading = false;
  String message = 'Check GitHub for a newer MoneyTrack release.';
  AvailableUpdate? update;
  bool verified = false;

  Future<void> check() async {
    setState(() {
      loading = true;
      update = null;
      verified = false;
    });
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final installed = await _channel.invokeMapMethod<String, Object?>(
        'installed',
      );
      if (installed == null) {
        throw const FormatException('No package information');
      }
      final request = await client.getUrl(
        Uri.https(
          'api.github.com',
          '/repos/dinuka03/Money-Manager/releases/latest',
        ),
      );
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      if (response.statusCode == HttpStatus.notFound) {
        if (mounted) message = 'No public release is available.';
        return;
      }
      if (response.statusCode != HttpStatus.ok) {
        throw const FormatException('Could not read GitHub releases');
      }
      final body = await _releaseBody(
        response,
      ).timeout(const Duration(seconds: 12));
      final match = selectRelease(
        jsonDecode(body) as Map<String, Object?>,
        installed['code'] as int,
        (installed['abis'] as List).cast<String>(),
      );
      if (mounted) {
        update = match;
        message = match == null
            ? 'No newer compatible release was found.'
            : '${match.tag} is available. Compatible APK: ${match.asset}.';
      }
    } catch (_) {
      if (mounted) message = 'Could not check for updates. Try again later.';
    } finally {
      client.close(force: true);
      if (mounted) setState(() => loading = false);
    }
  }

  Future<String> _releaseBody(HttpClientResponse response) async {
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 1024 * 1024) {
        throw const FormatException('Release metadata is too large');
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  Future<void> verify(AvailableUpdate release) async {
    if (release.digest == null) return;
    setState(() {
      loading = true;
      verified = false;
    });
    try {
      if (await _channel.invokeMethod<bool>('installAllowed') != true) {
        if (!mounted) return;
        final open = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Android installation permission'),
            content: const Text(
              'Allow MoneyTrack to open the Android installer for a verified update.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Open settings'),
              ),
            ],
          ),
        );
        if (open == true) await _channel.invokeMethod<void>('installSettings');
        return;
      }
      final accepted = await _channel.invokeMethod<bool>('verifyApk', {
        'code': release.code,
        'digest': release.digest,
      });
      if (mounted && accepted == true) {
        verified = true;
        message = 'APK verified. Open Android installer to approve the update.';
      }
    } on PlatformException catch (error) {
      if (mounted) message = error.message ?? 'Could not verify this APK.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> install() async {
    setState(() => loading = true);
    try {
      await _channel.invokeMethod<void>('launchInstaller');
      if (mounted) {
        verified = false;
        message =
            'Android installer opened. Confirm there to apply the update.';
      }
    } on PlatformException catch (error) {
      if (mounted) {
        message = error.message ?? 'Could not open the Android installer.';
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> review(String tag) async {
    try {
      await _channel.invokeMethod<void>('review', tag);
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the release page.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Software update')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(message),
        const SizedBox(height: 12),
        if (loading) const LinearProgressIndicator(),
        FilledButton(
          onPressed: loading ? null : check,
          child: const Text('Check for updates'),
        ),
        if (update case final release?) ...[
          OutlinedButton(
            onPressed: loading ? null : () => review(release.tag),
            child: const Text('Review GitHub release'),
          ),
          if (release.digest != null)
            OutlinedButton(
              onPressed: loading ? null : () => verify(release),
              child: const Text('Verify downloaded APK'),
            ),
          if (verified)
            FilledButton(
              onPressed: loading ? null : install,
              child: const Text('Open Android installer'),
            ),
        ],
      ],
    ),
  );
}

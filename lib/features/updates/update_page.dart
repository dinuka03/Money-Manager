import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('moneytrack/updates');
const _abis = {'armeabi-v7a': 1000, 'arm64-v8a': 2000};

({String tag, String asset, int code})? selectRelease(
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
    if (available.any(
      (item) => item['name'] == asset && item['state'] == 'uploaded',
    )) {
      return (tag: tag, asset: asset, code: base + offset);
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
  ({String tag, String asset, int code})? update;

  Future<void> check() async {
    setState(() {
      loading = true;
      update = null;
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
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 12));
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
        if (update case final release?)
          OutlinedButton(
            onPressed: () => review(release.tag),
            child: const Text('Review GitHub release'),
          ),
      ],
    ),
  );
}

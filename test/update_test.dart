import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/updates/update_page.dart';

void main() {
  const release = <String, Object?>{
    'tag_name': 'v1.0.0+5',
    'assets': [
      {'name': 'MoneyTrack-arm64-v8a.apk', 'state': 'uploaded'},
      {'name': 'MoneyTrack-armeabi-v7a.apk', 'state': 'uploaded'},
    ],
  };

  test(
    'updates preserve the installed split and prefer native ABI for debug',
    () {
      const supported = ['arm64-v8a', 'armeabi-v7a'];
      expect(selectRelease(release, 1004, supported)?.code, 1005);
      expect(
        selectRelease(release, 2004, supported)?.asset,
        'MoneyTrack-arm64-v8a.apk',
      );
      expect(selectRelease(release, 4, supported)?.code, 2005);
    },
  );

  test('missing, outdated and prerelease assets are ignored', () {
    expect(selectRelease(release, 2005, ['arm64-v8a']), isNull);
    expect(selectRelease(release, 4, ['x86_64']), isNull);
    expect(
      selectRelease({...release, 'prerelease': true}, 1004, ['armeabi-v7a']),
      isNull,
    );
    expect(
      selectRelease({...release, 'assets': []}, 1004, ['armeabi-v7a']),
      isNull,
    );
  });

  test('only SHA-256 release asset digests enable APK verification', () {
    final hash = List.filled(64, 'a').join();
    Map<String, Object?> withDigest(String digest) => {
      'tag_name': 'v1.0.0+8',
      'assets': [
        {
          'name': 'MoneyTrack-arm64-v8a.apk',
          'state': 'uploaded',
          'digest': digest,
        },
      ],
    };
    expect(
      selectRelease(withDigest('sha256:$hash'), 2007, ['arm64-v8a'])?.digest,
      hash,
    );
    expect(
      selectRelease(withDigest('sha256:abc'), 2007, ['arm64-v8a'])?.digest,
      isNull,
    );
  });
}

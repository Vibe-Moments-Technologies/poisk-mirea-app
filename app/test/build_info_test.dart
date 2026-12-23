import 'package:flutter_test/flutter_test.dart';
import 'package:mirea_career/data/build_info.dart';

void main() {
  final stable = <String, dynamic>{
    'channel': 'stable',
    'prerelease': false,
    'version': '26.0.0',
    'build': 200,
    'download_url': 'https://github.com/${BuildInfo.repo}/releases/tag/v26.0.0',
  };
  test('only newer stable builds produce an update', () {
    expect(StableUpdate.parse(stable, installedBuild: 100)?.build, 200);
    expect(StableUpdate.parse(stable, installedBuild: 200), isNull);
    expect(StableUpdate.parse(stable, installedBuild: 300), isNull);
    expect(
      StableUpdate.parse({...stable, 'channel': 'dev'}, installedBuild: 100),
      isNull,
    );
    expect(
      StableUpdate.parse({...stable, 'prerelease': true}, installedBuild: 100),
      isNull,
    );
    expect(
      StableUpdate.parse({
        ...stable,
        'download_url': 'https://example.com/app.apk',
      }, installedBuild: 100),
      isNull,
    );
  });
}

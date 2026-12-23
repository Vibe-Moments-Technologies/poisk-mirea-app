/// CI injects these from the same manifest used for APK, IPA and Pages.
class BuildInfo {
  static const version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: 'local',
  );
  static const build = int.fromEnvironment('APP_BUILD', defaultValue: 1);
  static const channel = String.fromEnvironment(
    'APP_CHANNEL',
    defaultValue: 'local',
  );
  static const commit = String.fromEnvironment(
    'APP_COMMIT',
    defaultValue: 'local',
  );
  static const repo = 'Vibe-Moments-Technologies/poisk-mirea-app';
  static const stableFeed =
      'https://vibe-moments-technologies.github.io/poisk-mirea-app/version.json';
}

class StableUpdate {
  const StableUpdate(this.version, this.build, this.url);
  final String version;
  final int build;
  final Uri url;
  static StableUpdate? parse(
    Map<String, dynamic> json, {
    required int installedBuild,
  }) {
    if (json['channel'] != 'stable' || json['prerelease'] == true) return null;
    final build = json['build'];
    final version = json['version'];
    final url = Uri.tryParse(json['download_url'] as String? ?? '');
    if (build is! int ||
        build <= installedBuild ||
        version is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
        url == null ||
        url.scheme != 'https' ||
        url.host != 'github.com' ||
        !url.path.startsWith('/${BuildInfo.repo}/releases/')) {
      return null;
    }
    return StableUpdate(version, build, url);
  }
}

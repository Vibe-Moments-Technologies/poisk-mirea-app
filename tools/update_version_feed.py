#!/usr/bin/env python3
"""Generate catalogs from a published build manifest; preserve other channels/files."""
import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import quote

CHANNEL_ORDER = ['stable', 'rc', 'beta', 'dev', 'preview']
APP_NAME = 'Поиск МИРЭА'
PACKAGE = 'ru.mirea.poisk'


def read_json(path, default=None):
    return json.loads(path.read_text(encoding='utf-8')) if path.exists() else default


def merge_channel(previous, entry):
    apps = {}
    for app in previous:
        channel = app.get('channel')
        if channel == 'dev' and entry['channel'] == 'preview':
            channel = 'preview'
        elif channel == 'preview':
            channel = 'dev'
        if channel in CHANNEL_ORDER:
            apps[channel] = {**app, 'channel': channel}
    old = apps.get(entry['channel'])
    old_build = int(old.get('versionCode', old.get('build', 0))) if old else 0
    if old_build > entry['build']:
        raise ValueError('Refusing to replace a newer catalog build')
    apps[entry['channel']] = entry
    return [apps[c] for c in CHANNEL_ORDER if c in apps]


def generate(manifest, repo, out_dir):
    version, channel = manifest['version'], manifest['channel']
    build = int(manifest['build_id'])
    if channel not in CHANNEL_ORDER or not 0 < build <= 2147483647:
        raise ValueError('Unsupported publication channel/build')
    assets = {Path(a['name']).suffix: a for a in manifest['assets']}
    if not {'.apk', '.ipa'} <= assets.keys():
        raise ValueError('Both mobile artifacts are required')
    tag = 'preview' if channel == 'dev' else 'v' + version
    urls = {ext: f"https://github.com/{repo}/releases/download/{quote(tag, safe='')}/{quote(a['name'], safe='')}"
            for ext, a in assets.items()}
    now = datetime.now(timezone.utc).isoformat()
    suffix = {'stable': '', 'beta': ' (Beta)', 'rc': ' (RC)', 'dev': ' (Dev)'}[channel]
    common = dict(name=APP_NAME + suffix, developerName='Vibe Moments Technologies',
                  localizedDescription='События, карьерные возможности и опросы для студентов РТУ МИРЭА.',
                  iconURL=f'https://raw.githubusercontent.com/{repo}/main/app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
                  version=version, versionDate=now, channel=channel, build=build,
                  commitSHA=manifest['commit_sha'], tintColor='0A84FF')
    out_dir.mkdir(parents=True, exist_ok=True)
    sources = [('apps.json', '.ipa', dict(bundleIdentifier=PACKAGE)),
               ('apps-android.json', '.apk', dict(packageName=PACKAGE, versionCode=build))]
    for filename, ext, identity in sources:
        previous = read_json(out_dir / filename, {'apps': []})
        entry = dict(common, **identity, channel='preview' if ext == '.apk' and channel == 'dev' else channel,
                     downloadURL=urls[ext], size=assets[ext]['size'], sha256=assets[ext]['sha256'])
        source = dict(name=APP_NAME, identifier='poisk-mirea' + ('-android' if ext == '.apk' else ''),
                      sourceURL=f'https://raw.githubusercontent.com/{repo}/gh-pages/{filename}',
                      apps=merge_channel(previous['apps'], entry))
        if ext == '.apk':
            source.update(schemaVersion=1, platform='android')
        (out_dir / filename).write_text(json.dumps(source, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    # Alias for existing subscriptions; always contains all channels.
    (out_dir / 'apps-beta.json').write_bytes((out_dir / 'apps.json').read_bytes())
    if channel != 'dev':
        feed_file = out_dir / ('version.json' if channel == 'stable' else 'beta.json')
        old = read_json(feed_file, {})
        if int(old.get('build', 0)) > build:
            raise ValueError('Refusing to roll back an update feed')
        feed = dict(version=version, build=build, channel=channel, prerelease=channel != 'stable',
                    critical=False, min_supported_build=1, updated_at=now,
                    commit_sha=manifest['commit_sha'],
                    download_url=f'https://github.com/{repo}/releases/tag/{tag}',
                    apk_url=urls['.apk'], ipa_url=urls['.ipa'],
                    changelog_url=f'https://github.com/{repo}/blob/{manifest["commit_sha"]}/changelogs/v{version.split("-")[0]}.md')
        feed_file.write_text(json.dumps(feed, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (out_dir / '.nojekyll').touch()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--manifest', required=True)
    parser.add_argument('--repo', required=True)
    parser.add_argument('--out-dir', required=True)
    args = parser.parse_args()
    generate(read_json(Path(args.manifest)), args.repo, Path(args.out_dir))


if __name__ == '__main__':
    main()

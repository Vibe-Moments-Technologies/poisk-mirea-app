#!/usr/bin/env python3
"""Activate the exact published stable build without compiling new binaries."""
import argparse
import json
import subprocess
from pathlib import Path
import update_version_feed


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--version', required=True)
    p.add_argument('--repo', required=True)
    p.add_argument('--out-dir', required=True)
    args = p.parse_args()
    # A manifest is downloaded from an immutable published release, never fabricated.
    subprocess.run(['gh', 'release', 'download', 'v' + args.version, '--repo', args.repo,
                    '--pattern', 'release-manifest.json', '--dir', '.activation', '--clobber'], check=True)
    manifest = json.loads(Path('.activation/release-manifest.json').read_text(encoding='utf-8'))
    if manifest['channel'] != 'stable' or manifest['version'] != args.version:
        raise ValueError('Manifest does not describe the selected stable release')
    update_version_feed.generate(manifest, args.repo, Path(args.out_dir))


if __name__ == '__main__':
    main()

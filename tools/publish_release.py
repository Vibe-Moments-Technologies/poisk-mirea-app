#!/usr/bin/env python3
"""
tools/publish_release.py — публикация релиза с артефактами Android и iOS.

Схема из krasava-app, адаптирована под Flutter (APK/AAB + IPA).

Что делает:
  * stable  — создаёт/обновляет релиз по тегу, прикладывает APK, AAB и IPA;
  * beta/rc — то же, но помечает prerelease;
  * dev     — обновляет ОДИН rolling-релиз `preview` (артефакты заменяются,
              релизы не плодятся при каждом push в main).

Релиз-ноты генерируются из коммитов между предыдущим тегом и текущим, если
CHANGELOG.md для версии не найден.
"""

from __future__ import annotations

import hashlib
import json
import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass


def run(cmd: list[str], check: bool = True, capture: bool = True) -> str:
    result = subprocess.run(cmd, text=True, capture_output=capture)
    if check and result.returncode != 0:
        sys.exit(f"command failed: {' '.join(cmd)}\n{result.stderr}")
    return (result.stdout or "").strip()


def gh(*args: str, check: bool = True) -> str:
    return run(["gh", *args], check=check)


def upload_asset(tag: str, asset: str, repo: str, attempts: int = 3) -> None:
    """Загрузить ассет с повтором.

    Хранилище ассетов GitHub — Azure Blob, и при замене крупного файла
    (`--clobber`: сначала удаление, потом заливка) оно регулярно отвечает
    `BlobNotFound`. Сборка при этом успешна, падал только релиз, и
    артефактов не было ни на каком устройстве. Транзиент — повторяем.
    """
    last = ""
    for attempt in range(1, attempts + 1):
        result = subprocess.run(
            ["gh", "release", "upload", tag, asset, "--clobber", "--repo", repo],
            text=True,
            capture_output=True,
        )
        if result.returncode == 0:
            return
        last = (result.stderr or result.stdout or "").strip()
        print(f"  upload {Path(asset).name}: попытка {attempt}/{attempts} — {last}")
        if attempt < attempts:
            time.sleep(5 * attempt)
    sys.exit(f"не удалось загрузить {asset} после {attempts} попыток:\n{last}")


def prune_stale_assets(tag: str, assets: list[str], repo: str) -> None:
    """Убрать ассеты прежних имён из rolling-релиза.

    После ребрендинга («Карьера РТУ МИРЭА» → «Поиск МИРЭА») файлы
    называются poisk-mirea-*.apk/.ipa вместо kariera-mirea-*. Без чистки
    в релизе `preview` лежали бы ОБА набора: пользователь качал бы
    устаревшую сборку под старым именем.

    Удаляем только те типы, что пришли в этой публикации (.apk/.aab/.ipa),
    и только не совпадающие с новыми именами — прочие файлы релиза
    (например, примечания) не трогаем. Сбой чистки не валит публикацию.
    """
    import json

    fresh = {Path(a).name for a in assets}
    exts = {Path(a).suffix for a in assets}
    listing = run(
        ["gh", "release", "view", tag, "--repo", repo, "--json", "assets"],
        check=False,
    )
    if not listing:
        return
    try:
        names = [a["name"] for a in json.loads(listing).get("assets", [])]
    except (ValueError, KeyError, TypeError):
        return
    stale = [n for n in names if n not in fresh and Path(n).suffix in exts]
    for name in stale:
        run(
            ["gh", "release", "delete-asset", tag, name, "--repo", repo, "--yes"],
            check=False,
        )
        print(f"  удалён устаревший ассет: {name}")


def release_notes(version: str, prev_tag: str | None) -> str:
    """Список изменений: из CHANGELOG.md, иначе из коммитов."""
    detailed = Path('changelogs') / ('v' + version.split('-')[0] + '.md')
    if detailed.exists():
        return detailed.read_text(encoding='utf-8').strip()
    changelog = Path("CHANGELOG.md")
    if changelog.exists():
        content = changelog.read_text(encoding="utf-8")
        marker = f"## [{version}]"
        if marker in content:
            body = content.split(marker, 1)[1]
            body = body.split("\n## [", 1)[0]
            return f"## {version}\n{body.strip()}"

    if prev_tag:
        commits = run(
            ["git", "log", f"{prev_tag}..HEAD", "--pretty=format:- %s (%h)"], check=False
        )
        if commits:
            return f"Изменения с {prev_tag}:\n\n{commits}"

    return f"Сборка {version}"


def main() -> None:
    p = argparse.ArgumentParser(description="Публикация релиза «Поиск МИРЭА»")
    p.add_argument("--channel", required=True, choices=["stable", "beta", "rc", "dev"])
    p.add_argument("--version", required=True)
    p.add_argument("--build-number", required=True)
    p.add_argument("--commit-sha", default="")
    p.add_argument("--apk", default=None)
    p.add_argument("--aab", default=None)
    p.add_argument("--ipa", default=None)
    p.add_argument("--prev-tag", default=None)
    p.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", ""))
    args = p.parse_args()

    assets = [a for a in (args.apk, args.aab, args.ipa) if a and Path(a).is_file()]
    if not args.apk or not args.ipa or not all(Path(a).is_file() for a in (args.apk, args.ipa)):
        sys.exit("Publication requires both APK and IPA from the same build")
    if not assets:
        sys.exit("no artifacts found to publish")

    manifest = {
        "version": args.version, "channel": args.channel, "build_id": args.build_number,
        "commit_sha": args.commit_sha,
        "assets": [{"name": Path(asset).name, "size": Path(asset).stat().st_size,
          "sha256": hashlib.sha256(Path(asset).read_bytes()).hexdigest()} for asset in assets],
    }
    Path("release-manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    assets.append("release-manifest.json")

    # dev-сборки живут в одном rolling-релизе `preview`:
    # иначе каждый push в main плодил бы релизы
    if args.channel == "dev":
        tag = "preview"
        title = f"Preview {args.version}"
        notes = f"Rolling dev build {args.version} (build {args.build_number})"
        prerelease = True
    else:
        tag = f"v{args.version}"
        title = f"Поиск МИРЭА {args.version}"
        notes = release_notes(args.version, args.prev_tag)
        prerelease = args.channel != "stable"

    notes += (
        f"\n\n---\n"
        f"**Сборка:** `{args.build_number}`"
        + (f"  \n**Коммит:** `{args.commit_sha}`" if args.commit_sha else "")
        + f"\n**Канал:** `{args.channel}`\n"
    )

    notes_file = Path("release_notes.md")
    notes_file.write_text(notes, encoding="utf-8")

    probe = subprocess.run(["gh", "api", f"repos/{args.repo}/releases/tags/{tag}"], text=True, capture_output=True)
    if probe.returncode and '404' not in probe.stderr and '404' not in probe.stdout:
        sys.exit(f"Cannot determine whether release exists: {probe.stderr}")
    exists = probe.returncode == 0

    if exists and args.channel != "dev":
        sys.exit(f"Release {tag} already exists; stable/beta/rc are immutable")

    if exists:
        print(f"release {tag} exists - uploading assets (replacing)")
        for asset in assets:
            # --clobber: rolling-preview перезаписывает старые файлы,
            # иначе gh откажется загружать одноимённый ассет
            upload_asset(tag, asset, args.repo)
        prune_stale_assets(tag, assets, args.repo)
        gh(
            "release", "edit", tag,
            "--title", title, "--notes-file", str(notes_file), "--repo", args.repo,
            "--prerelease" if prerelease else "--latest",
        )
    else:
        print(f"creating release {tag}")
        flags = ["--prerelease"] if prerelease else ["--latest"]
        flags += ["--target", args.commit_sha] if args.channel == "dev" else ["--verify-tag"]
        gh(
            "release", "create", tag,
            "--title", title, "--notes-file", str(notes_file), "--repo", args.repo,
            *flags,
            *assets,
        )

    if args.channel == 'dev':
        gh('api', '-X', 'PATCH', f'repos/{args.repo}/git/refs/tags/preview',
           '-f', f'sha={args.commit_sha}', '-F', 'force=true')

    url = gh("release", "view", tag, "--repo", args.repo, "--json", "url",
             "--jq", ".url", check=False)
    print(f"\nRelease: {url or tag}")
    print(f"Assets : {', '.join(Path(a).name for a in assets)}")




if __name__ == "__main__":
    main()

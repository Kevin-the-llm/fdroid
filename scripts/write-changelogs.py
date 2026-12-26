#!/usr/bin/env python3
"""Writes the "What's new" text of each APK in repo/ for `fdroid update`.

The text is the version's section in the app repo's CHANGELOG.md, which
release-please writes. Run it after fetch-apks.sh. Needs GH_TOKEN and the
fdroidserver package.

    GH_TOKEN=... scripts/write-changelogs.py
"""
import html
import re
import subprocess
from pathlib import Path

import yaml
from fdroidserver.common import get_apk_id

LOCALE = "en-US"
# fdroidserver cuts the text here, which could be in the middle of a word.
MAXIMUM_TEXT_LENGTH = 500


def repository_from_url(source_url):
    """Returns owner/name from https://github.com/owner/name."""
    return source_url.removeprefix("https://github.com/")


def download_changelog(source_repository):
    """Returns the CHANGELOG.md on the repo's main branch."""
    command = [
        "gh", "api", f"repos/{source_repository}/contents/CHANGELOG.md?ref=main",
        "-H", "Accept: application/vnd.github.raw+json",
    ]
    result = subprocess.run(command, check=True, capture_output=True, text=True)
    return result.stdout


def heading_version(line):
    """Returns 1.2.3 from "## [1.2.3](link) (date)" or "## 1.2.3 (date)"."""
    match = re.match(r"## \[?(\d+\.\d+\.\d+)\b", line)
    if match is None:
        return None
    return match.group(1)


def section_lines(changelog, version):
    """Returns the lines under the version's heading."""
    lines = []
    in_section = False
    for line in changelog.splitlines():
        found_version = heading_version(line)
        if found_version is not None:
            in_section = found_version == version
        elif in_section:
            lines.append(line)
    return lines


def plain_entry(line):
    """Turns one changelog bullet into plain text, without links or scope."""
    text = line[2:].strip()
    # release-please ends an entry with " ([#12](link)) ([abc1234](link))".
    text = text.split(" ([")[0]
    text = re.sub(r"^\*\*[^*]+:\*\* ", "", text)
    text = html.unescape(text)
    return text[:1].upper() + text[1:]


def is_app_change(line):
    """True for a changelog bullet, unless it is about a dependency update."""
    if line.startswith("* **deps:**"):
        return False
    return line.startswith("* ")


def whats_new_text(changelog, version):
    """Returns the version's entries as "- " lines that fit F-Droid's limit."""
    text = ""
    for line in section_lines(changelog, version):
        if not is_app_change(line):
            continue
        longer_text = f"{text}- {plain_entry(line)}\n"
        if len(longer_text) > MAXIMUM_TEXT_LENGTH:
            break
        text = longer_text
    return text


def write_changelog(metadata_directory, package, version_code, text):
    """Writes the text where `fdroid update` looks for this version's changes."""
    changelog_directory = metadata_directory / package / LOCALE / "changelogs"
    changelog_directory.mkdir(parents=True, exist_ok=True)
    (changelog_directory / f"{version_code}.txt").write_text(text)


def set_current_version(metadata_file, version_code, version_name):
    """Makes this the version F-Droid suggests, unless a newer one is set."""
    metadata = yaml.safe_load(metadata_file.read_text())
    if version_code <= metadata.get("CurrentVersionCode", 0):
        return
    metadata["CurrentVersion"] = version_name
    metadata["CurrentVersionCode"] = version_code
    save_metadata(metadata_file, metadata)


def add_build_entry(metadata_file, version_code, version_name):
    """Lists the version in the app's metadata file.

    Without a Builds entry, fdroidserver leaves the text out of the index.
    """
    metadata = yaml.safe_load(metadata_file.read_text())
    build_entry = {
        "versionName": version_name,
        "versionCode": version_code,
        "commit": f"v{version_name}",
    }
    metadata.setdefault("Builds", []).append(build_entry)
    save_metadata(metadata_file, metadata)


def save_metadata(metadata_file, metadata):
    """Writes the app's metadata file, keeping the order of its fields."""
    metadata_file.write_text(yaml.safe_dump(metadata, sort_keys=False, allow_unicode=True))


def process_apk(apk_file, metadata_directory):
    """Adds the "What's new" text for one APK, when its changelog has one."""
    package, version_code, version_name = get_apk_id(str(apk_file))
    metadata_file = metadata_directory / f"{package}.yml"
    metadata = yaml.safe_load(metadata_file.read_text())
    source_repository = repository_from_url(metadata["SourceCode"])

    # Before the text: a new version without one must still be the suggested one.
    set_current_version(metadata_file, version_code, version_name)

    # A missing text must not keep a new version, maybe a fix, from the store.
    try:
        changelog = download_changelog(source_repository)
    except subprocess.CalledProcessError as error:
        print(f"::warning::No CHANGELOG.md from {source_repository}: {error.stderr.strip()}")
        return
    text = whats_new_text(changelog, version_name)
    if not text:
        print(f"::warning::{source_repository} has no changelog entries for {version_name}.")
        return

    write_changelog(metadata_directory, package, version_code, text)
    add_build_entry(metadata_file, version_code, version_name)
    print(f"{package} {version_name} ({version_code}):\n{text}")


def main():
    """Handles every APK that fetch-apks.sh put in repo/."""
    for apk_file in sorted(Path("repo").glob("*.apk")):
        process_apk(apk_file, Path("metadata"))


if __name__ == "__main__":
    main()

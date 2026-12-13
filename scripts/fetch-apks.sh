#!/usr/bin/env bash
# fetch-apks.sh -- downloads the APK of the pinned release of each app into
# repo/. The pin is CurrentVersion and CurrentVersionCode in
# metadata/<package>.yml; the app repo is its SourceCode. Each APK must match
# the .sha256 file published beside it, have SLSA build provenance from its
# own repo's release on main, and carry the pinned package and versionCode.
#
#   GH_TOKEN=... scripts/fetch-apks.sh
set -euo pipefail

signer_workflow="kevin-the-llm/.github/.github/workflows/attest-files.yml"

# Prints the value of one top-level field of a metadata file.
metadata_field() {
  local metadata_file="$1"
  local field_name="$2"
  grep -m1 "^$field_name: " "$metadata_file" | cut -d' ' -f2-
}

# Prints owner/name from a SourceCode URL like https://github.com/owner/name.
repository_from_url() {
  local source_url="$1"
  echo "${source_url#https://github.com/}"
}

# Downloads one release into its own folder, so each APK is checked against
# the repo it came from.
download_release() {
  local source_repository="$1"
  local release_tag="$2"
  local download_directory="$3"
  mkdir -p "$download_directory"
  gh release download "$release_tag" --repo "$source_repository" --dir "$download_directory" \
    --pattern '*.apk' --pattern '*.apk.sha256' --clobber
}

# Checks each APK against the .sha256 file its release published.
check_checksums() {
  local download_directory="$1"
  local checksum_file
  for checksum_file in "$download_directory"/*.apk.sha256; do
    [ -e "$checksum_file" ] || continue
    (cd "$download_directory" && sha256sum -c "$(basename "$checksum_file")")
    rm "$checksum_file"
  done
}

# Stops the run unless the APK was built by its repo's release workflow on
# main, on a GitHub-hosted runner, and signed by the shared attest workflow.
check_provenance() {
  local apk_file="$1"
  local source_repository="$2"
  gh attestation verify "$apk_file" \
    --repo "$source_repository" \
    --signer-workflow "$signer_workflow" \
    --source-ref refs/heads/main \
    --deny-self-hosted-runners > /dev/null
  echo "Provenance OK: $(basename "$apk_file") from $source_repository"
}

# Prints the first line of `aapt2 dump badging`, which holds the APK's
# package name and versionCode. aapt2 comes with the runner's Android SDK.
apk_badging() {
  local apk_file="$1"
  local newest_aapt2
  newest_aapt2=$(ls "$ANDROID_HOME"/build-tools/*/aapt2 | sort -V | tail -1)
  "$newest_aapt2" dump badging "$apk_file" | head -1
}

# Stops the run unless the APK is the pinned package and versionCode.
check_pinned_version() {
  local apk_file="$1"
  local expected_package="$2"
  local expected_version_code="$3"
  local badging apk_package apk_version_code
  badging=$(apk_badging "$apk_file")
  apk_package=$(sed -E "s/.* name='([^']+)'.*/\1/" <<<"$badging")
  apk_version_code=$(sed -E "s/.* versionCode='([0-9]+)'.*/\1/" <<<"$badging")
  if [ "$apk_package" != "$expected_package" ]; then
    echo "$(basename "$apk_file") is $apk_package, not $expected_package." >&2
    exit 1
  fi
  if [ "$apk_version_code" != "$expected_version_code" ]; then
    echo "$(basename "$apk_file") has versionCode $apk_version_code, but the pin is $expected_version_code." >&2
    exit 1
  fi
  echo "Pin OK: $expected_package versionCode $expected_version_code"
}

# Downloads and checks the pinned APK of one app, then moves it into repo/.
fetch_one_app() {
  local metadata_file="$1"
  local package current_version current_version_code source_repository
  package=$(basename "$metadata_file" .yml)
  current_version=$(metadata_field "$metadata_file" CurrentVersion)
  current_version_code=$(metadata_field "$metadata_file" CurrentVersionCode)
  source_repository=$(repository_from_url "$(metadata_field "$metadata_file" SourceCode)")
  if [ -z "$current_version" ] || [ -z "$current_version_code" ]; then
    echo "$metadata_file has no CurrentVersion / CurrentVersionCode." >&2
    exit 1
  fi

  local download_directory="downloads/$package"
  download_release "$source_repository" "v$current_version" "$download_directory"
  check_checksums "$download_directory"
  local apk_file
  for apk_file in "$download_directory"/*.apk; do
    [ -e "$apk_file" ] || continue
    check_provenance "$apk_file" "$source_repository"
    check_pinned_version "$apk_file" "$package" "$current_version_code"
    mv "$apk_file" repo/
  done
}

main() {
  mkdir -p repo
  local metadata_file
  for metadata_file in metadata/*.yml; do
    fetch_one_app "$metadata_file"
  done
  ls -l repo
}

main "$@"

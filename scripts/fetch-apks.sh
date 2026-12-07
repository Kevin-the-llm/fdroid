#!/usr/bin/env bash
# fetch-apks.sh -- downloads the APKs of the newest release of each app repo
# into repo/, and checks each against the .sha256 file published beside it.
#
#   GH_TOKEN=... scripts/fetch-apks.sh
set -euo pipefail

source_repositories=(kevin-the-llm/kevin-app kevin-the-llm/kevin-email kevin-the-llm/kevin-texts)

download_newest_release() {
  local source_repository="$1"
  if ! gh release download --repo "$source_repository" --dir repo \
       --pattern '*.apk' --pattern '*.apk.sha256' --clobber; then
    echo "No release with an APK in $source_repository yet; skipped."
  fi
}

check_checksums() {
  local checksum_file
  for checksum_file in repo/*.apk.sha256; do
    [ -e "$checksum_file" ] || continue
    (cd repo && sha256sum -c "$(basename "$checksum_file")")
    rm "$checksum_file"
  done
}

main() {
  mkdir -p repo
  local source_repository
  for source_repository in "${source_repositories[@]}"; do
    download_newest_release "$source_repository"
  done
  check_checksums
  ls -l repo
}

main "$@"

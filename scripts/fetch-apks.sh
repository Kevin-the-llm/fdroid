#!/usr/bin/env bash
# fetch-apks.sh -- downloads the APKs of the two newest releases of each app
# repo into repo/. Each APK must match the .sha256 file published beside it and
# have SLSA build provenance from its own repo's release on main. All of them
# must be signed with the same key.
#
#   GH_TOKEN=... scripts/fetch-apks.sh
set -euo pipefail

source_repositories=(
  kevin-the-llm/kevin-app
  kevin-the-llm/kevin-calendar
  kevin-the-llm/kevin-email
  kevin-the-llm/kevin-maps
  kevin-the-llm/kevin-tasks
  kevin-the-llm/kevin-texts
)
# A phone's copy of the index can be hours old. It still names the version
# before the newest one, so that APK must stay downloadable.
versions_to_keep=2

signer_workflow="kevin-the-llm/.github/.github/workflows/attest-files.yml"

# The Kevin apps share a login only with apps signed with the same key. An app
# with another key would also not install over the version people have.
app_certificate_sha256="bd064f363f3015cf97588cff60d5124cf59c321885b26284335b1b59ca1e3f4f"

# Prints the tags of one repo's newest releases, newest first.
list_newest_tags() {
  local source_repository="$1"
  local all_tags
  all_tags=$(gh api "repos/$source_repository/releases" \
    --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name')
  head -n "$versions_to_keep" <<< "$all_tags"
}

# Downloads one release into its own folder, so each APK is checked against
# the repo it came from. Returns 1 when the release has no APK.
download_release() {
  local source_repository="$1"
  local release_tag="$2"
  local download_directory="$3"
  mkdir -p "$download_directory"
  if ! gh release download "$release_tag" --repo "$source_repository" --dir "$download_directory" \
       --pattern '*.apk' --pattern '*.apk.sha256' --clobber; then
    echo "No APK in $source_repository $release_tag; skipped."
    return 1
  fi
}

# Checks each APK against the .sha256 file its release published.
check_checksums() {
  local download_directory="$1"
  local checksum_file
  for checksum_file in "$download_directory"/*.apk.sha256; do
    [ -e "$checksum_file" ] || continue
    (cd "$download_directory" && sha256sum -c "$(basename "$checksum_file")") || return 1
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
    --deny-self-hosted-runners > /dev/null || return 1
  echo "Provenance OK: $(basename "$apk_file") from $source_repository"
}

# Stops the run unless the APK is signed with the key of the Kevin apps.
check_signing_key() {
  local apk_file="$1"
  local digest_lines
  digest_lines=$(apksigner verify --print-certs "$apk_file" | grep "certificate SHA-256 digest: ") || return 1
  local digest_line
  while read -r digest_line; do
    if [ "${digest_line##* }" != "$app_certificate_sha256" ]; then
      echo "::error::$(basename "$apk_file") is signed with another key: ${digest_line##* }"
      return 1
    fi
  done <<< "$digest_lines"
  echo "Signing key OK: $(basename "$apk_file")"
}

# Runs every check on the APKs of one release. Returns 1 when one fails. The
# explicit returns matter: "set -e" does nothing in a function called from "if".
check_release() {
  local download_directory="$1"
  local source_repository="$2"
  check_checksums "$download_directory" || return 1
  local apk_file
  for apk_file in "$download_directory"/*.apk; do
    [ -e "$apk_file" ] || continue
    check_provenance "$apk_file" "$source_repository" || return 1
    check_signing_key "$apk_file" || return 1
  done
}

# Downloads and checks one repo's newest releases, then moves their APKs into
# repo/. A bad newest release stops the run. A bad older one is only left out,
# so it can't keep a new version from the store.
fetch_one_repository() {
  local source_repository="$1"
  local repository_name
  repository_name=$(basename "$source_repository")
  local release_tags
  release_tags=$(list_newest_tags "$source_repository")
  local newest_tag="${release_tags%%$'\n'*}"
  local release_tag
  for release_tag in $release_tags; do
    local download_directory="downloads/$repository_name/$release_tag"
    if ! download_release "$source_repository" "$release_tag" "$download_directory"; then
      continue
    fi
    if check_release "$download_directory" "$source_repository"; then
      mv "$download_directory"/*.apk repo/
    elif [ "$release_tag" = "$newest_tag" ]; then
      echo "::error::$source_repository $release_tag failed its checks."
      return 1
    else
      echo "::warning::$source_repository $release_tag failed its checks; left out."
    fi
  done
}

main() {
  mkdir -p repo
  local source_repository
  for source_repository in "${source_repositories[@]}"; do
    fetch_one_repository "$source_repository"
  done
  ls -l repo
}

main "$@"

#!/usr/bin/env bash
# fetch-apks.sh -- downloads the APKs of the newest release of each app repo
# into repo/. Each APK must match the .sha256 file published beside it and
# have SLSA build provenance from its own repo's release on main. All of them
# must be signed with the same key.
#
#   GH_TOKEN=... scripts/fetch-apks.sh
set -euo pipefail

source_repositories=(
  kevin-the-llm/kevin-app
  kevin-the-llm/kevin-calendar
  kevin-the-llm/kevin-email
  kevin-the-llm/kevin-texts
)
signer_workflow="kevin-the-llm/.github/.github/workflows/attest-files.yml"

# The Kevin apps share a login only with apps signed with the same key. An app
# with another key would also not install over the version people have.
app_certificate_sha256="bd064f363f3015cf97588cff60d5124cf59c321885b26284335b1b59ca1e3f4f"

# Downloads one repo's newest release into its own folder, so each APK is
# checked against the repo it came from. Returns 1 when there is no APK yet.
download_newest_release() {
  local source_repository="$1"
  local download_directory="$2"
  mkdir -p "$download_directory"
  if ! gh release download --repo "$source_repository" --dir "$download_directory" \
       --pattern '*.apk' --pattern '*.apk.sha256' --clobber; then
    echo "No release with an APK in $source_repository yet; skipped."
    return 1
  fi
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

# Stops the run unless the APK is signed with the key of the Kevin apps.
check_signing_key() {
  local apk_file="$1"
  local digest_lines
  digest_lines=$(apksigner verify --print-certs "$apk_file" | grep "certificate SHA-256 digest: ")
  local digest_line
  while read -r digest_line; do
    if [ "${digest_line##* }" != "$app_certificate_sha256" ]; then
      echo "::error::$(basename "$apk_file") is signed with another key: ${digest_line##* }"
      return 1
    fi
  done <<< "$digest_lines"
  echo "Signing key OK: $(basename "$apk_file")"
}

# Downloads and checks one repo's APKs, then moves them into repo/.
fetch_one_repository() {
  local source_repository="$1"
  local repository_name
  repository_name=$(basename "$source_repository")
  local download_directory="downloads/$repository_name"
  if ! download_newest_release "$source_repository" "$download_directory"; then
    return
  fi
  check_checksums "$download_directory"
  local apk_file
  for apk_file in "$download_directory"/*.apk; do
    [ -e "$apk_file" ] || continue
    check_provenance "$apk_file" "$source_repository"
    check_signing_key "$apk_file"
    mv "$apk_file" repo/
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

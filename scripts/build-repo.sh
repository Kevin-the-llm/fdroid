#!/usr/bin/env bash
# build-repo.sh -- turns the APKs in repo/ into a signed F-Droid repo index.
#
# Needs fdroidserver, and these from the environment (repository secrets):
#   FDROID_KEYSTORE_BASE64    the repo signing keystore (.jks), base64-encoded
#   FDROID_KEYSTORE_PASSWORD  its password
#   FDROID_KEY_ALIAS          the key's alias
#   FDROID_KEY_PASSWORD       the key's password
set -euo pipefail

write_keystore() {
  echo "$FDROID_KEYSTORE_BASE64" | base64 --decode > keystore.jks
  chmod 600 keystore.jks config.yml
}

main() {
  write_keystore
  trap 'rm -f keystore.jks' EXIT
  fdroid update --pretty --delete-unknown
  # The page that GitHub Pages serves at the site root.
  cp site/index.html index.html
}

main "$@"

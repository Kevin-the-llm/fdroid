#!/usr/bin/env bash
# push-pages.sh -- replaces the gh-pages branch with the built site: the
# start page and repo/. One commit with no history, so old APKs do not pile up.
#
#   GH_TOKEN=... scripts/push-pages.sh
set -euo pipefail

site_directory=$(mktemp -d)
cp index.html "$site_directory/"
cp -r repo "$site_directory/repo"
# GitHub Pages must serve the files as they are, without Jekyll.
touch "$site_directory/.nojekyll"

cd "$site_directory"
git init -q -b gh-pages
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A
git commit -q -m "Publish the F-Droid repo"
git push -q --force "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" gh-pages
echo "Published to gh-pages."

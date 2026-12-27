#!/bin/sh
# Release from this machine, without GitHub Actions. The local release gate
# (which runs the test suite) must pass.
#
#   tools/release.sh             check and build only; nothing is uploaded
#   tools/release.sh --publish   tag, publish the release, then update main
#
# main is pushed last because update.json points at the release ZIP.
set -eu

die() { echo "release: $*" >&2; exit 1; }

publish=0
case "${1:-}" in
    '') ;;
    --publish) publish=1 ;;
    *) die "usage: tools/release.sh [--publish]" ;;
esac

cd "$(dirname "$0")/.."

[ -z "$(git status --porcelain --untracked-files=no)" ] ||
    die "commit or stash your changes first"
git fetch -q --tags origin
git merge-base --is-ancestor origin/main HEAD ||
    die "HEAD does not contain origin/main; rebase first"

version=$(sed -n 's/^version=//p' module.prop)
tag="v$version"
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    die "tag $tag already exists; bump the version"
fi

sh tools/release_gate_local.sh
zip="$PWD/dist/Kitsunping.zip"
sh tools/build_zip.sh "$zip"
sha=$(sha256sum "$zip" | cut -d' ' -f1)

notes=$(mktemp)
download=$(mktemp)
trap 'rm -f "$notes" "$download"' EXIT
# Release notes are this version's CHANGELOG section.
awk -v head="## $version - " '
    index($0, head) == 1 { found = 1; next }
    found && /^## / { exit }
    found { print }
' CHANGELOG.md > "$notes"
grep -q '[^[:space:]]' "$notes" || die "CHANGELOG section for $version is empty"
title="Kitsunping $(sed -n "s/^## \($version - .*\)/\1/p" CHANGELOG.md)"
printf '\nSHA-256 (Kitsunping.zip): `%s`\n' "$sha" >> "$notes"

if [ "$publish" -eq 0 ]; then
    echo "--- $title"
    cat "$notes"
    echo "Dry run: nothing uploaded. Add --publish to release $tag."
    exit 0
fi

prerelease=""
case $title in *Beta*) prerelease="--prerelease" ;; esac

git tag -a "$tag" -m "$title"
git push -q origin "$tag"
gh release create "$tag" "$zip" --verify-tag $prerelease \
    --title "$title" --notes-file "$notes"

url=$(sed -n 's/.*"zipUrl": *"\([^"]*\)".*/\1/p' update.json)
curl -fsSL -o "$download" "$url" || die "cannot download $url; main not updated"
[ "$(sha256sum "$download" | cut -d' ' -f1)" = "$sha" ] ||
    die "downloaded ZIP differs from the built one; main not updated"

git push origin HEAD:main
echo "Released $tag and updated main."

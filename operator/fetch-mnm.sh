#!/usr/bin/env bash
# DevOps side: download a released `mnm` for every platform (Linux x86_64/arm64, macOS Intel/Apple
# silicon, Windows) and check it against the release's SHA256SUMS. Pass the directory to
# `issue-operator-cert.sh --mnm <dir>`; the operator's `mnm-operator.sh install` picks the one for
# their machine.
#
#   fetch-mnm.sh [<tag> | latest] [--out <dir>]        (default: latest, ./mnm-<tag>)
#
# The releases live in the private mnms-cli repository, so this needs read access to it:
# either the GitHub CLI signed in (`gh auth login`), or GH_TOKEN set to a token with read access
# (fine-grained: Contents: Read-only on mnms-cli). The token is only sent to api.github.com.
#
# Env: MNM_RELEASE_REPO (default MnMsys/mnms-cli)
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
REPO="${MNM_RELEASE_REPO:-MnMsys/mnms-cli}"
TAG="latest" OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option $1 (see --help)" ;;
    *) TAG="$1"; shift ;;
  esac
done
[[ "$TAG" == latest || "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || die "tag must be 'latest' or like v0.2.0"

sha256() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:-}}"

if [ -z "$TOKEN" ] && command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  # The GitHub CLI, signed in.
  [ "$TAG" = latest ] && TAG="$(gh release view --repo "$REPO" --json tagName -q .tagName)"
  OUT="${OUT:-./mnm-$TAG}"
  install -d "$OUT"
  gh release download "$TAG" --repo "$REPO" --dir "$OUT" --clobber \
    --pattern 'mnm-*' --pattern SHA256SUMS --pattern BUILD-INFO.txt
else
  [ -n "$TOKEN" ] || die "no access to $REPO: sign in with 'gh auth login', or set GH_TOKEN to a token that can read it"
  command -v curl >/dev/null || die "curl is required"
  api() { curl -fsSL -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.github+json' "$@"; }
  if [ "$TAG" = latest ]; then url="https://api.github.com/repos/$REPO/releases/latest"
  else url="https://api.github.com/repos/$REPO/releases/tags/$TAG"; fi
  rel="$(api "$url")" || die "cannot read release '$TAG' of $REPO (no such release, or the token cannot read the repository)"
  # name<TAB>api-url per asset; jq if present, else python3.
  if command -v jq >/dev/null; then
    TAG="$(printf '%s' "$rel" | jq -r .tag_name)"
    assets="$(printf '%s' "$rel" | jq -r '.assets[] | [.name, .url] | @tsv')"
  else
    command -v python3 >/dev/null || die "jq or python3 is required"
    TAG="$(printf '%s' "$rel" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])')"
    assets="$(printf '%s' "$rel" | python3 -c 'import json,sys; [print(a["name"]+"\t"+a["url"]) for a in json.load(sys.stdin)["assets"]]')"
  fi
  OUT="${OUT:-./mnm-$TAG}"
  install -d "$OUT"
  while IFS=$'\t' read -r name aurl; do
    case "$name" in mnm-*|SHA256SUMS|BUILD-INFO.txt) ;; *) continue ;; esac
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected asset name '$name'"
    # GitHub answers with a redirect to signed storage; curl does not forward the token there.
    curl -fsSL -H "Authorization: Bearer $TOKEN" -H 'Accept: application/octet-stream' -o "$OUT/$name" "$aurl" \
      || die "download of $name failed"
  done <<< "$assets"
fi

[ -f "$OUT/SHA256SUMS" ] || die "release $TAG has no SHA256SUMS"
(cd "$OUT" && sha256 -c SHA256SUMS >/dev/null) || die "checksum mismatch in $OUT (see: cd $OUT && sha256sum -c SHA256SUMS)"
chmod 0755 "$OUT"/mnm-*
echo "mnm $TAG for:"
for f in "$OUT"/mnm-*; do echo "  $(basename "$f")"; done
echo "checked against SHA256SUMS. Next: issue-operator-cert.sh ... --mnm $OUT"

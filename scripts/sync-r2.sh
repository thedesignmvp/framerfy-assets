#!/usr/bin/env bash
# Copies files from this repo to the Cloudflare R2 bucket framerfy-assets,
# served at https://assets.framerfy.ae/<same path>.
#
#   scripts/sync-r2.sh           upload every tracked file
#   scripts/sync-r2.sh <commit>  upload only files changed since <commit>
#
# Needs CLOUDFLARE_API_TOKEN (R2 edit) and CLOUDFLARE_ACCOUNT_ID, or a
# logged-in `wrangler`. Deleted files stay in R2 on purpose: published stores
# may still link to them.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

BUCKET=framerfy-assets
since="${1:-}"
if [ -z "$since" ] || [ "$since" = "0000000000000000000000000000000000000000" ]; then
  git ls-files -z > /tmp/r2-files
else
  git diff -z --name-only --diff-filter=AMR "$since" HEAD > /tmp/r2-files
fi

upload() {
  f="$1"
  case "$f" in .github/*|scripts/*|*.DS_Store|.gitignore) return 0;; esac
  case "${f##*.}" in
    svg) ct=image/svg+xml;; png) ct=image/png;; jpg|jpeg) ct=image/jpeg;;
    webp) ct=image/webp;; avif) ct=image/avif;; gif) ct=image/gif;; ico) ct=image/x-icon;;
    mp4) ct=video/mp4;; webm) ct=video/webm;; json) ct=application/json;;
    csv) ct=text/csv;; md|txt|py) ct=text/plain;; pdf) ct=application/pdf;;
    *) ct=application/octet-stream;;
  esac
  for i in 1 2 3; do
    if npx --yes wrangler@4.169.0 r2 object put "$BUCKET/$f" --file "$f" --remote \
        --content-type "$ct" --cache-control "public, max-age=86400" >/dev/null 2>&1; then
      echo "uploaded $f"; return 0
    fi
    sleep 2
  done
  echo "FAILED $f" >&2; return 1
}
export -f upload
export BUCKET

count=$(tr -cd '\0' < /tmp/r2-files | wc -c | tr -d ' ')
echo "$count file(s) to upload"
[ "$count" = 0 ] && exit 0
xargs -0 -P 8 -I{} bash -c 'upload "$@"' _ {} < /tmp/r2-files

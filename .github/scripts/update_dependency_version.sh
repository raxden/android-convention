#!/usr/bin/env bash
# Updates one BOM version in the version catalog and pushes it to the branch.
#
# The push can lose a race with another run, so each attempt starts from the
# fresh remote branch (fetch + reset) and the push is retried.
#
# Environment:
#   EVENT_ACTION         required. update-commons-bom or update-platform-bom.
#   VERSION              required. New version, MAJOR.MINOR.PATCH.
#   GIT_USER_NAME        required. Commit author name.
#   GIT_USER_EMAIL       required. Commit author email.
#   REF_NAME             required. Branch to update and push.
#   VERSIONS_FILE        optional. Default: gradle/libraries.versions.toml
#   MAX_ATTEMPTS         optional. Default: 5
#   REMOTE               optional. Default: origin
#   RETRY_SLEEP_SECONDS  optional. Sleep base between attempts. Default: 3
#
# Local run (in a disposable clone):
#   EVENT_ACTION=update-commons-bom VERSION=1.2.3 GIT_USER_NAME=x \
#     GIT_USER_EMAIL=x@example.com REF_NAME=master bash update_dependency_version.sh
set -euo pipefail

: "${EVENT_ACTION?EVENT_ACTION is required}"
: "${VERSION?VERSION is required}"
: "${GIT_USER_NAME?GIT_USER_NAME is required}"
: "${GIT_USER_EMAIL?GIT_USER_EMAIL is required}"
: "${REF_NAME?REF_NAME is required}"

versions_file="${VERSIONS_FILE:-gradle/libraries.versions.toml}"
max_attempts="${MAX_ATTEMPTS:-5}"
remote="${REMOTE:-origin}"
sleep_base="${RETRY_SLEEP_SECONDS:-3}"

case "$EVENT_ACTION" in
  update-commons-bom)  key="commons-bom" ;;
  update-platform-bom) key="platform-bom" ;;
  *)
    echo "::error::Unknown event type: $EVENT_ACTION"
    exit 1
    ;;
esac

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::Invalid version in client_payload: expected MAJOR.MINOR.PATCH"
  exit 1
fi

if [[ ! "$REF_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ || "$REF_NAME" == *..* ]]; then
  echo "::error::Unsafe branch name"
  exit 1
fi

if [[ ! "$max_attempts" =~ ^[1-9][0-9]*$ || ! "$sleep_base" =~ ^[0-9]+$ ]]; then
  echo "::error::MAX_ATTEMPTS and RETRY_SLEEP_SECONDS must be numbers"
  exit 1
fi

git config user.name "$GIT_USER_NAME"
git config user.email "$GIT_USER_EMAIL"

attempt=1
while [[ "$attempt" -le "$max_attempts" ]]; do
  git fetch "$remote" "$REF_NAME"
  git reset --hard FETCH_HEAD

  current_line="$(grep -m1 "^${key} = \"" "$versions_file" || true)"
  if [[ -z "$current_line" ]]; then
    echo "::error::Key $key not found in $versions_file"
    exit 1
  fi
  current="${current_line#*\"}"
  current="${current%%\"*}"

  if [[ "$current" == "$VERSION" ]]; then
    echo "Already at $VERSION"
    exit 0
  fi

  highest="$(printf '%s\n%s\n' "$current" "$VERSION" | sort -V | tail -n 1)"
  if [[ "$highest" == "$current" ]]; then
    echo "::warning::$key is already at $current, newer than $VERSION; nothing to do"
    exit 0
  fi

  tmp_file="$(mktemp)"
  sed "s/^${key} = \".*\"/${key} = \"${VERSION}\"/" "$versions_file" > "$tmp_file"
  cat "$tmp_file" > "$versions_file"
  rm -f "$tmp_file"

  if ! grep -q "^${key} = \"${VERSION}\"" "$versions_file"; then
    echo "::error::Could not set $key to $VERSION in $versions_file"
    exit 1
  fi
  echo "Updating $key from $current to $VERSION"

  git add "$versions_file"
  git commit -m "chore: update $key to $VERSION"

  if git push "$remote" "HEAD:refs/heads/$REF_NAME"; then
    echo "Pushed $key = $VERSION to $REF_NAME"
    exit 0
  fi

  echo "::warning::Push rejected (attempt $attempt/$max_attempts)"
  if [[ "$attempt" -lt "$max_attempts" ]]; then
    sleep $((attempt * sleep_base))
  fi
  attempt=$((attempt + 1))
done

echo "::error::Could not push $key = $VERSION after $max_attempts attempts"
exit 1

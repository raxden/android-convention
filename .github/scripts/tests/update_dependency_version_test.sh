#!/usr/bin/env bash
# Offline tests for ../update_dependency_version.sh.
# Uses a temporary bare repo as the remote. No network. Run:
#   bash .github/scripts/tests/update_dependency_version_test.sh
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$script_dir/update_dependency_version.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pass=0
fail=0
check() { # check <name> <condition exit code>
  if [[ "$2" -eq 0 ]]; then pass=$((pass + 1)); echo "ok   - $1"
  else fail=$((fail + 1)); echo "FAIL - $1"; fi
}

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

# new_env: creates $work/bare.git (with master) and $work/clone (working clone).
new_env() {
  rm -rf "$work/bare.git" "$work/seed" "$work/clone" "$work/other"
  git init -q --bare -b master "$work/bare.git"
  git clone -q "$work/bare.git" "$work/seed" 2>/dev/null
  mkdir -p "$work/seed/gradle"
  printf 'other-bom = "9.9.9"\ncommons-bom = "1.0.0"\nplatform-bom = "2.0.0"\nx = { version.ref = "commons-bom" }\n' \
    > "$work/seed/gradle/libraries.versions.toml"
  git -C "$work/seed" add -A
  git -C "$work/seed" commit -q -m seed
  git -C "$work/seed" push -q origin HEAD:refs/heads/master
  git clone -q "$work/bare.git" "$work/clone" 2>/dev/null
}

# run_script <event> <version> [extra env assignments...]; sets $out and $rc.
run_script() {
  local event="$1" version="$2"
  shift 2
  set +e
  out="$(cd "$work/clone" && env EVENT_ACTION="$event" VERSION="$version" \
    GIT_USER_NAME=ci GIT_USER_EMAIL=ci@example.com REF_NAME=master \
    MAX_ATTEMPTS=3 RETRY_SLEEP_SECONDS=0 "$@" bash "$script" 2>&1)"
  rc=$?
  set -e
}

remote_file() { git -C "$work/bare.git" show "master:gradle/libraries.versions.toml"; }
remote_count() { git -C "$work/bare.git" rev-list --count master; }

# 1. Normal update of each key.
new_env
run_script update-commons-bom 1.1.0
expected=$'other-bom = "9.9.9"\ncommons-bom = "1.1.0"\nplatform-bom = "2.0.0"\nx = { version.ref = "commons-bom" }'
check "commons update exit 0" "$rc"
[[ "$(remote_file)" == "$expected" ]] && r=0 || r=1; check "commons update changes only its line" "$r"
[[ "$(git -C "$work/bare.git" log -1 --format=%s master)" == "chore: update commons-bom to 1.1.0" ]] && r=0 || r=1
check "commons commit message" "$r"

new_env
run_script update-platform-bom 2.1.0
expected=$'other-bom = "9.9.9"\ncommons-bom = "1.0.0"\nplatform-bom = "2.1.0"\nx = { version.ref = "commons-bom" }'
check "platform update exit 0" "$rc"
[[ "$(remote_file)" == "$expected" ]] && r=0 || r=1; check "platform update changes only its line" "$r"
[[ "$(git -C "$work/bare.git" log -1 --format=%s master)" == "chore: update platform-bom to 2.1.0" ]] && r=0 || r=1
check "platform commit message" "$r"

# 2. Already at version.
new_env
run_script update-commons-bom 1.0.0
[[ "$rc" -eq 0 && "$out" == *"Already at 1.0.0"* && "$(remote_count)" == 1 ]] && r=0 || r=1
check "already at version: exit 0, no commit" "$r"

# 3. Downgrade.
new_env
run_script update-commons-bom 0.9.9
[[ "$rc" -eq 0 && "$out" == *"::warning::"* && "$(remote_count)" == 1 ]] && r=0 || r=1
check "downgrade: exit 0 with warning, no commit" "$r"
run_script update-commons-bom 0.10.0
[[ "$rc" -eq 0 && "$(remote_count)" == 1 ]] && r=0 || r=1
check "downgrade (0.10.0 < 1.0.0): no commit" "$r"

# 4. Errors.
new_env
run_script update-commons-bom 1.2
[[ "$rc" -eq 1 && "$out" == *"::error::"* && "$(remote_count)" == 1 ]] && r=0 || r=1
check "invalid version fails" "$r"
run_script update-other-bom 1.2.3
[[ "$rc" -eq 1 && "$out" == *"::error::"* ]] && r=0 || r=1
check "unknown event fails" "$r"
run_script update-commons-bom 1.2.3 REF_NAME='bad;name'
[[ "$rc" -eq 1 && "$out" == *"::error::"* ]] && r=0 || r=1
check "unsafe branch name fails" "$r"
sed -i.bak '/^commons-bom = /d' "$work/clone/gradle/libraries.versions.toml"
rm -f "$work/clone/gradle/libraries.versions.toml.bak"
git -C "$work/clone" commit -q -am "drop key"
git -C "$work/clone" push -q origin HEAD:refs/heads/master
run_script update-commons-bom 1.2.3
[[ "$rc" -eq 1 && "$out" == *"::error::"* ]] && r=0 || r=1
check "missing key line fails" "$r"

# 5. Race: a competing push (other key) lands after the fetch, on the first push only.
new_env
git clone -q "$work/bare.git" "$work/other" 2>/dev/null
cat > "$work/clone/.git/hooks/pre-push" <<HOOK
#!/usr/bin/env bash
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
[ -e "$work/raced" ] && exit 0
touch "$work/raced"
cd "$work/other"
sed 's/^platform-bom = .*/platform-bom = "2.5.0"/' gradle/libraries.versions.toml > t && cat t > gradle/libraries.versions.toml && rm t
git commit -q -am "competing"
git push -q origin HEAD:refs/heads/master
HOOK
chmod +x "$work/clone/.git/hooks/pre-push"
rm -f "$work/raced"
run_script update-commons-bom 1.1.0
remote="$(remote_file)"
[[ "$rc" -eq 0 && "$out" == *"::warning::Push rejected (attempt 1/3)"* ]] && r=0 || r=1
check "race: retried and succeeded" "$r"
[[ "$remote" == *'commons-bom = "1.1.0"'* && "$remote" == *'platform-bom = "2.5.0"'* ]] && r=0 || r=1
check "race: both changes on the remote" "$r"
[[ "$(remote_count)" == 3 ]] && r=0 || r=1; check "race: linear history (seed, competing, update)" "$r"

# 6. Persistent rejection.
new_env
printf '#!/usr/bin/env bash\necho "rejected by test" >&2\nexit 1\n' > "$work/bare.git/hooks/pre-receive"
chmod +x "$work/bare.git/hooks/pre-receive"
run_script update-commons-bom 1.1.0
[[ "$rc" -eq 1 && "$out" == *"::warning::Push rejected (attempt 3/3)"* && "$out" == *"::error::"* ]] && r=0 || r=1
check "persistent rejection fails after MAX_ATTEMPTS" "$r"

echo "passed: $pass, failed: $fail"
[[ "$fail" -eq 0 ]]

#!/bin/sh
# Install the git hooks the suite's .pre-commit-config.yaml drives. The hook
# scripts check for pre-commit on every commit, so installing pre-commit at any
# time makes them work without running bootstrap again.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
hooks_dir=$(git -C "$root" rev-parse --git-path hooks 2>/dev/null || printf '.git/hooks')
case $hooks_dir in
  /*) ;;
  *) hooks_dir="$root/$hooks_dir" ;;
esac
mkdir -p "$hooks_dir"

for hook in pre-commit commit-msg pre-push; do
  target="$hooks_dir/$hook"
  {
    printf '%s\n' '#!/bin/sh'
    printf '%s\n' '# Installed by ci/install-hooks.sh: pre-commit is checked on every commit, so'
    printf '%s\n' '# installing it later makes this hook work without bootstrapping again.'
    printf '%s\n' 'if command -v pre-commit >/dev/null 2>&1; then'
    printf '%s\n' '    here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)'
    printf '    exec pre-commit hook-impl --config=.pre-commit-config.yaml --hook-type=%s --hook-dir "$here" -- "$@"\n' "$hook"
    printf '%s\n' 'fi'
  } > "$target"
  chmod +x "$target"
done
echo "hooks installed in $hooks_dir: pre-commit commit-msg pre-push"

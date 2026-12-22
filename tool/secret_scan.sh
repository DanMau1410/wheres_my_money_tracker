#!/bin/sh
# The two secret scans for .claude/specs/SECURITY.md. Prints file names only, never the matched text.
# Exits 1 when either scan finds something. Usage: sh tool/secret_scan.sh
set -eu

# The only home of these patterns; the plain words are split with '' so this file doesn't match itself.
content='BEGIN [A-Z ]*PRIVATE KEY|"private''_key"|client''_secret|refresh''_token|sk-[a-z0-9_-]{20,}|gh[pousr]_[a-z0-9]{30,}|github''_pat_|sb_secret_[a-z0-9_-]{10,}|sbp_[a-z0-9]{20,}|GOCSPX-[a-z0-9_-]{20,}|eyJ[a-z0-9_-]{10,}\.eyJ[a-z0-9_-]{10,}\.|postgres(ql)?://[^:/ ]+:[^@$<[ ]+@[a-z0-9.-]*supabase\.(co|com)'
names='\.(jks|keystore|p12|pem|mobileprovision)$|key\.properties$|service-?account|(^|/)\.env'

found=0
cd "$(git rev-parse --show-toplevel)"

# Two passes: --untracked alone skips a tracked file that matches an ignore rule (added with -f).
hits=
for scope in --no-untracked --untracked; do
  # git grep exits 1 when nothing matches; anything above 1 is an error, not a pass.
  rc=0
  out=$(git grep "$scope" -lIiE "$content") || rc=$?
  if [ "$rc" -gt 1 ]; then
    echo "secret_scan: git grep failed (exit $rc)" >&2
    exit 2
  fi
  hits=$(printf '%s\n%s\n' "$hits" "$out" | sed '/^$/d' | sort -u)
done
if [ -n "$hits" ]; then
  echo "secret_scan: secret-like content in:" >&2
  printf '%s\n' "$hits" | sed 's/^/  /' >&2
  found=1
fi

files=$(git ls-files --cached --others --exclude-standard)
hits=$(printf '%s\n' "$files" | grep -iE "$names" || true)
if [ -n "$hits" ]; then
  echo "secret_scan: secret-like file names:" >&2
  printf '%s\n' "$hits" | sed 's/^/  /' >&2
  found=1
fi

[ "$found" -eq 0 ] && echo "secret_scan: clean"
exit "$found"

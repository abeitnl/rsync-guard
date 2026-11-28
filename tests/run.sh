#!/usr/bin/env bash
# shellcheck disable=SC2016  # test descriptions show a literal "$D" on purpose
# Runs rsync-guard against a stub "real rsync" that only records that it was called.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
guard="$here/../rsync-guard"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
printf '#!/bin/sh\necho REAL-RSYNC-CALLED\n' > "$tmp/real"; chmod +x "$tmp/real"
export RSYNC_GUARD_REAL="$tmp/real" RSYNC_GUARD_LOG="$tmp/log"
pass=0; fail=0

expect() { # expect <refused|passed> <description> -- args...
  local want="$1" desc="$2"; shift 3
  local out; out="$("$guard" "$@" 2>&1)"; local rc=$?
  local got=passed; [ "$rc" = 23 ] && got=refused
  if [ "$got" = "$want" ]; then pass=$((pass+1)); printf 'ok    %-58s %s\n' "$desc" "$got"
  else fail=$((fail+1)); printf 'FAIL  %-58s want %s, got %s (rc=%s) %s\n' "$desc" "$want" "$got" "$rc" "$out"; fi
}

D=""
expect refused 'empty $D: --delete src/ "$D/"'          -- -a --delete src/ "$D/"
expect refused 'empty $D: --delete src/ "$D/var"'       -- -a --delete src/ "$D/var"
expect refused '--delete-after into /etc/'              -- -a --delete-after src/ /etc/
expect refused 'remote host:/ (ssh)'                    -- -az --delete src/ web1:/
expect refused 'remote host:/var/ (ssh)'                -- -az --delete src/ web1:/var/
expect refused 'double slashes //var//'                 -- -a --delete src/ //var//
expect refused 'dot segment /./usr'                     -- -a --delete src/ /./usr
expect refused 'receiving side of rsync --server'       -- --server -logDtpre.iLsfxC --delete . /var/
expect passed  'sending side (--sender) never deletes'  -- --server --sender -logDtpre.iLsfxC --delete . /var/
expect passed  '--delete into a real target'            -- -a --delete src/ /var/www/site/
expect passed  'remote real target'                     -- -az --delete src/ web1:/srv/app/releases/42/
expect passed  'no --delete into / is fine'             -- -a src/etc/hosts /etc/
expect passed  'plain copy'                             -- -av a b
mkdir -p "$tmp/site"; cd "$tmp/site" || exit 1
expect passed  'relative "." inside a project dir'      -- -a --delete ../src/ .
expect passed  'relative "public/" inside a project dir' -- -a --delete ../src/ public/
expect passed  'remote relative web1:public/'           -- -az --delete ../src/ web1:public/
cd / || exit 1
expect refused 'relative "." while cwd is /'            -- -a --delete /tmp/src/ .
expect refused 'relative "var" while cwd is /'          -- -a --delete /tmp/src/ var
expect refused 'trailing dot /var/.'                    -- -a --delete src/ /var/.
expect passed  'glob chars are literal: /v?r'           -- -a --delete src/ '/v?r'
expect passed  'glob chars are literal: /*'             -- -a --delete src/ '/*'

echo; echo "$pass passed, $fail failed"
[ "$fail" = 0 ]

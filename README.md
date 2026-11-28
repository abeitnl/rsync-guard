# rsync-guard

[![test](https://github.com/abeitnl/rsync-guard/actions/workflows/test.yml/badge.svg)](https://github.com/abeitnl/rsync-guard/actions/workflows/test.yml) ![license: MIT](https://img.shields.io/badge/license-MIT-blue)

A small wrapper that stops `rsync --delete` from wiping `/` or a top-level system
directory. It sits in front of the real rsync with `dpkg-divert`, so every caller goes
through it: your scripts, cron, deploy tools, and the `rsync --server` that ssh starts on
the receiving machine.

```
$ D=""
$ rsync -a --delete build/ "$D/var"
rsync-guard: REFUSED: --delete into '/var' (resolves to '/var', a system directory).
rsync-guard: use a full, non-empty destination path. Did a variable expand to nothing?
```

## Why this exists

One afternoon a sync script ran:

```bash
rsync -a --delete "$S/site/" "$D/"
```

`$D` was empty. That made it `rsync -a --delete site/ /`. rsync did what it was told and
made the destination match the source. `/var` was gone in seconds: web roots, the mail
spool, recordings. The same script was about to run against the standby server.

`set -u` and `${D:?}` are the right fix in the script itself, and we use them. But rules
don't cover the next script, written by the next person (or the next AI agent) at 2 a.m.
A guard at the binary does.

## What it checks

- Only invocations with `--delete`, `--delete-*`, `--del` or `--remove-source-files`.
  Everything else is exec'd untouched.
- The destination (last argument), for local paths, `host:/path` and `host::module/path`.
  Relative paths are resolved against the current directory, so `rsync --delete src/ .`
  is fine in a project directory and refused when you're sitting in `/`.
- Normalisation first: `//var//`, `/./usr`, `/var/.` all count as what they really are.
- The sending side of `rsync --server --sender` is never blocked, because it doesn't delete.

Protected: `/ /bin /boot /dev /etc /home /lib /lib64 /opt /proc /root /run /sbin /srv /sys
/tmp /usr /var /var/lib /var/log /var/spool /var/www`. Edit `PROTECTED` to match your
layout.

A refusal exits with **23** (rsync's own "partial transfer" code, so callers treat it as a
failure) and logs the full command line, pid, ppid and cwd to `/var/log/rsync-guard.log`.
That way you can find out who called it.

## Install (Debian/Ubuntu)

```bash
sudo dpkg-divert --local --rename --divert /usr/bin/rsync.real --add /usr/bin/rsync
sudo install -m 0755 rsync-guard /usr/bin/rsync
```

`dpkg-divert` keeps the guard in place through `apt upgrade`; the package's rsync is
installed as `/usr/bin/rsync.real`. Install it on **both** ends of a sync, because the
receiving side is where files get deleted.

Need to do something dangerous on purpose? Call `/usr/bin/rsync.real` directly. That
should feel deliberate.

Uninstall:

```bash
sudo rm /usr/bin/rsync && sudo dpkg-divert --local --rename --remove /usr/bin/rsync
```

## Tests

```bash
bash tests/run.sh      # 21 cases against a stub rsync
```

## Limits

This guard prevents one specific, catastrophic mistake. It is not a sandbox. It doesn't
stop `rm -rf`, and it doesn't stop `--delete` into the wrong *non-system* directory. Use it
alongside `set -u`, `${VAR:?}`, dry runs (`-n`) and backups, not instead of them.

MIT licensed.

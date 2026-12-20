#!/bin/bash
# Apply the Armbian sunxi-7.3 patch series to a clean Linux 7.3.6 git tree, in the order of its series.conf.
# Lines starting with "-" in series.conf are disabled in Armbian and skipped here too.
# Every patch that applies becomes one commit; a patch that does not apply completely is rolled back.
# Afterwards the board DTS files of dt_64 are copied in (one commit).
# Usage: tools/apply-armbian-sunxi.sh LINUX_TREE ARMBIAN_SUNXI_PATCH_DIR
set -u
[ $# -eq 2 ] || { sed -n 2,6p "$0"; exit 1; }
T=$1 A=$2
cd "$T" || exit 1
[ -z "$(git status --porcelain)" ] || { echo "tree not clean" >&2; exit 1; }
[ -f "$A/series.conf" ] || { echo "no series.conf in $A" >&2; exit 1; }
export GIT_AUTHOR_NAME=x96h-build GIT_AUTHOR_EMAIL=x96h-build@localhost
export GIT_COMMITTER_NAME=x96h-build GIT_COMMITTER_EMAIL=x96h-build@localhost
LOG=/var/tmp/x96h-patch-fail.log
ok=0 fail=0 missing=0
: > "$LOG"
while IFS= read -r line; do
	p=$(echo "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
	case "$p" in ""|"#"*|-*) continue ;; esac
	if [ ! -f "$A/$p" ]; then missing=$((missing + 1)); echo "MISSING $p" >> "$LOG"; continue; fi
	if patch -p1 --forward --no-backup-if-mismatch -s -F3 -r - < "$A/$p" > /var/tmp/x96h-patch-last.log 2>&1; then
		git add -A && git commit -qm "armbian: $p"
		ok=$((ok + 1))
	else
		git checkout -q . && git clean -fdq
		fail=$((fail + 1)); echo "FAIL $p" >> "$LOG"
	fi
done < "$A/series.conf"
echo "armbian ok=$ok fail=$fail missing=$missing (details: $LOG)"
cp "$A"/dt_64/*.dts* arch/arm64/boot/dts/allwinner/
git add -A && git commit -qm "armbian: board DTS from dt_64"
echo "dts copied: $(ls "$A"/dt_64 | wc -l)"

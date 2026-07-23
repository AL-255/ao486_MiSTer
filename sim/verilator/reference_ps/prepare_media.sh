#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
refs="${AO486_REFS:-$HOME/github/ventium/ventium-refs}"
runtime="$here/runtime"
quake_source="$refs/quake-dos/quake_hdd.img"
win95_source="$refs/07-p5-emulation-harness/win95/win95.qcow2"
quake_source_sha="38e31d11c17fb739b7a3605e6e0d43f85707c2b94a237ed19c5fdd62d97f3c0d"
win95_source_sha="0b0be8ffcc8fbc82111a02aaaca1e7f0a19834229d4be17548eb2f1a7b45225f"

# mtools otherwise writes wall-clock FAT creation/access fields.
export SOURCE_DATE_EPOCH=1782864000

for tool in awk mcopy mtype qemu-img sha256sum; do
	if ! command -v "$tool" >/dev/null; then
		echo "missing required tool: $tool" >&2
		exit 1
	fi
done

printf '%s  %s\n' "$quake_source_sha" "$quake_source" |
	sha256sum --check --status ||
	{ echo "unexpected Quake source image: $quake_source" >&2; exit 1; }
printf '%s  %s\n' "$win95_source_sha" "$win95_source" |
	sha256sum --check --status ||
	{ echo "unexpected Win95 source image: $win95_source" >&2; exit 1; }

mkdir -p "$runtime"
stage="$(mktemp -d "$runtime/.prepare.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

# Start Quake normally, then enter timedemo through Quake's configuration
# processing. This avoids the CWSDPMI startup fault seen with +timedemo.
cp --reflink=auto --sparse=always "$quake_source" "$stage/quake.vhd"
printf 'cd \\QUAKE\r\nquake -nosound -nocdaudio -condebug\r\n' \
	> "$stage/AUTOEXEC.BAT"
printf 'timedemo demo1\n' > "$stage/AUTOEXEC.CFG"
touch -t 202607011958 "$stage/AUTOEXEC.BAT"
touch -t 202607130111 "$stage/AUTOEXEC.CFG"
MTOOLS_SKIP_CHECK=1 mcopy -o -i "$stage/quake.vhd@@32256" \
	"$stage/AUTOEXEC.BAT" ::AUTOEXEC.BAT
MTOOLS_SKIP_CHECK=1 mcopy -o -i "$stage/quake.vhd@@32256" \
	"$stage/AUTOEXEC.CFG" ::QUAKE/ID1/AUTOEXEC.CFG

# Convert the user-supplied Win95 reference and select the standard VGA driver.
# The run target removes WNBOOTNG.STS from its writable clone, never this base.
qemu-img convert -O raw -S 4k "$win95_source" "$stage/win95.vhd"
MTOOLS_SKIP_CHECK=1 mtype -i "$stage/win95.vhd@@1048576" \
	::WINDOWS/SYSTEM.INI |
	awk '{
		sub(/\r$/, "")
		if (!done && $0 ~ /^display[.]drv=/) {
			$0 = "display.drv=vga.drv"
			done = 1
		}
		printf "%s\r\n", $0
	}
	END { if (!done) exit 2 }' > "$stage/SYSTEM.INI"
touch -t 202607010000 "$stage/SYSTEM.INI"
MTOOLS_SKIP_CHECK=1 mcopy -o -i "$stage/win95.vhd@@1048576" \
	"$stage/SYSTEM.INI" ::WINDOWS/SYSTEM.INI

chmod a-w "$stage/quake.vhd" "$stage/win95.vhd"
mv "$stage/quake.vhd" "$runtime/quake-td-exact.vhd"
mv "$stage/win95.vhd" "$runtime/win95-base.vhd"
(
	cd "$runtime"
	sha256sum quake-td-exact.vhd win95-base.vhd > MANIFEST.sha256
)

echo "Prepared verified media under $runtime"

#!/usr/bin/env bash
# Install Claude Desktop (Anthropic's official Linux beta) into the image.
#
# Anthropic only publishes a .deb, and the docs say Fedora is unsupported, so
# unpack the package's payload straight into / instead of using dpkg. The
# Debian maintainer scripts are skipped: no AppArmor profile or apt repo is
# needed here, but the /usr/bin/ccd link and MIME registration are redone below.
# The image rebuilds daily, so this always picks up the newest release.
set -euo pipefail

base=https://downloads.claude.ai/claude-desktop/apt/stable
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

# Newest amd64 package named in the repository's own index.
file=$(curl -fsS "$base/dists/stable/main/binary-amd64/Packages" \
  | grep '^Filename: pool/main/c/claude-desktop/claude-desktop_' \
  | sort -V | tail -n 1 | cut -d' ' -f2)
[ -n "$file" ] || { echo "no claude-desktop package found in apt index" >&2; exit 1; }
echo "Installing $file"
curl -fsSL -o claude-desktop.deb "$base/$file"

ar x claude-desktop.deb
tar -xJf data.tar.xz -C / --same-owner --same-permissions

# Sanity checks: fail the image build rather than ship a broken app.
test -x /usr/lib/claude-desktop/claude-desktop
test -u /usr/lib/claude-desktop/chrome-sandbox
test -f /usr/share/applications/com.anthropic.Claude.desktop

# Equivalents of the postinst steps that matter outside Debian.
if [ -x /usr/lib/claude-desktop/resources/bin/ccd ]; then
  ln -sf ../lib/claude-desktop/resources/bin/ccd /usr/bin/ccd
fi
mime=/usr/lib/claude-desktop/resources/linux-mime/com.anthropic.Claude.xml
if [ -f "$mime" ]; then
  install -Dm644 "$mime" /usr/share/mime/packages/com.anthropic.Claude.xml
  update-mime-database /usr/share/mime || true
fi
gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
update-desktop-database /usr/share/applications 2>/dev/null || true

#!/bin/bash
# Put everything from this project on a running Edge and check it: deploy-edge.sh [check]. First tools/dev-access.sh.
#   overlay/ and build/overlay/ (made by tools/prepare.sh and branding/install.sh): system files
#   camera packages (SteamOS's own): from downloads/camera-packages/ if there, else from SteamOS's online repository
# A fresh image has the overlay already (tools/apply-edge.sh). The Edge makes the Steam and game settings itself
# (/usr/lib/edge/first-run); this only runs them right away.
set -euo pipefail
cd "$(dirname "$0")/.."
E=tools/ssh-edge.sh
[ -d build/overlay/usr/share/foggy-cliff ] || { echo "build/overlay is incomplete: run tools/prepare.sh all and branding/install.sh"; exit 1; }
sums() { for o in overlay build/overlay; do (cd $o && find . -type f ! -path '*/__pycache__/*' -print0 | sort -z | xargs -0 sha256sum); done; }
if [ "${1:-}" != check ]; then
	for o in overlay build/overlay; do tar -C $o --exclude=__pycache__ --owner=0 --group=0 --mode='go-w' -cf - . | $E 'tar -C / --no-same-owner --no-overwrite-dir -xpmf -'; done
	# the permanent login over USB that images before 2026-12-26 had
	$E 'cd /usr/lib; if [ -e edge/usb-gadget ]; then systemctl -q disable edge-ssh.socket edge-usb-gadget edge-usb-heal; systemctl -q stop edge-ssh.socket edge-usb-heal
	rm -rf edge/authorized_keys edge/sshd_config edge/usb-gadget edge/usb-heal edge/usb-restart systemd/system/edge-ssh.socket systemd/system/edge-ssh@.service systemd/system/edge-usb-gadget.service systemd/system/edge-usb-heal.service systemd/system/*.wants/edge-ssh.socket systemd/system/*.wants/edge-usb-*.service udev/rules.d/90-edge-usb-gadget.rules /var/lib/edge-ssh; udevadm control --reload; echo "old USB login removed"; fi'
	$E /usr/lib/edge/settings-page/build
	$E 'systemctl daemon-reload; systemctl -q enable --now nicole-fan edge-guard edge-control.socket; [ "$(systemctl is-enabled edge-menu-buttons)" = masked ] || systemctl -q enable --now edge-menu-buttons; systemctl restart plugin_loader; sysctl -q -p /usr/lib/sysctl.d/99-edge-swap.conf'
	if ! $E 'pacman -Q libcamera libcamera-ipa pipewire-libcamera >/dev/null 2>&1'; then
		if ls downloads/camera-packages/*.pkg.tar.zst >/dev/null 2>&1; then
			(cd downloads/camera-packages && sha256sum --quiet -c ../../config/camera-packages.sha256)
			tar -C downloads/camera-packages -cf - . | $E 'mkdir -p /run/edge-pkg && tar -C /run/edge-pkg --no-same-owner -xf - && pacman -U --needed --noconfirm /run/edge-pkg/*.pkg.tar.zst; r=$?; rm -rf /run/edge-pkg; exit $r'
		else $E "P=\"libcamera libcamera-ipa pipewire-libcamera\"; pacman -S --needed --noconfirm \$P || pacman -Sy --needed --noconfirm \$P"; fi
	fi
	$E 'systemctl start edge-first-run.path; python3 /usr/lib/edge/first-run/apply.py'
fi
if sums | $E 'cd / && sha256sum --quiet -c -'; then echo "check: all $(sums | wc -l) system files match the project"; else echo "check: files differ (see above)"; exit 1; fi
$E 'for s in nicole-fan edge-menu-buttons edge-guard edge-first-run.path; do echo "$s: $(systemctl is-active $s)"; done'

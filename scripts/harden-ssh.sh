#!/usr/bin/env bash
# Disable SSH password login, but only after proving key login works.
# Usage: sudo ./scripts/harden-ssh.sh
set -Eeuo pipefail
die() { echo "ERROR: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run with sudo"
user="${SUDO_USER:-}"
[[ -n "$user" && "$user" != root ]] || die "run with sudo from your normal user account"
home="$(getent passwd "$user" | cut -d: -f6)"
[[ -s "$home/.ssh/authorized_keys" ]] || die "$home/.ssh/authorized_keys is empty. Add your public key first."

systemctl start ssh
echo "Testing key login for $user before changing anything..."
sudo -u "$user" -H ssh -o BatchMode=yes -o PreferredAuthentications=publickey \
  -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 "$user@localhost" true \
  || die "key login does not work yet, so password login was NOT disabled"

# 00- prefix: sshd uses the first value it reads, so this beats 50-cloud-init.conf
conf=/etc/ssh/sshd_config.d/00-devops-endterm.conf
cat > "$conf" <<'CONF'
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
CONF
mkdir -p /run/sshd
sshd -t || { rm -f "$conf"; die "invalid sshd config, change rolled back"; }
systemctl restart ssh
echo "Done. Effective settings:"
sshd -T | grep -E '^(pubkeyauthentication|passwordauthentication|kbdinteractiveauthentication|permitrootlogin) '
echo "To undo: sudo rm $conf && sudo systemctl restart ssh"

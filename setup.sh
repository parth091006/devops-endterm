#!/usr/bin/env bash
# Reproduce the full server setup on a fresh Ubuntu 24.04 machine. Safe to re-run.
# Usage: sudo ./setup.sh
set -Eeuo pipefail

APP_DIR=/opt/devops-endterm
CONF_DIR=/etc/devops-endterm
LOG_DIR=/var/log/devops-endterm
APP_USER=appuser
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '\n[%s] ==> %s\n' "$(date '+%H:%M:%S')" "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }
trap 'echo "ERROR: setup.sh failed at line $LINENO: $BASH_COMMAND" >&2' ERR

[[ $EUID -eq 0 ]] || die "run with sudo: sudo ./setup.sh"
grep -qi ubuntu /etc/os-release || die "this script supports Ubuntu only"
[[ -d /run/systemd/system ]] || die "systemd is not running (on WSL, enable it in /etc/wsl.conf)"

log "1/7 Installing packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q python3 python3-venv python3-pip nginx ufw openssh-server \
  curl iproute2 iputils-ping bind9-dnsutils iptables

log "2/7 Creating service user"
id "$APP_USER" &>/dev/null || useradd --system --user-group --no-create-home \
  --shell /usr/sbin/nologin "$APP_USER"

log "3/7 Creating directories and copying files"
install -d -m 755 -o root -g root        "$APP_DIR" "$APP_DIR/scripts"
install -d -m 750 -o root -g "$APP_USER" "$APP_DIR/app" "$APP_DIR/app/templates" "$CONF_DIR"
install -d -m 750 -o "$APP_USER" -g "$APP_USER" "$APP_DIR/data" "$LOG_DIR"
install -m 640 -o root -g "$APP_USER" "$SRC/app/app.py" "$SRC/app/requirements.txt" "$APP_DIR/app/"
install -m 640 -o root -g "$APP_USER" "$SRC/app/templates/index.html" "$APP_DIR/app/templates/"
install -m 640 -o root -g "$APP_USER" "$SRC/config/config.json" "$SRC/config/monitor.conf" "$CONF_DIR/"
# Never overwrite an env file that was customised on this server
[[ -f "$CONF_DIR/app.env" ]] || install -m 640 -o root -g "$APP_USER" \
  "$SRC/config/app.env.example" "$CONF_DIR/app.env"
install -m 755 -o root -g root "$SRC/scripts/healthcheck.sh" "$APP_DIR/scripts/"

log "4/7 Installing Python dependencies"
[[ -x "$APP_DIR/venv/bin/python" ]] || python3 -m venv "$APP_DIR/venv"
"$APP_DIR/venv/bin/pip" install -q -r "$SRC/app/requirements.txt"

log "5/7 Installing systemd units"
install -m 644 "$SRC/config/devops-endterm.service" "$SRC/config/healthcheck.service" \
  "$SRC/config/healthcheck.timer" /etc/systemd/system/
systemctl daemon-reload
systemctl enable devops-endterm.service
systemctl restart devops-endterm.service
systemctl enable --now healthcheck.timer

log "6/7 Configuring nginx"
# shellcheck source=/dev/null
source "$CONF_DIR/app.env"
sed -e "s/__APP_HOST__/$APP_HOST/" -e "s/__APP_PORT__/$APP_PORT/" \
  "$SRC/config/nginx.conf.template" > /etc/nginx/sites-available/devops-endterm
# Some VMs have IPv6 disabled, and nginx refuses to start with an IPv6 listener there
[[ -f /proc/net/if_inet6 ]] || sed -i '/listen \[::\]/d' /etc/nginx/sites-available/devops-endterm
ln -sfn /etc/nginx/sites-available/devops-endterm /etc/nginx/sites-enabled/devops-endterm
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable nginx
systemctl restart nginx

log "7/7 Configuring firewall (SSH, HTTP, HTTPS only)"
mkdir -p /run/sshd
ssh_ports="$(sshd -T | awk '$1 == "port" {print $2}')"
[[ -n "$ssh_ports" ]] || die "could not detect the SSH port; firewall left unchanged"
for port in $ssh_ports 80 443; do ufw allow "$port/tcp"; done
ufw default deny incoming
ufw default allow outgoing
ufw --force enable

log "Verifying the app through nginx"
for _ in {1..15}; do
  if curl -fsS --max-time 3 http://127.0.0.1/health; then
    printf '\nSetup complete. Open http://localhost in a browser.\n'
    echo "SSH hardening is a separate step: sudo ./scripts/harden-ssh.sh"
    exit 0
  fi
  sleep 1
done
die "app did not respond. Check: journalctl -u devops-endterm -n 50"

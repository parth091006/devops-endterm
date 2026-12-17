#!/usr/bin/env bash
# Run all verification commands and save the output for the report.
# Usage: sudo ./scripts/verify.sh
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "ERROR: run with sudo" >&2; exit 1; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="$root/docs/evidence/verification.txt"
user="${SUDO_USER:-root}"

section() { printf '\n\n######## %s ########\n' "$1"; }
run() { printf '\n$ %s\n' "$*"; bash -c "$*" 2>&1; }

{
  echo "Captured on $(date) on host $(hostname)"
  section "A. Service user, permissions, service status"
  run "id appuser"
  run "ls -la /opt/devops-endterm /etc/devops-endterm"
  run "systemctl status devops-endterm --no-pager -n 0"
  run "ps -o user,pid,cmd -u appuser"
  section "B. App behind nginx"
  run "curl -sS -i http://localhost/health"
  run "ss -tlnp | grep -E ':(22|80|8000) '"
  section "C. Firewall"
  run "ufw status verbose"
  section "D. SSH hardening"
  run "sshd -T | grep -E '^(pubkeyauthentication|passwordauthentication|permitrootlogin) '"
  run "sudo -u $user -H ssh -o BatchMode=yes $user@localhost 'echo key login works'"
  run "sudo -u $user -H ssh -o BatchMode=yes -o PubkeyAuthentication=no -o PreferredAuthentications=password $user@localhost true"
  echo "(The command above is expected to fail: password login is disabled.)"
  section "E. Network checks"
  run "ping -c 3 -W 2 8.8.8.8"
  run "dig github.com +noall +answer"
  section "F. Health check and timer"
  run "sudo -u appuser /opt/devops-endterm/scripts/healthcheck.sh"
  run "systemctl list-timers healthcheck.timer --no-pager"
  run "tail -n 10 /var/log/devops-endterm/health.log"
} | tee "$out"

[[ -n "${SUDO_USER:-}" ]] && chown "$SUDO_USER:" "$out"
printf '\nSaved to %s\n' "$out"

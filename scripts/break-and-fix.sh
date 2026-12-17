#!/usr/bin/env bash
# Break the deployment in two ways, diagnose each, fix it, and save the transcript.
# Usage: sudo ./scripts/break-and-fix.sh
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "ERROR: run with sudo" >&2; exit 1; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="$root/docs/evidence/troubleshooting.txt"
rule=(INPUT -p tcp --dport 80 -j DROP)

restore() {  # always leave the machine working, even after Ctrl+C
  while iptables -C "${rule[@]}" 2>/dev/null; do iptables -D "${rule[@]}"; done
  systemctl start devops-endterm
}
trap restore EXIT

say() { printf '\n--- %s\n' "$*"; }
run() { printf '\n$ %s\n' "$*"; bash -c "$*" 2>&1; }
check="curl -sS -i --max-time 5 http://127.0.0.1/health"

{
  echo "Captured on $(date) on host $(hostname)"
  printf '\n######## SCENARIO 1: application service stopped ########\n'
  say "Baseline: everything works"; run "$check"
  say "BREAK: stop the app"; run "systemctl stop devops-endterm"
  say "SYMPTOM: nginx answers, but with 502"; run "$check"
  say "DIAGNOSE 1: is anything listening on 8000?"; run "ss -tlnp | grep ':8000 ' || echo 'nothing is listening on 8000'"
  say "DIAGNOSE 2: is the service running?"; run "systemctl is-active devops-endterm"
  say "DIAGNOSE 3: what does nginx say?"; run "tail -n 2 /var/log/nginx/error.log"
  say "FIX: start the service"; run "systemctl start devops-endterm"; sleep 3
  say "CONFIRM"; run "$check"

  printf '\n\n######## SCENARIO 2: port 80 blocked ########\n'
  say "BREAK: drop all traffic to port 80"; run "iptables -I ${rule[*]}"
  say "SYMPTOM: the request hangs and times out"; run "$check"
  say "DIAGNOSE 1: is nginx running?"; run "systemctl is-active nginx"
  say "DIAGNOSE 2: is it listening on 80?"; run "ss -tlnp | grep ':80 '"
  say "DIAGNOSE 3: does the app work if nginx is bypassed?"; run "curl -sS -i --max-time 5 http://127.0.0.1:8000/health"
  say "DIAGNOSE 4: both are fine, so look at the packet filter"; run "iptables -L INPUT -n -v --line-numbers | head -n 8"
  say "FIX: delete the DROP rule"; run "iptables -D ${rule[*]}"
  say "CONFIRM"; run "$check"
} | tee "$out"

[[ -n "${SUDO_USER:-}" ]] && chown "$SUDO_USER:" "$out"
printf '\nSaved to %s\n' "$out"

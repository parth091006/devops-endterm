#!/usr/bin/env bash
# Check disk, memory, CPU and the app's /health endpoint; log with timestamps.
# Exit code: 0 = all OK, 1 = a threshold was crossed, 2 = app is down.
set -uo pipefail

CONF_DIR="${CONF_DIR:-/etc/devops-endterm}"
for file in monitor.conf app.env; do
  [[ -r "$CONF_DIR/$file" ]] || { echo "ERROR: cannot read $CONF_DIR/$file" >&2; exit 2; }
  # shellcheck source=/dev/null
  source "$CONF_DIR/$file"
done
touch "$LOG_FILE" 2>/dev/null || { echo "ERROR: cannot write to $LOG_FILE" >&2; exit 2; }

status=0
log() { printf '%s [%-5s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$2" | tee -a "$LOG_FILE"; }

check() {  # name, value, threshold
  local name=$1 value=$2 limit=$3
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    log ERROR "$name: could not read value"; (( status < 1 )) && status=1
  elif (( value >= limit )); then
    log WARN "$name usage ${value}% (threshold ${limit}%)"; (( status < 1 )) && status=1
  else
    log OK "$name usage ${value}% (threshold ${limit}%)"
  fi
}

cpu_usage() {
  local _ u1 n1 s1 i1 w1 q1 sq1 st1 u2 n2 s2 i2 w2 q2 sq2 st2
  read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat
  sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat
  local idle=$(( i2 + w2 - i1 - w1 ))
  local total=$(( u2+n2+s2+i2+w2+q2+sq2+st2 - (u1+n1+s1+i1+w1+q1+sq1+st1) ))
  (( total > 0 )) && echo $(( 100 * (total - idle) / total ))
}

check Disk   "$(df -P / | awk 'NR==2 {gsub(/%/, "", $5); print $5}')" "$DISK_THRESHOLD"
check Memory "$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t) printf "%d", (t-a)*100/t}' /proc/meminfo)" "$MEM_THRESHOLD"
check CPU    "$(cpu_usage)" "$CPU_THRESHOLD"

url="http://${APP_HOST}:${APP_PORT}/health"
code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url")" || true
if [[ "$code" == 200 ]]; then
  log OK "App responded on $url (HTTP 200)"
else
  log ERROR "App not responding on $url (HTTP ${code:-000})"; status=2
fi

exit "$status"

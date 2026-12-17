# Troubleshooting write-up

Both scenarios are run by `scripts/break-and-fix.sh`. Captured output: [evidence/troubleshooting.txt](evidence/troubleshooting.txt).

The method is the same each time: observe the symptom, check each layer in turn, change one thing, confirm the fix.

## Scenario 1: application service stopped
| Step | Command | Finding |
|---|---|---|
| Break | `systemctl stop devops-endterm` | App process is gone |
| Symptom | `curl -i http://127.0.0.1/health` | `502 Bad Gateway`: nginx is up, its backend is not |
| Check port | `ss -tlnp` | Nothing listening on 8000 |
| Check service | `systemctl is-active devops-endterm` | `inactive` |
| Check logs | `tail /var/log/nginx/error.log` | `connect() failed (111: Connection refused)` |
| Fix | `systemctl start devops-endterm` | Service starts |
| Confirm | `curl -i http://127.0.0.1/health` | `200 OK` |

## Scenario 2: port 80 blocked
| Step | Command | Finding |
|---|---|---|
| Break | `iptables -I INPUT -p tcp --dport 80 -j DROP` | Packets to port 80 are silently dropped |
| Symptom | `curl --max-time 5 http://127.0.0.1/health` | Timeout, no HTTP response at all |
| Check service | `systemctl is-active nginx` | `active` |
| Check port | `ss -tlnp` | nginx is listening on 80 |
| Bypass nginx | `curl http://127.0.0.1:8000/health` | `200`, so the app is healthy |
| Check firewall | `iptables -L INPUT -n -v --line-numbers` | DROP rule for port 80 at the top |
| Fix | `iptables -D INPUT -p tcp --dport 80 -j DROP` | Rule removed |
| Confirm | `curl -i http://127.0.0.1/health` | `200 OK` |

## Takeaway
A 502 means the proxy was reached but the backend was not. A timeout with a listening socket points to packet filtering.

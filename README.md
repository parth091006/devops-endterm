# DevOps Endterm Project

Project status: health monitoring and automated setup added

## Purpose
Deploys a small Flask task-list app on Ubuntu 24.04 the way it would run in production:
under its own service user, managed by systemd, behind nginx, firewalled, monitored,
and reproducible with one script.

## Architecture
```mermaid
flowchart TD
    U[Browser / curl] -->|HTTP :80| F[ufw firewall<br>allows 22, 80, 443]
    F --> N[nginx<br>reverse proxy]
    N -->|127.0.0.1:8000| G[gunicorn + Flask<br>systemd service, user appuser]
    G --> D[(SQLite<br>/opt/devops-endterm/data)]
    T[systemd timer<br>every 5 min] --> H[healthcheck.sh]
    H -->|GET /health| G
    H --> L[/var/log/devops-endterm/health.log/]
```

## Repository layout
| Path | Contents |
|---|---|
| `app/` | Flask application |
| `config/` | App config, env template, nginx site, systemd units, thresholds |
| `scripts/` | Health check, SSH hardening, verification, break-and-fix |
| `setup.sh` | One-command server setup |
| `docs/` | Troubleshooting, merge conflict write-up, captured evidence |

## Setup
Requirements: Ubuntu 24.04 (VM, or WSL2 with systemd enabled), a user with sudo, internet access.

```bash
git clone https://github.com/parth091006/devops-endterm.git
cd devops-endterm
sudo ./setup.sh
curl http://localhost/health     # {"status":"ok"}
```

Then enable key-only SSH:

```bash
ssh-keygen -t ed25519                  # skip if you already have a key
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
sudo ./scripts/harden-ssh.sh           # tests key login before disabling passwords
```

The commands above authorize a key on the server itself, for local testing. On a remote
server, add the public key of the computer you will connect from.

## Configuration
| File on the server | What it controls |
|---|---|
| `/etc/devops-endterm/app.env` | Bind address, port, workers, paths (environment variables) |
| `/etc/devops-endterm/config.json` | Page title, welcome message, max task length |
| `/etc/devops-endterm/monitor.conf` | Warning thresholds and log location |

After editing app settings: `sudo systemctl restart devops-endterm`.
If you change `APP_PORT`, also re-run `sudo ./setup.sh` so nginx picks it up.

## Permissions
| Path | Owner | Mode | Reason |
|---|---|---|---|
| `/opt/devops-endterm/app` | root:appuser | 750 | App can read its code but not modify it |
| `/opt/devops-endterm/data` | appuser:appuser | 750 | Only place the app stores data |
| `/etc/devops-endterm` | root:appuser | 750 | App can read settings, other users cannot |
| `/var/log/devops-endterm` | appuser:appuser | 750 | Health check writes its log here |

## Operations
```bash
systemctl status devops-endterm                  # app status
journalctl -u devops-endterm -f                  # app logs
sudo tail -f /var/log/devops-endterm/health.log  # health check log
sudo ./scripts/verify.sh                         # capture verification output
sudo ./scripts/break-and-fix.sh                  # run the troubleshooting scenarios
```

## Scope notes
Port 443 is open as required, but no TLS certificate is configured, since the project has no domain.

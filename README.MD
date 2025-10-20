# Shadowsocks + V2Ray Ultimate Setup

This repository contains an automated installer script that sets up a Shadowsocks server with the v2ray-plugin (WebSocket + optional TLS) and conveniences like DuckDNS integration, auto-renewing TLS (acme.sh), and QR code generation for mobile clients.

File of interest:

- `showsocketvpn.sh` — interactive Bash installer. Designed for Debian/Ubuntu systems (tested on Ubuntu 24.04). It must be run as root.

## What the script does

- Installs required packages (shadowsocks-libev, v2ray-plugin, qrencode, etc.).
- Optionally configures a DuckDNS subdomain and fetches a Let's Encrypt certificate using acme.sh (TLS via standalone HTTP challenge).
- Creates `/etc/shadowsocks-libev/config.json` and systemd unit overrides.
- Starts and enables the Shadowsocks service and prints a connection URI and QR code.
- Saves a summary to `/root/shadowsocks-info.txt`.

## Prerequisites

- A compatible Debian/Ubuntu server (the script uses apt and systemd).
- Root (sudo) privileges to install packages and manage services.
- If you want TLS with a domain: a public domain (or DuckDNS subdomain) pointing to the server's IPv4 address and ports 80/443 reachable during setup.

## How to run

1) Copy the script to your server (if it's already on your Ubuntu server, skip this step).

2) Make sure the script is executable and run it as root. Example PowerShell one-liners below depending on where you're running from:

PowerShell (running locally on Windows, connecting over SSH and executing remote shell):

```powershell
# If you want to copy the script to the server and run it via SSH (replace user@host):
scp .\showsocketvpn.sh user@host:/tmp/; ssh user@host 'sudo bash /tmp/showsocketvpn.sh'
```

PowerShell (if you're using WSL and the files are inside WSL):

```powershell
# From Windows PowerShell, run the script inside WSL (assumes default WSL distribution):
wsl sudo bash /mnt/c/Users/$(whoami)/Desktop/ShadowSocketVpn/showsocketvpn.sh
```

Directly on the server (SSH session) — one-liner to download & run (recommended for fresh servers):

```bash
curl -sSL https://raw.githubusercontent.com/egarim/ShadowSocketVpn/main/showsocketvpn.sh -o /tmp/showsocketvpn.sh && sudo bash /tmp/showsocketvpn.sh
```

Notes about the one-liners

- Replace `user@host` with your SSH username and host/IP in the scp/ssh example.
- The `curl` one-liner downloads the script from the `main` branch of the repository and runs it with `sudo` — change the URL if you host the script elsewhere or want a local copy.
- The WSL example assumes the repository is on your Windows desktop and that WSL is installed. Adjust the path if your workspace is located elsewhere.

## After installation

- The script prints a Shadowsocks connection URI and QR code in the console and saves details to `/root/shadowsocks-info.txt` on the server.
- Manage the service with systemd:

```bash
sudo systemctl status shadowsocks-libev-server@config
sudo systemctl restart shadowsocks-libev-server@config
sudo journalctl -u shadowsocks-libev-server@config -f
```

## Security & notes

- The script may temporarily open port 80 to validate TLS certificates. Ensure your environment allows that during setup.
- Keep the `/root/shadowsocks-info.txt` file secure — it contains passwords and connection URIs.
- This installer is intended for users who understand running root-level scripts. Review the script before executing on production systems.

If you'd like, I can also:

- Add a small usage section to the top of `showsocketvpn.sh` describing how to run it non-interactively.
- Provide a PowerShell script that automates the scp/ssh flow for Windows users.

----

Last updated: 2025-10-19

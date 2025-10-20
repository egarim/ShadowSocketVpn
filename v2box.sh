#!/bin/bash

# Shadowsocks + V2Ray Setup Script (v2box/v2rayNG Optimized)
# Optimized for: v2rayNG, v2box (Android clients)
# Also works with: Shadowrocket (iOS)
# Tested on: Ubuntu 24.04

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

clear
echo -e "${CYAN}╔════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║                                                ║${NC}"
echo -e "${CYAN}║     ${GREEN}Shadowsocks Setup (v2box Optimized)${CYAN}     ║${NC}"
echo -e "${CYAN}║                                                ║${NC}"
echo -e "${CYAN}║  ${YELLOW}✓${NC} DuckDNS Support      ${YELLOW}✓${NC} TLS Optional      ${CYAN}║${NC}"
echo -e "${CYAN}║  ${YELLOW}✓${NC} v2rayNG Compatible  ${YELLOW}✓${NC} Auto QR Code      ${CYAN}║${NC}"
echo -e "${CYAN}║                                                ║${NC}"
echo -e "${CYAN}╚════════════════════════════════════════════════╝${NC}"
echo ""

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}This script must be run as root!${NC}" 
   echo "Try: sudo $0"
   exit 1
fi

# Check if this is a reconfiguration
RECONFIG=false
if [ -f "/etc/shadowsocks-libev/config.json" ]; then
    echo -e "${YELLOW}Existing installation detected!${NC}"
    echo ""
    echo "What would you like to do?"
    echo -e "${GREEN}1)${NC} Reconfigure existing installation"
    echo -e "${GREEN}2)${NC} Fresh installation (clean slate)"
    echo -e "${GREEN}3)${NC} Exit"
    echo ""
    read -p "Choose option [1]: " reconfig_choice
    reconfig_choice=${reconfig_choice:-1}
    
    case $reconfig_choice in
        1)
            RECONFIG=true
            echo -e "${CYAN}Reconfiguring...${NC}"
            echo ""
            ;;
        2)
            echo -e "${YELLOW}Cleaning previous installation...${NC}"
            systemctl stop shadowsocks-libev-server@config 2>/dev/null
            systemctl disable shadowsocks-libev-server@config 2>/dev/null
            rm -f /etc/shadowsocks-libev/config.json
            echo -e "${GREEN}✓ Cleaned${NC}"
            echo ""
            ;;
        3)
            exit 0
            ;;
    esac
fi

# Function to prompt for input
prompt_input() {
    local prompt_text=$1
    local default_value=$2
    local user_input
    
    if [ -n "$default_value" ]; then
        read -p "$prompt_text [$default_value]: " user_input
        echo "${user_input:-$default_value}"
    else
        read -p "$prompt_text: " user_input
        echo "$user_input"
    fi
}

# Detect server IPv4 (force IPv4 only)
SERVER_IP=$(curl -4 -s ifconfig.me 2>/dev/null || curl -4 -s icanhazip.com 2>/dev/null || hostname -I | awk '{print $1}')

echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}Step 1: Domain Configuration${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo "Choose your setup option:"
echo ""
echo -e "${GREEN}1)${NC} Setup DuckDNS (Free Domain + TLS) ${CYAN}[RECOMMENDED]${NC}"
echo "   → Get free domain like: myproxy.duckdns.org"
echo "   → Automatic TLS certificate"
echo "   → Most secure option"
echo ""
echo -e "${GREEN}2)${NC} I already have a domain"
echo "   → Use your own domain"
echo "   → TLS certificate included"
echo ""
echo -e "${GREEN}3)${NC} Use IP only (No TLS)"
echo "   → Quick setup, no domain needed"
echo "   → Works immediately, best for testing"
echo ""
read -p "Choose option [1]: " domain_option
domain_option=${domain_option:-1}

USE_TLS=false
DOMAIN=""
DUCKDNS_TOKEN=""
DUCKDNS_SUBDOMAIN=""

case $domain_option in
    1)
        # DuckDNS Setup
        echo ""
        echo -e "${CYAN}═══════════════════════════════════════${NC}"
        echo -e "${CYAN}DuckDNS Setup${NC}"
        echo -e "${CYAN}═══════════════════════════════════════${NC}"
        echo ""
        echo -e "${YELLOW}Steps to get DuckDNS:${NC}"
        echo "1. Open: ${BLUE}https://duckdns.org${NC}"
        echo "2. Login with Google/GitHub/Reddit (free, no email needed)"
        echo "3. Create a subdomain (e.g., 'myproxy')"
        echo "4. Copy your token"
        echo ""
        read -p "Press Enter when ready..."
        echo ""
        
        DUCKDNS_SUBDOMAIN=$(prompt_input "Enter DuckDNS subdomain (without .duckdns.org)" "")
        if [ -z "$DUCKDNS_SUBDOMAIN" ]; then
            echo -e "${RED}Subdomain is required!${NC}"
            exit 1
        fi
        
        DUCKDNS_TOKEN=$(prompt_input "Enter your DuckDNS token" "")
        if [ -z "$DUCKDNS_TOKEN" ]; then
            echo -e "${RED}Token is required!${NC}"
            exit 1
        fi
        
        DOMAIN="${DUCKDNS_SUBDOMAIN}.duckdns.org"
        
        echo ""
        echo "Updating DuckDNS..."
        RESPONSE=$(curl -s "https://www.duckdns.org/update?domains=${DUCKDNS_SUBDOMAIN}&token=${DUCKDNS_TOKEN}&ip=${SERVER_IP}")
        
        if [[ "$RESPONSE" == "OK" ]]; then
            echo -e "${GREEN}✓ DuckDNS updated successfully!${NC}"
            echo "Domain: $DOMAIN → $SERVER_IP"
            
            # Setup auto-update cron
            (crontab -l 2>/dev/null | grep -v "duckdns.org.*update"; echo "*/5 * * * * curl -s 'https://www.duckdns.org/update?domains=${DUCKDNS_SUBDOMAIN}&token=${DUCKDNS_TOKEN}&ip=' >/dev/null 2>&1") | crontab -
            echo -e "${GREEN}✓ Auto-update enabled (every 5 minutes)${NC}"
            
            USE_TLS=true
            
            echo ""
            echo "Waiting for DNS propagation (10 seconds)..."
            sleep 10
        else
            echo -e "${RED}✗ DuckDNS update failed!${NC}"
            echo "Response: $RESPONSE"
            exit 1
        fi
        ;;
    2)
        # Custom domain
        echo ""
        DOMAIN=$(prompt_input "Enter your domain name" "")
        if [ -z "$DOMAIN" ]; then
            echo -e "${RED}Domain is required!${NC}"
            exit 1
        fi
        
        echo ""
        echo "Checking DNS..."
        # Force IPv4 resolution
        RESOLVED_IP=$(dig +short -4 $DOMAIN @8.8.8.8 | grep -E '^[0-9.]+$' | head -1)
        echo "Your domain resolves to: $RESOLVED_IP"
        echo "Your server IPv4: $SERVER_IP"
        
        if [ "$SERVER_IP" != "$RESOLVED_IP" ]; then
            echo -e "${YELLOW}⚠️  Warning: Domain doesn't point to this server!${NC}"
            read -p "Continue anyway? (y/n) [n]: " continue_choice
            if [[ "$continue_choice" != "y" ]]; then
                exit 1
            fi
        fi
        
        USE_TLS=true
        ;;
    3)
        # IP only
        DOMAIN=$SERVER_IP
        USE_TLS=false
        echo ""
        echo -e "${YELLOW}Using IP: $SERVER_IP (No TLS)${NC}"
        ;;
    *)
        echo -e "${RED}Invalid option!${NC}"
        exit 1
        ;;
esac

# Port configuration
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}Step 2: Server Configuration${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
PORT=$(prompt_input "Enter server port" "443")

# Password
DEFAULT_PASS=$(openssl rand -base64 16 | tr -d "=+/" | cut -c1-16)
PASSWORD=$(prompt_input "Enter password" "$DEFAULT_PASS")

# Encryption method
echo ""
echo "Choose encryption method:"
echo -e "${GREEN}1)${NC} aes-256-gcm ${CYAN}[RECOMMENDED - Best for v2rayNG]${NC}"
echo -e "${GREEN}2)${NC} aes-128-gcm (Faster)"
echo -e "${GREEN}3)${NC} aes-256-cfb (Most compatible)"
echo -e "${GREEN}4)${NC} chacha20-ietf-poly1305 (Modern)"
read -p "Choose [1]: " method_choice

case ${method_choice:-1} in
    2) METHOD="aes-128-gcm" ;;
    3) METHOD="aes-256-cfb" ;;
    4) METHOD="chacha20-ietf-poly1305" ;;
    *) METHOD="aes-256-gcm" ;;
esac

# V2Ray path
V2RAY_PATH=$(prompt_input "Enter WebSocket path" "/v2ray")

# Summary
echo ""
echo -e "${GREEN}╔════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║          Configuration Summary                 ║${NC}"
echo -e "${GREEN}╠════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC} Server:    ${CYAN}${DOMAIN}${NC}"
echo -e "${GREEN}║${NC} Port:      ${CYAN}${PORT}${NC}"
echo -e "${GREEN}║${NC} Password:  ${CYAN}${PASSWORD}${NC}"
echo -e "${GREEN}║${NC} Method:    ${CYAN}${METHOD}${NC}"
echo -e "${GREEN}║${NC} TLS:       ${CYAN}$([ "$USE_TLS" = true ] && echo "Enabled" || echo "Disabled")${NC}"
echo -e "${GREEN}║${NC} Path:      ${CYAN}${V2RAY_PATH}${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════════╝${NC}"
echo ""
read -p "Continue with installation? (y/n) [y]: " confirm
if [[ "$confirm" != "" && "$confirm" != "y" && "$confirm" != "Y" ]]; then
    echo "Installation cancelled."
    exit 1
fi

# Installation starts
echo ""
echo -e "${CYAN}═══════════════════════════════════════${NC}"
echo -e "${CYAN}Starting Installation...${NC}"
echo -e "${CYAN}═══════════════════════════════════════${NC}"
echo ""

# Update and install packages
echo -e "${YELLOW}[1/8]${NC} Updating system..."
apt update -qq

echo -e "${YELLOW}[2/8]${NC} Installing required packages..."
apt install -y shadowsocks-libev wget qrencode curl socat coreutils dnsutils 2>&1 | grep -v "Reading database"

# Install v2ray-plugin
echo -e "${YELLOW}[3/8]${NC} Installing V2Ray plugin..."
if [ ! -f "/usr/bin/v2ray" ] || [ "$RECONFIG" = false ]; then
    wget -q --show-progress -O /tmp/v2ray-plugin.tar.gz "https://github.com/shadowsocks/v2ray-plugin/releases/download/v1.3.1/v2ray-plugin-linux-amd64-v1.3.1.tar.gz"
    tar -zxf /tmp/v2ray-plugin.tar.gz -C /tmp/
    mv /tmp/v2ray-plugin_linux_amd64 /usr/bin/v2ray
    chmod +x /usr/bin/v2ray
    rm /tmp/v2ray-plugin.tar.gz
    echo -e "${GREEN}✓ V2Ray plugin installed${NC}"
else
    echo -e "${GREEN}✓ V2Ray plugin already installed${NC}"
fi

# Setup TLS if needed
PLUGIN_OPTS="server;path=$V2RAY_PATH"
if [ "$USE_TLS" = true ]; then
    echo -e "${YELLOW}[4/8]${NC} Setting up TLS certificate..."
    
    # Install acme.sh
    if [ ! -d "/root/.acme.sh" ]; then
        echo "Installing acme.sh..."
        curl -s https://get.acme.sh | sh -s email=admin@${DOMAIN} > /dev/null 2>&1
        source ~/.bashrc
    fi
    
    # Stop any service using port 80
    systemctl stop shadowsocks-libev-server@config 2>/dev/null
    lsof -ti:80 | xargs kill -9 2>/dev/null
    
    # Open port 80 temporarily
    if command -v ufw &> /dev/null; then
        ufw allow 80/tcp > /dev/null 2>&1
    fi
    
    # Issue certificate
    echo "Requesting certificate from Let's Encrypt..."
    /root/.acme.sh/acme.sh --issue -d "$DOMAIN" --standalone --httpport 80 --force 2>&1 | tail -5
    
    CERT_PATH="/root/.acme.sh/$DOMAIN/fullchain.cer"
    KEY_PATH="/root/.acme.sh/$DOMAIN/$DOMAIN.key"
    
    if [ -f "$CERT_PATH" ]; then
        echo -e "${GREEN}✓ Certificate issued successfully${NC}"
        PLUGIN_OPTS="server;tls;host=$DOMAIN;path=$V2RAY_PATH;cert=$CERT_PATH;key=$KEY_PATH"
        
        # Setup auto-renewal
        (crontab -l 2>/dev/null | grep -v "acme.sh.*renew"; echo "0 0 * * * /root/.acme.sh/acme.sh --cron --home /root/.acme.sh > /dev/null") | crontab -
        echo -e "${GREEN}✓ Auto-renewal configured${NC}"
        
        # Close port 80
        if command -v ufw &> /dev/null; then
            ufw delete allow 80/tcp > /dev/null 2>&1
        fi
    else
        echo -e "${RED}✗ Certificate issuance failed${NC}"
        echo -e "${YELLOW}Falling back to non-TLS mode...${NC}"
        USE_TLS=false
        PLUGIN_OPTS="server;path=$V2RAY_PATH"
    fi
else
    echo -e "${YELLOW}[4/8]${NC} Skipping TLS (not requested)"
fi

# Create config
echo -e "${YELLOW}[5/8]${NC} Creating Shadowsocks configuration..."
mkdir -p /etc/shadowsocks-libev
tee /etc/shadowsocks-libev/config.json > /dev/null << EOF
{
  "server":"0.0.0.0",
  "server_port":$PORT,
  "local_port":1080,
  "password":"$PASSWORD",
  "timeout":300,
  "method":"$METHOD",
  "fast_open":false,
  "reuse_port":true,
  "no_delay":true,
  "plugin":"v2ray",
  "plugin_opts":"$PLUGIN_OPTS"
}
EOF
echo -e "${GREEN}✓ Configuration created${NC}"

# Fix systemd environment
echo -e "${YELLOW}[6/8]${NC} Configuring systemd service..."
mkdir -p /etc/systemd/system/shadowsocks-libev-server@.service.d/
tee /etc/systemd/system/shadowsocks-libev-server@.service.d/override.conf > /dev/null << 'EOF'
[Service]
Environment="HOME=/root"
EOF
echo -e "${GREEN}✓ Systemd override created${NC}"

# Start service
echo -e "${YELLOW}[7/8]${NC} Starting Shadowsocks service..."
systemctl daemon-reload
systemctl stop shadowsocks-libev.service 2>/dev/null
systemctl disable shadowsocks-libev.service 2>/dev/null
systemctl enable shadowsocks-libev-server@config > /dev/null 2>&1
systemctl start shadowsocks-libev-server@config

sleep 3

# Configure firewall
echo -e "${YELLOW}[8/8]${NC} Configuring firewall..."
if command -v ufw &> /dev/null; then
    ufw allow $PORT/tcp > /dev/null 2>&1
    echo -e "${GREEN}✓ Port $PORT opened in firewall${NC}"
fi

# Check service status
echo ""
if systemctl is-active --quiet shadowsocks-libev-server@config; then
    echo -e "${GREEN}✓✓✓ Shadowsocks service is RUNNING! ✓✓✓${NC}"
else
    echo -e "${RED}✗ Service failed to start!${NC}"
    echo ""
    echo "Checking logs..."
    journalctl -u shadowsocks-libev-server@config -n 20 --no-pager
    exit 1
fi

# Generate connection URIs for different clients
# Standard SIP002 format (works with most clients)
USERINFO_BASE64=$(echo -n "$METHOD:$PASSWORD" | base64 -w 0)

if [ "$USE_TLS" = true ]; then
    # With TLS - v2rayNG format
    V2RAYNG_LINK="ss://${USERINFO_BASE64}@${DOMAIN}:${PORT}?plugin=v2ray-plugin%3Btls%3Bhost%3D${DOMAIN}%3Bpath%3D${V2RAY_PATH}#v2rayNG-TLS"
    
    # Shadowrocket format (alternative encoding)
    SS_URI=$(echo -n "$METHOD:$PASSWORD@$DOMAIN:$PORT" | base64 -w 0)
    SHADOWROCKET_LINK="ss://${SS_URI}?plugin=v2ray-plugin%3Btls%3Bhost%3D${DOMAIN}%3Bpath%3D${V2RAY_PATH}#Shadowrocket-TLS"
    
    TLS_STATUS="Enabled ✓"
    PLUGIN_ARGS="tls;host=$DOMAIN;path=$V2RAY_PATH"
else
    # Without TLS - v2rayNG format
    V2RAYNG_LINK="ss://${USERINFO_BASE64}@${DOMAIN}:${PORT}?plugin=v2ray-plugin%3Bpath%3D${V2RAY_PATH}#v2rayNG"
    
    # Shadowrocket format
    SS_URI=$(echo -n "$METHOD:$PASSWORD@$DOMAIN:$PORT" | base64 -w 0)
    SHADOWROCKET_LINK="ss://${SS_URI}?plugin=v2ray-plugin%3Bpath%3D${V2RAY_PATH}#Shadowrocket"
    
    TLS_STATUS="Disabled"
    PLUGIN_ARGS="path=$V2RAY_PATH"
fi

# Final output
clear
echo -e "${GREEN}╔════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║                                                ║${NC}"
echo -e "${GREEN}║        🎉 Installation Complete! 🎉           ║${NC}"
echo -e "${GREEN}║                                                ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "${CYAN}╔════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║            Connection Details                  ║${NC}"
echo -e "${CYAN}╠════════════════════════════════════════════════╣${NC}"
echo -e "${CYAN}║${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}Server:${NC}      ${GREEN}$DOMAIN${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}Port:${NC}        ${GREEN}$PORT${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}Password:${NC}    ${GREEN}$PASSWORD${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}Method:${NC}      ${GREEN}$METHOD${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}TLS:${NC}         ${GREEN}$TLS_STATUS${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}Plugin:${NC}      ${GREEN}v2ray-plugin${NC}"
echo -e "${CYAN}║${NC}"
echo -e "${CYAN}╚════════════════════════════════════════════════╝${NC}"
echo ""

# Show v2rayNG format first (primary target)
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo -e "${BLUE}v2rayNG / v2box Connection (RECOMMENDED)${NC}"
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo ""
echo -e "${CYAN}$V2RAYNG_LINK${NC}"
echo ""
echo -e "${YELLOW}QR Code for v2rayNG/v2box:${NC}"
echo ""
qrencode -t ANSIUTF8 -m 1 "$V2RAYNG_LINK"
echo ""

# Show Shadowrocket format as alternative
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo -e "${BLUE}Shadowrocket Connection (iOS - Alternative)${NC}"
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo ""
echo -e "${CYAN}$SHADOWROCKET_LINK${NC}"
echo ""
echo -e "${YELLOW}QR Code for Shadowrocket:${NC}"
echo ""
qrencode -t ANSIUTF8 -m 1 "$SHADOWROCKET_LINK"
echo ""

# Manual configuration guide
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo -e "${BLUE}Manual Configuration (If QR code doesn't work)${NC}"
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo ""
echo "1. Open v2rayNG or v2box"
echo "2. Click '+' → 'Shadowsocks'"
echo "3. Enter these details:"
echo ""
echo "   ${YELLOW}Address:${NC}           $DOMAIN"
echo "   ${YELLOW}Port:${NC}              $PORT"
echo "   ${YELLOW}Password:${NC}          $PASSWORD"
echo "   ${YELLOW}Encryption:${NC}        $METHOD"
echo "   ${YELLOW}Plugin:${NC}            v2ray-plugin"
echo "   ${YELLOW}Plugin Options:${NC}    $PLUGIN_ARGS"
echo ""
echo "4. Save and connect!"
echo ""

# Save all formats
CONFIG_FILE="/root/shadowsocks-v2box.txt"
tee "$CONFIG_FILE" > /dev/null << EOF
═══════════════════════════════════════════════════
    Shadowsocks Connection (v2box Optimized)
═══════════════════════════════════════════════════
Generated: $(date)

Server:      $DOMAIN
Port:        $PORT
Password:    $PASSWORD
Method:      $METHOD
TLS:         $TLS_STATUS
Plugin:      v2ray-plugin
Path:        $V2RAY_PATH

═══════════════════════════════════════════════════
v2rayNG / v2box URI:
═══════════════════════════════════════════════════
$V2RAYNG_LINK

═══════════════════════════════════════════════════
Shadowrocket URI:
═══════════════════════════════════════════════════
$SHADOWROCKET_LINK

═══════════════════════════════════════════════════
Manual Configuration:
═══════════════════════════════════════════════════
Server Address:    $DOMAIN
Server Port:       $PORT
Password:          $PASSWORD
Encryption Method: $METHOD
Plugin:            v2ray-plugin
Plugin Options:    $PLUGIN_ARGS

═══════════════════════════════════════════════════
Service Management:
═══════════════════════════════════════════════════
Status:      systemctl status shadowsocks-libev-server@config
Restart:     systemctl restart shadowsocks-libev-server@config
Stop:        systemctl stop shadowsocks-libev-server@config
Start:       systemctl start shadowsocks-libev-server@config
Logs:        journalctl -u shadowsocks-libev-server@config -f

Configuration Files:
- Config: /etc/shadowsocks-libev/config.json
- V2Ray:  /usr/bin/v2ray
$([ "$USE_TLS" = true ] && echo "- Cert:   $CERT_PATH")

═══════════════════════════════════════════════════
To Reconfigure:
═══════════════════════════════════════════════════
Run this script again: sudo $0

═══════════════════════════════════════════════════
EOF

echo -e "${GREEN}✓ All details saved to: $CONFIG_FILE${NC}"
echo ""
echo -e "${YELLOW}════════════════════════════════════════${NC}"
echo -e "${YELLOW}Quick Start Guide:${NC}"
echo -e "${YELLOW}════════════════════════════════════════${NC}"
echo ""
echo -e "${CYAN}For v2rayNG/v2box (Android):${NC}"
echo "1. Install v2rayNG or v2box from Play Store"
echo "2. Scan the FIRST QR code above"
echo "3. Or enter details manually (see guide above)"
echo "4. Connect!"
echo ""
echo -e "${CYAN}For Shadowrocket (iOS):${NC}"
echo "1. Open Shadowrocket"
echo "2. Scan the SECOND QR code"
echo "3. Connect!"
echo ""
echo -e "${CYAN}Need to change settings?${NC}"
echo "• Run this script again: ${GREEN}sudo $0${NC}"
echo ""
echo -e "${CYAN}Troubleshooting:${NC}"
echo "• View logs: ${GREEN}journalctl -u shadowsocks-libev-server@config -f${NC}"
echo "• Restart:   ${GREEN}systemctl restart shadowsocks-libev-server@config${NC}"
echo "• Status:    ${GREEN}systemctl status shadowsocks-libev-server@config${NC}"
echo ""
echo -e "${GREEN}🚀 Ready to test on your v2box client!${NC}"
echo ""
#!/usr/bin/env bash
# Usage: setup_route.sh ROBOT_IP
# Routes the robot's internal subnet through the robot. Uses sudo only when a change is needed.
set -eo pipefail

ROBOT_IP="$1"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$HERE/settings.env"

# Site route: add only if this laptop has no route for that subnet yet
if [ -z "$(ip -4 route show exact "$SITE_SUBNET")" ]; then
    sudo ip route add "$SITE_SUBNET" via "$SITE_GATEWAY" 2>/dev/null \
        || echo "⚠️  Site route $SITE_SUBNET via $SITE_GATEWAY not added (gateway not reachable from here)."
fi

current="$(ip -4 route show exact "$ROBOT_SUBNET")"

# Plugged directly into the robot network: leave the connected route alone
if grep -q "scope link" <<<"$current"; then
    echo "✅ Already directly on $ROBOT_SUBNET, no route needed."
    exit 0
fi

if grep -qF "via $ROBOT_IP " <<<"$current "; then
    echo "✅ Route $ROBOT_SUBNET via $ROBOT_IP already set."
    exit 0
fi

# The robot must be on the same network as this laptop to act as a gateway
path="$(ip -4 route get "$ROBOT_IP" 2>/dev/null || true)"
if [ -z "$path" ] || grep -q " via " <<<"$path"; then
    echo "❌ $ROBOT_IP is not on a network this laptop is directly connected to."
    echo "   Join the robot's Wi-Fi/LAN and check the IP."
    exit 1
fi

echo "🛠️  Setting route $ROBOT_SUBNET via $ROBOT_IP (sudo)..."
sudo ip route replace "$ROBOT_SUBNET" via "$ROBOT_IP"

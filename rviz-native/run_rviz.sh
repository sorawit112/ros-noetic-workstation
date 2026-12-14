#!/usr/bin/env bash
# Usage: ./run_rviz.sh [ROBOT_NAME] [CONFIG] [ROBOT_IP] [--no-route]
# Arguments can be in any order. Anything missing is asked for.
set -eo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/settings.env"

ROBOT="" CONFIG="" ROBOT_IP="" ROUTE=1
IP_RE='^([0-9]{1,3}\.){3}[0-9]{1,3}$'

find_config() {  # case-insensitive match against config/*.rviz
    local f name
    for f in "$HERE"/config/*.rviz; do
        name="$(basename "$f" .rviz)"
        if [ "${name,,}" = "${1,,}" ]; then echo "$name"; return 0; fi
    done
    return 1
}

list_configs() { for f in "$HERE"/config/*.rviz; do basename "$f" .rviz; done | paste -sd' '; }

for arg in "$@"; do
    if [ "$arg" = "--no-route" ]; then ROUTE=0
    elif [[ "$arg" =~ $IP_RE ]]; then ROBOT_IP="$arg"
    elif match="$(find_config "$arg")"; then CONFIG="$match"
    else ROBOT="$arg"
    fi
done
set --

if [ ! -f /opt/ros/noetic/setup.bash ]; then
    echo "❌ ROS Noetic not found. See README.md (Requirements)."
    exit 1
fi

[ -n "$ROBOT" ] || read -rp "Robot name (e.g. TCF_BOX_1): " ROBOT
if ! [[ "$ROBOT" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]]; then
    echo "❌ '$ROBOT' is not a valid ROS namespace (letters, digits, underscore)."
    exit 1
fi

while [ -z "$CONFIG" ]; do
    read -rp "Config ($(list_configs)): " answer
    CONFIG="$(find_config "$answer")" || CONFIG=""
done

# Robot IP: command line, then robots.conf, then ask
[ -n "$ROBOT_IP" ] || ROBOT_IP="$(awk -v n="$ROBOT" '$1==n {print $2; exit}' "$HERE/robots.conf" | tr -d '\r')"
if [ -z "$ROBOT_IP" ]; then
    read -rp "IP of $ROBOT: " ROBOT_IP
    [[ "$ROBOT_IP" =~ $IP_RE ]] || { echo "❌ Not an IP address: $ROBOT_IP"; exit 1; }
    read -rp "Save to robots.conf? [y/N] " save
    if [[ "${save,,}" == y* ]]; then printf '\n%s %s\n' "$ROBOT" "$ROBOT_IP" >> "$HERE/robots.conf"; fi
fi
[[ "$ROBOT_IP" =~ $IP_RE ]] || { echo "❌ Bad IP for $ROBOT in robots.conf: $ROBOT_IP"; exit 1; }

echo "🤖 $ROBOT  🔧 $CONFIG  🌐 $ROBOT_IP"

[ "$ROUTE" = 0 ] || bash "$HERE/scripts/setup_route.sh" "$ROBOT_IP"

# ROS network environment
MASTER_HOST="${ROS_MASTER_URI#*://}"; MASTER_HOST="${MASTER_HOST%%:*}"
MASTER_PORT="${ROS_MASTER_URI##*:}"; MASTER_PORT="${MASTER_PORT%/}"

if [ -z "$MY_ROS_IP" ]; then
    MY_ROS_IP="$(ip -4 route get "$MASTER_HOST" 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -n1)"
fi
[ -n "$MY_ROS_IP" ] || { echo "❌ Cannot detect this laptop's IP. Set MY_ROS_IP in settings.env."; exit 1; }

source /opt/ros/noetic/setup.bash
unset ROS_HOSTNAME
export ROS_MASTER_URI ROS_IP="$MY_ROS_IP" DISABLE_ROS1_EOL_WARNINGS=1
echo "📡 ROS_MASTER_URI=$ROS_MASTER_URI  ROS_IP=$ROS_IP"

if ! timeout 3 bash -c "</dev/tcp/$MASTER_HOST/$MASTER_PORT" 2>/dev/null; then
    echo "⚠️  ROS master not answering on $MASTER_HOST:$MASTER_PORT. RViz will wait for it."
fi

mkdir -p "$HERE/generated"
TARGET="$HERE/generated/${CONFIG}__${ROBOT}.rviz"
python3 "$HERE/scripts/rename_ns.py" "$HERE/config/$CONFIG.rviz" "$TARGET" "$ROBOT"

exec rosrun rviz rviz -d "$TARGET"

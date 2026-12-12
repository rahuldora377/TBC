
#!/usr/bin/env bash

# ============================================================
# THINKPAD BATTERY CONTROL
# Industrial Edition | Version 3.0
# ThinkPad ACPI
# ============================================================

set -u

VERSION="3.0.0"
APP="THINKPAD BATTERY CONTROL"

CONFIG="/etc/thinkpad-battery.conf"
SERVICE="thinkpad-battery.service"
UNIT="/etc/systemd/system/$SERVICE"
HELPER="/usr/local/sbin/thinkpad-battery-apply"

# -------------------- COLORS -------------------------------

RESET='\033[0m'
BOLD='\033[1m'
DIM='\033[2m'

CYAN='\033[38;5;45m'
GREEN='\033[38;5;82m'
YELLOW='\033[38;5;220m'
RED='\033[38;5;196m'
WHITE='\033[38;5;255m'
GRAY='\033[38;5;245m'

# -------------------- ROOT ACCESS --------------------------

if [[ $EUID -ne 0 ]]; then
    echo "Requesting administrator privileges..."
    sudo -v || exit 1
    exec sudo bash "$0" "$@"
fi

# -------------------- BATTERY DETECTION --------------------

BATTERIES=()

detect_batteries() {
    BATTERIES=()

    for b in /sys/class/power_supply/BAT*; do
        [[ -d "$b" ]] || continue
        [[ -f "$b/charge_control_start_threshold" ]] || continue
        [[ -f "$b/charge_control_end_threshold" ]] || continue

        BATTERIES+=("$b")
    done
}

detect_batteries

if (( ${#BATTERIES[@]} == 0 )); then
    echo -e "${RED}ERROR: No compatible ThinkPad battery found.${RESET}"
    exit 1
fi

BAT="${BATTERIES[0]}"
BAT_NAME=$(basename "$BAT")

# -------------------- UI HELPERS ---------------------------

cleanup() {
    tput cnorm 2>/dev/null || true
    printf '%b' "$RESET"
    clear
}

trap cleanup EXIT INT TERM

pause() {
    echo
    read -rp "  Press ENTER to continue..."
}

line() {
    echo -e "  ${GRAY}──────────────────────────────────────────────────────────${RESET}"
}

read_value() {
    [[ -r "$1" ]] && cat "$1" || echo "N/A"
}

# -------------------- SYSTEMD STATUS -----------------------

persistence_enabled() {
    systemctl is-enabled --quiet "$SERVICE" 2>/dev/null
}

# -------------------- BATTERY DATA -------------------------

get_battery_data() {
    CAPACITY=$(read_value "$BAT/capacity")
    STATUS=$(read_value "$BAT/status")

    START=$(read_value "$BAT/charge_control_start_threshold")
    STOP=$(read_value "$BAT/charge_control_end_threshold")

    MODEL=$(read_value "$BAT/model_name")
    SERIAL=$(read_value "$BAT/serial_number")

    ENERGY_FULL=$(read_value "$BAT/energy_full")
    ENERGY_DESIGN=$(read_value "$BAT/energy_full_design")

    HEALTH="N/A"

    if [[ "$ENERGY_FULL" =~ ^[0-9]+$ ]] &&
       [[ "$ENERGY_DESIGN" =~ ^[0-9]+$ ]] &&
       (( ENERGY_DESIGN > 0 )); then

        HEALTH=$(( ENERGY_FULL * 100 / ENERGY_DESIGN ))
    fi

    [[ "$MODEL" == "N/A" ]] && MODEL="ThinkPad Battery"
}

# -------------------- CONFIGURATION ------------------------

save_config() {
    local start="$1"
    local stop="$2"
    local battery="$3"

    cat > "$CONFIG" <<EOF
START_THRESHOLD=$start
STOP_THRESHOLD=$stop
BATTERY=$battery
EOF

    chmod 600 "$CONFIG"
}

# -------------------- APPLY THRESHOLDS ---------------------

apply_threshold() {
    local start="$1"
    local stop="$2"

    if ! [[ "$start" =~ ^[0-9]+$ && "$stop" =~ ^[0-9]+$ ]]; then
        echo -e "  ${RED}ERROR: Numeric values required.${RESET}"
        return 1
    fi

    if (( start < 0 || stop > 100 || start >= stop )); then
        echo -e "  ${RED}ERROR: Invalid threshold range.${RESET}"
        return 1
    fi

    local old_start old_stop

    old_start=$(read_value "$BAT/charge_control_start_threshold")
    old_stop=$(read_value "$BAT/charge_control_end_threshold")

    echo
    echo -e "  ${YELLOW}Applying configuration...${RESET}"

    # Temporarily lower start threshold to avoid
    # conflicts when changing between profiles.

    if ! echo 0 > "$BAT/charge_control_start_threshold"; then
        echo -e "  ${RED}Failed to update start threshold.${RESET}"
        return 1
    fi

    if ! echo "$stop" > "$BAT/charge_control_end_threshold"; then
        echo -e "  ${RED}Failed to update stop threshold.${RESET}"

        echo "$old_stop" > "$BAT/charge_control_end_threshold" 2>/dev/null || true
        echo "$old_start" > "$BAT/charge_control_start_threshold" 2>/dev/null || true
        return 1
    fi

    if ! echo "$start" > "$BAT/charge_control_start_threshold"; then
        echo -e "  ${RED}Failed to update start threshold.${RESET}"

        echo "$old_stop" > "$BAT/charge_control_end_threshold" 2>/dev/null || true
        echo "$old_start" > "$BAT/charge_control_start_threshold" 2>/dev/null || true
        return 1
    fi

    echo
    echo -e "  ${GREEN}${BOLD}CONFIGURATION APPLIED${RESET}"
    echo -e "  Start charging: ${CYAN}${start}%${RESET}"
    echo -e "  Stop charging : ${GREEN}${stop}%${RESET}"

    # Update saved settings if persistence is enabled.
    if persistence_enabled; then
        save_config "$start" "$stop" "$BAT_NAME"
        echo -e "  ${GREEN}Boot configuration updated.${RESET}"
    fi

    return 0
}

# -------------------- SYSTEMD INSTALLATION -----------------

install_persistence() {

    get_battery_data

    echo
    echo -e "  ${YELLOW}Installing boot persistence...${RESET}"

    # Save current settings.
    save_config "$START" "$STOP" "$BAT_NAME"

    # Create boot helper.
    cat > "$HELPER" <<'HELPER_EOF'
#!/usr/bin/env bash

set -euo pipefail

CONFIG="/etc/thinkpad-battery.conf"

if [[ ! -r "$CONFIG" ]]; then
    echo "Battery configuration missing."
    exit 1
fi

source "$CONFIG"

# Validate configuration.
[[ "${START_THRESHOLD:-}" =~ ^[0-9]+$ ]] || exit 1
[[ "${STOP_THRESHOLD:-}" =~ ^[0-9]+$ ]] || exit 1
[[ "${BATTERY:-}" =~ ^BAT[0-9]+$ ]] || exit 1

START="$START_THRESHOLD"
STOP="$STOP_THRESHOLD"

(( START < STOP && STOP <= 100 )) || exit 1

BAT="/sys/class/power_supply/$BATTERY"

if [[ ! -d "$BAT" ]]; then
    echo "Battery device not found: $BATTERY"
    exit 1
fi

START_FILE="$BAT/charge_control_start_threshold"
STOP_FILE="$BAT/charge_control_end_threshold"

if [[ ! -w "$START_FILE" || ! -w "$STOP_FILE" ]]; then
    echo "Battery threshold controls unavailable."
    exit 1
fi

# Apply thresholds safely.
echo 0 > "$START_FILE"
echo "$STOP" > "$STOP_FILE"
echo "$START" > "$START_FILE"

logger -t thinkpad-battery \
    "Restored $BATTERY charging thresholds: $START-$STOP"

echo "Battery thresholds restored: $START-$STOP"
HELPER_EOF

    chmod 755 "$HELPER"

    # Create systemd unit.
    cat > "$UNIT" <<EOF
[Unit]
Description=ThinkPad Battery Charging Threshold Controller
Documentation=man:systemd.service(5)
After=local-fs.target systemd-udev-settle.service
Wants=systemd-udev-settle.service

[Service]
Type=oneshot
ExecStart=$HELPER
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

    chmod 644 "$UNIT"

    systemctl daemon-reload

    if systemctl enable --now "$SERVICE"; then
        echo
        echo -e "  ${GREEN}${BOLD}BOOT PERSISTENCE ENABLED${RESET}"
        echo "  Configuration: $CONFIG"
        echo "  Service: $SERVICE"
        echo "  Your current thresholds will be restored at boot."
        return 0
    else
        echo -e "  ${RED}Systemd installation failed.${RESET}"
        return 1
    fi
}

# -------------------- DISABLE PERSISTENCE ------------------

disable_persistence() {

    echo
    echo -e "  ${YELLOW}Disabling boot persistence...${RESET}"

    systemctl disable --now "$SERVICE" 2>/dev/null || true

    rm -f "$UNIT"
    rm -f "$HELPER"
    rm -f "$CONFIG"

    systemctl daemon-reload
    systemctl reset-failed "$SERVICE" 2>/dev/null || true

    echo
    echo -e "  ${GREEN}Boot persistence disabled.${RESET}"
    echo "  Current battery thresholds have not been changed."
}

# -------------------- DASHBOARD ----------------------------

dashboard() {

    get_battery_data

    clear

    echo
    echo -e "  ${CYAN}${BOLD}╔═══════════════════════════════════════════════════════════╗${RESET}"
    echo -e "  ${CYAN}${BOLD}║                                                           ║${RESET}"
    echo -e "  ${CYAN}${BOLD}║          THINKPAD / BATTERY CONTROL SYSTEM                ║${RESET}"
    echo -e "  ${CYAN}${BOLD}║                                                           ║${RESET}"
    echo -e "  ${CYAN}${BOLD}╚═══════════════════════════════════════════════════════════╝${RESET}"

    echo
    echo -e "  ${DIM}INDUSTRIAL HARDWARE MANAGEMENT       VERSION $VERSION${RESET}"
    echo -e "  ${DIM}DEVICE: $BAT_NAME${RESET}"

    line

    echo
    echo -e "  ${WHITE}${BOLD}01 / BATTERY TELEMETRY${RESET}"
    echo

    echo -e "  ${GRAY}BATTERY LEVEL${RESET}"

    local width=30
    local filled=0

    if [[ "$CAPACITY" =~ ^[0-9]+$ ]] && (( CAPACITY <= 100 )); then
        filled=$(( CAPACITY * width / 100 ))
    fi

    printf "  ["

    for ((i=0; i<width; i++)); do
        if (( i < filled )); then
            printf "${GREEN}█${RESET}"
        else
            printf "${GRAY}░${RESET}"
        fi
    done

    echo -e "] ${BOLD}${CAPACITY}%${RESET}"

    echo
    printf "  %-24s ${CYAN}%s${RESET}\n" "Battery device" "$BAT_NAME"
    printf "  %-24s ${WHITE}%s${RESET}\n" "Model" "$MODEL"
    printf "  %-24s ${YELLOW}%s${RESET}\n" "Power status" "$STATUS"
    printf "  %-24s ${GREEN}%s%%${RESET}\n" "Battery health" "$HEALTH"

    echo
    line

    echo
    echo -e "  ${WHITE}${BOLD}02 / CHARGING PARAMETERS${RESET}"
    echo

    printf "  %-24s ${CYAN}%s%%${RESET}\n" "Start threshold" "$START"
    printf "  %-24s ${GREEN}%s%%${RESET}\n" "Stop threshold" "$STOP"

    echo
    line

    echo
    echo -e "  ${WHITE}${BOLD}03 / BOOT PERSISTENCE${RESET}"
    echo

    if persistence_enabled; then
        echo -e "  Status: ${GREEN}${BOLD}ENABLED${RESET}"
    else
        echo -e "  Status: ${RED}DISABLED${RESET}"
    fi

    echo
    line

    echo
    echo -e "  ${WHITE}${BOLD}04 / CONTROL CENTER${RESET}"
    echo

    echo -e "  ${CYAN}[1]${RESET} Charging profiles"
    echo -e "  ${CYAN}[2]${RESET} Custom configuration"
    echo -e "  ${CYAN}[3]${RESET} Battery diagnostics"
    echo -e "  ${CYAN}[4]${RESET} Select battery device"
    echo -e "  ${CYAN}[5]${RESET} Refresh dashboard"
    echo -e "  ${CYAN}[6]${RESET} Enable boot persistence"
    echo -e "  ${CYAN}[7]${RESET} Disable boot persistence"
    echo -e "  ${CYAN}[8]${RESET} Exit"

    echo
    line

    echo -e "  ${DIM}ADMINISTRATOR MODE | THINKPAD ACPI | SYSTEMD${RESET}"
}

# -------------------- PROFILE SELECTOR --------------------

profiles() {

    clear

    echo
    echo -e "  ${CYAN}${BOLD}CHARGING PROFILE SELECTOR${RESET}"
    line

    echo
    echo -e "  ${CYAN}[1]${RESET} Maximum Preservation   ${GREEN}55% - 60%${RESET}"
    echo -e "  ${CYAN}[2]${RESET} Balanced               ${GREEN}75% - 80%${RESET}"
    echo -e "  ${CYAN}[3]${RESET} Extended Usage         ${GREEN}80% - 85%${RESET}"
    echo -e "  ${CYAN}[4]${RESET} Full Charge            ${GREEN}95% - 100%${RESET}"
    echo -e "  ${CYAN}[5]${RESET} Back"

    echo

    read -rp "  Select profile: " choice

    case "$choice" in
        1) apply_threshold 55 60 ;;
        2) apply_threshold 75 80 ;;
        3) apply_threshold 80 85 ;;
        4) apply_threshold 95 100 ;;
        5) return ;;
        *) echo -e "  ${RED}Invalid selection.${RESET}" ;;
    esac

    pause
}

# -------------------- CUSTOM CONFIGURATION -----------------

custom_config() {

    get_battery_data

    clear

    echo
    echo -e "  ${CYAN}${BOLD}CUSTOM CONFIGURATION${RESET}"
    line

    echo
    echo "  Current start: $START%"
    echo "  Current stop : $STOP%"
    echo

    read -rp "  Start charging at (%): " start
    read -rp "  Stop charging at (%): " stop

    apply_threshold "$start" "$stop"

    pause
}

# -------------------- BATTERY DIAGNOSTICS ------------------

battery_information() {

    get_battery_data

    clear

    echo
    echo -e "  ${CYAN}${BOLD}BATTERY DIAGNOSTICS${RESET}"
    line

    echo
    printf "  %-28s %s\n" "Device" "$BAT_NAME"
    printf "  %-28s %s\n" "Model" "$MODEL"
    printf "  %-28s %s\n" "Serial number" "$SERIAL"
    printf "  %-28s %s%%\n" "Current capacity" "$CAPACITY"
    printf "  %-28s %s%%\n" "Battery health" "$HEALTH"
    printf "  %-28s %s\n" "Status" "$STATUS"
    printf "  %-28s %s%%\n" "Start threshold" "$START"
    printf "  %-28s %s%%\n" "Stop threshold" "$STOP"

    echo
    line

    echo
    echo -e "  ${WHITE}ADDITIONAL HARDWARE DATA${RESET}"
    echo

    for f in energy_now energy_full energy_full_design power_now voltage_now cycle_count; do
        if [[ -r "$BAT/$f" ]]; then
            printf "  %-28s %s\n" "$f" "$(cat "$BAT/$f")"
        fi
    done

    pause
}

# -------------------- BATTERY SELECTOR ---------------------

select_battery() {

    clear

    echo
    echo -e "  ${CYAN}${BOLD}BATTERY DEVICE SELECTOR${RESET}"
    line

    echo

    for i in "${!BATTERIES[@]}"; do
        echo -e "  ${CYAN}[$((i+1))]${RESET} $(basename "${BATTERIES[$i]}")"
    done

    echo

    read -rp "  Select device: " choice

    if [[ "$choice" =~ ^[0-9]+$ ]] &&
       (( choice >= 1 && choice <= ${#BATTERIES[@]} )); then

        BAT="${BATTERIES[$((choice-1))]}"
        BAT_NAME=$(basename "$BAT")

        echo -e "  ${GREEN}Selected: $BAT_NAME${RESET}"

        if persistence_enabled; then
            get_battery_data
            save_config "$START" "$STOP" "$BAT_NAME"
            echo "  Saved battery device to boot configuration."
        fi
    else
        echo -e "  ${RED}Invalid selection.${RESET}"
    fi

    pause
}

# -------------------- MAIN LOOP ----------------------------

while true; do

    dashboard

    echo

    read -rp "  SYSTEM COMMAND > " choice

    case "$choice" in

        1) profiles ;;

        2) custom_config ;;

        3) battery_information ;;

        4) select_battery ;;

        5) continue ;;

        6)
            install_persistence
            pause
            ;;

        7)
            disable_persistence
            pause
            ;;

        8)
            echo
            echo -e "  ${GREEN}Battery Control terminated.${RESET}"
            break
            ;;

        *)
            echo
            echo -e "  ${RED}Invalid command.${RESET}"
            sleep 1
            ;;

    esac

done

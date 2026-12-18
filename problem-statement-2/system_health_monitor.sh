#!/usr/bin/env bash

set -euo pipefail
export LC_ALL=C

# Configurable thresholds
CPU_THRESHOLD=${CPU_THRESHOLD:-80}
MEM_THRESHOLD=${MEM_THRESHOLD:-80}
DISK_THRESHOLD=${DISK_THRESHOLD:-80}
PROCESS_THRESHOLD=${PROCESS_THRESHOLD:-300}
DISK_PATH=${DISK_PATH:-/}

# Validate thresholds
for threshold in "$CPU_THRESHOLD" "$MEM_THRESHOLD" \
    "$DISK_THRESHOLD" "$PROCESS_THRESHOLD"; do

    if ! [[ "$threshold" =~ ^(0|[1-9][0-9]*)$ ]]; then
        echo "ERROR: Thresholds must be non-negative integers." >&2
        exit 2
    fi
done

for threshold in "$CPU_THRESHOLD" "$MEM_THRESHOLD" "$DISK_THRESHOLD"; do
    if (( threshold > 100 )); then
        echo "ERROR: Percentage thresholds must not exceed 100." >&2
        exit 2
    fi
done

# CPU utilization
cpu_snapshot() {
    local label user nice system idle iowait irq softirq steal guest guest_nice

    read -r label user nice system idle iowait irq softirq steal guest guest_nice < /proc/stat

    local idle_total=$((idle + iowait))
    local total=$((user + nice + system + idle + iowait + irq + softirq + steal))

    printf '%s %s\n' "$total" "$idle_total"
}

read -r total1 idle1 < <(cpu_snapshot)

sleep 1

read -r total2 idle2 < <(cpu_snapshot)

total_delta=$((total2 - total1))
idle_delta=$((idle2 - idle1))

if (( total_delta <= 0 )); then
    echo "ERROR: Unable to calculate CPU usage." >&2
    exit 2
fi

cpu=$((100 * (total_delta - idle_delta) / total_delta))

# Memory utilization
memory=$(awk '
    /^MemTotal:/ {total=$2}
    /^MemAvailable:/ {available=$2}
    END {
        if (total <= 0) exit 1
        printf "%d", 100 * (total-available)/total
    }
' /proc/meminfo)

# Disk utilization
disk=$(df -P -- "$DISK_PATH" | awk 'NR==2 {gsub(/%/, "", $5); print $5}')

# Total process count
processes=$(ps -e -o pid= | awk 'END {print NR+0}')

alert=0

# Compare metrics against thresholds
check_metric() {
    local name=$1 value=$2 threshold=$3 unit=$4

    if (( value >= threshold )); then
        printf '[ALERT] %s: %s%s (threshold: %s%s)\n' \
            "$name" "$value" "$unit" "$threshold" "$unit"

        alert=1
    else
        printf '[OK] %s: %s%s (threshold: %s%s)\n' \
            "$name" "$value" "$unit" "$threshold" "$unit"
    fi
}

# Generate health report
echo "System Health Report | $(date '+%F %T')"

check_metric "CPU usage" "$cpu" "$CPU_THRESHOLD" "%"
check_metric "Memory usage" "$memory" "$MEM_THRESHOLD" "%"
check_metric "Disk usage ($DISK_PATH)" "$disk" "$DISK_THRESHOLD" "%"
check_metric "Total processes" "$processes" "$PROCESS_THRESHOLD" ""

echo
echo "Top 5 processes by CPU usage:"

ps -eo pid,comm,%cpu,%mem --sort=-%cpu | awk 'NR <= 6'

exit "$alert"
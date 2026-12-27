#!/usr/bin/env bash
set -euo pipefail

METRICS_DIR="${METRICS_DIR:-/run/liquidctl-metrics}"
mkdir -p "$METRICS_DIR"

# Sample liquidctl status
status_output=$(timeout 5s liquidctl status --json 2>/dev/null || echo '[]')

if [ -z "$status_output" ] || [ "$status_output" = "[]" ]; then
  exit 0
fi

# Parse the JSON output and extract metrics
# liquidctl status returns an array of devices, each with status entries
# Format: [{ "bus": "...", "address": "...", "description": "...", "status": [...] }]

# Clear previous metrics
> "$METRICS_DIR/liquidctl_temperature.prom"
> "$METRICS_DIR/liquidctl_flow.prom"
> "$METRICS_DIR/liquidctl_fan.prom"

# Temperature (°C)
echo "$status_output" | jq -r '
  .[] | .status[] |
  select((.key | ascii_downcase) | test("temp")) |
  "liquid_temperature_celsius \(.value)"
' 2>/dev/null | while IFS= read -r line; do
  echo "$line" >> "$METRICS_DIR/liquidctl_temperature.prom"
done

# Flow rate (RPM)
echo "$status_output" | jq -r '
  .[] | .status[] |
  select((.key | ascii_downcase) | test("flow")) |
  "liquid_flow_rate_rpm \(.value)"
' 2>/dev/null | while IFS= read -r line; do
  echo "$line" >> "$METRICS_DIR/liquidctl_flow.prom"
done

# Fan and pump RPM
echo "$status_output" | jq -r '
  .[] | .status[] |
  select((.key | ascii_downcase) | test("fan|pump")) |
  "\(.key | ascii_downcase | gsub("[^a-z0-9_]"; "_"))_rpm \(.value)"
' 2>/dev/null | while IFS= read -r line; do
  echo "$line" >> "$METRICS_DIR/liquidctl_fan.prom"
done

# Add timestamp for tracking
echo "# TYPE liquidctl_scrape_timestamp counter" >> "$METRICS_DIR/liquidctl_temperature.prom"
echo "liquidctl_scrape_timestamp $(date +%s)" >> "$METRICS_DIR/liquidctl_temperature.prom"
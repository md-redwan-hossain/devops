#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo bash apply.sh"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

install -m 0644 "${SCRIPT_DIR}/iot.conf" /etc/mosquitto/conf.d/iot.conf

mkdir -p /etc/systemd/system/mosquitto.service.d
install -m 0644 "${SCRIPT_DIR}/systemd-override.conf" /etc/systemd/system/mosquitto.service.d/override.conf

install -m 0644 "${SCRIPT_DIR}/99-mosquitto.conf" /etc/sysctl.d/99-mosquitto.conf
sysctl --system >/dev/null

if [[ ! -f /etc/mosquitto/passwd ]]; then
  echo "Configs installed. Create /etc/mosquitto/passwd before starting Mosquitto:"
  echo "  sudo mosquitto_passwd -c /etc/mosquitto/passwd <username>"
  echo "  sudo chown root:mosquitto /etc/mosquitto/passwd && sudo chmod 0640 /etc/mosquitto/passwd"
  echo "  sudo systemctl daemon-reload && sudo systemctl restart mosquitto"
  exit 0
fi

chown root:mosquitto /etc/mosquitto/passwd
chmod 0640 /etc/mosquitto/passwd

systemctl daemon-reload
systemctl enable mosquitto
systemctl restart mosquitto

echo "Mosquitto status: $(systemctl is-active mosquitto)"
echo "LimitNOFILE: $(systemctl show mosquitto -p LimitNOFILE --value)"

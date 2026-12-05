#!/bin/bash
set -euo pipefail
# Служебная консоль PNETLab: не прерывать работающего человека.
if who | awk '{print $2}' | grep -qx tty1; then
  echo 'tty1 is occupied; leaving it unchanged'
  exit 0
fi
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin labadmin --noclear %I $TERM
EOF
systemctl daemon-reload
systemctl restart getty@tty1
printf 'PNETLab console ready; access is controlled by lab membership\n'

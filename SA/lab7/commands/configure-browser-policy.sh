#!/bin/bash
set -euo pipefail
mkdir -p /etc/opt/chrome/policies/managed
cat > /etc/opt/chrome/policies/managed/sa7.json <<'EOF'
{"PasswordManagerEnabled":false,"BrowserSignin":0}
EOF
sudo -u labadmin env DISPLAY=:0 XAUTHORITY=/home/labadmin/.Xauthority xrandr --output Virtual-1 --mode 1440x900

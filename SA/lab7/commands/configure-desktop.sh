#!/bin/bash
set -euo pipefail
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/50-sa7.conf <<'EOF'
[Seat:*]
autologin-user=labadmin
autologin-user-timeout=0
user-session=xfce
EOF
install -d -o labadmin -g labadmin /home/labadmin/.local/share/applications
cat > /home/labadmin/.local/share/applications/gajim19.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Gajim 1.9.5
Exec=/opt/gajim/venv/bin/gajim
Icon=org.gajim.Gajim
Categories=Network;InstantMessaging;
EOF
chown labadmin:labadmin /home/labadmin/.local/share/applications/gajim19.desktop
systemctl enable --now lightdm

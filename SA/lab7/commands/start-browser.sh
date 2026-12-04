#!/bin/bash
set -euo pipefail
install -d -o labadmin -g labadmin /home/labadmin/sa7-browser-alice /home/labadmin/.pki /home/labadmin/.pki/nssdb
if ! test -f /home/labadmin/.pki/nssdb/cert9.db; then sudo -u labadmin certutil -N -d sql:/home/labadmin/.pki/nssdb --empty-password; fi
sudo -u labadmin certutil -A -d sql:/home/labadmin/.pki/nssdb -n 'SA7 Lab CA' -t 'C,,' -i /usr/local/share/ca-certificates/sa7-ca.crt
sudo -u labadmin env DISPLAY=:0 XAUTHORITY=/home/labadmin/.Xauthority nohup google-chrome --user-data-dir=/home/labadmin/sa7-browser-alice --remote-debugging-address=127.0.0.1 --remote-debugging-port=9222 --no-first-run --no-default-browser-check --password-store=basic --disable-save-password-bubble --window-size=1280,900 https://rtc.lab.local/call/rooms/sa7-demo >/home/labadmin/sa7-browser-alice.log 2>&1 </dev/null &
python3 -m venv /opt/sa7-browser/venv
/opt/sa7-browser/venv/bin/pip install --disable-pip-version-check websocket-client requests

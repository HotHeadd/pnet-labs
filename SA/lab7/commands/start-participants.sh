#!/bin/bash
set -euo pipefail
for spec in bob:9223 charlie:9224; do
 person=${spec%:*}; port=${spec#*:}
 install -d -o labadmin -g labadmin "/home/labadmin/sa7-browser-$person"
 if ! systemctl is-active --quiet "sa7-browser-$person"; then
 systemd-run --unit="sa7-browser-$person" --uid=labadmin --setenv=DISPLAY=:0 --setenv=XAUTHORITY=/home/labadmin/.Xauthority --property=Restart=on-failure /usr/bin/google-chrome "--user-data-dir=/home/labadmin/sa7-browser-$person" --remote-debugging-address=127.0.0.1 "--remote-debugging-port=$port" --no-first-run --no-default-browser-check --password-store=basic --disable-save-password-bubble --use-fake-device-for-media-stream --use-fake-ui-for-media-stream --window-size=1280,900 https://rtc.lab.local/livekit/jwt/login
 fi
done

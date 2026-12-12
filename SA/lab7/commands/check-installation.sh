#!/bin/bash
# Чтение фактического состояния; ничего не устанавливает и не перезапускает.
set -u
hostname
cloud-init status
ip -br -4 addr
systemctl is-system-running
sudo -n dpkg --audit
ps -eo pid,etime,comm | awk 'NR == 1 || $3 ~ /^(apt|apt-get|dpkg|unattended-upgr)$/'
case "$(hostname)" in
  sa7-gw) packages='nginx libnginx-mod-stream nftables tcpdump tshark chrony' ;;
  sa7-im) packages='slapd ldap-utils postgresql-16 nginx openjdk-17-jre-headless python3-venv docker.io' ;;
  sa7-rtc) packages='nodejs npm git build-essential nftables tcpdump tshark chrony' ;;
  sa7-workstation) packages='xorg xfce4 lightdm xterm xdotool openjdk-17-jre gajim libnss3-tools nmap' ;;
  *) echo 'Unexpected host'; exit 1 ;;
esac
dpkg-query -W -f='${binary:Package} ${Version} ${db:Status-Status}\n' $packages
for f in /var/log/sa7-install-*.log; do
  [ -f "$f" ] || continue
  echo "$f"
  tail -n 16 "$f"
done

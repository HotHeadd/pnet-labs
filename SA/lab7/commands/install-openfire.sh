#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=l
package=/home/labadmin/sa7-cache/openfire_5.1.2_all.deb
printf '%s  %s\n' 354e14ebf80c03eee05649a43d52338a77797bb41529a4f1486c49e784119f9d "$package" | sha256sum -c -
apt-get -o DPkg::Lock::Timeout=180 --fix-broken install -y --no-install-recommends
apt-get -o DPkg::Lock::Timeout=180 install -y --no-install-recommends default-jre-headless
dpkg -i "$package"
systemctl stop openfire
dpkg-query -W openfire
dpkg-query -L openfire | grep -E "openfire.xml$|[.]service$|postgresql.sql$|/etc/default/"
find /usr/share/openfire -name openfire_postgresql.sql

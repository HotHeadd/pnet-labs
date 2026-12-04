#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=l
cd /home/labadmin/sa7-cache
if ! test -s google-chrome-stable_current_amd64.deb; then
 curl --fail --location --retry 3 https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o google-chrome-stable_current_amd64.deb
fi
apt-get -o DPkg::Lock::Timeout=180 install -y --no-install-recommends ./google-chrome-stable_current_amd64.deb ./spark_3_0_2.deb gir1.2-secret-1
python3 -m venv --system-site-packages /opt/gajim/venv
printf '7fdf4db0eb16a7ebc679c2360f145f64e0abcff0f16913c45f92c8eb8d87563c  gajim-1.9.5.tar.gz\n' | sha256sum -c -
/opt/gajim/venv/bin/pip install --disable-pip-version-check ./gajim-1.9.5.tar.gz
google-chrome --version
/opt/gajim/venv/bin/python -c 'from importlib.metadata import version; print("Gajim",version("gajim"))'
dpkg-query -W -f='${Package} ${Version} ${Status}\n' spark google-chrome-stable

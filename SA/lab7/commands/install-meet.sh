#!/bin/bash
set -euo pipefail
cd /home/labadmin/sa7-cache
nodefile=node-v22.23.5-linux-x64.tar.xz
if ! test -f "$nodefile"; then curl --fail --location --retry 3 "https://nodejs.org/dist/v22.23.5/$nodefile" -o "$nodefile"; fi
printf 'cdeb8670a0c81f51b4dc4ac61919f9b1ad917b304bf8221eb939570663d240f8  %s\n' "$nodefile" | sha256sum -c -
mkdir -p /opt/node22
tar -xJf "$nodefile" --strip-components=1 -C /opt/node22
export PATH=/opt/node22/bin:$PATH
npm install -g pnpm@10.18.2
mkdir -p /opt/livekit-meet
tar -xzf livekit-meet-489508e.tar.gz -C /opt/livekit-meet
cd /opt/livekit-meet
python3 - <<'PY2'
from pathlib import Path
p=Path('next.config.js');s=p.read_text();s=s.replace('reactStrictMode: false,',"reactStrictMode: false,\n  basePath: '/call',\n  experimental: { cpus: 1 },")
p.write_text(s)
PY2
python3 - <<'PY3'
import hashlib,re,urllib.request
from pathlib import Path
for p in Path('public/background-images').glob('*.jpg'):
 text=p.read_text()
 expected=re.search(r'oid sha256:([a-f0-9]{64})',text).group(1)
 url='https://media.githubusercontent.com/media/livekit-examples/meet/489508e43b4a8fb6bce1137b48cd029e20d940b8/'+p.as_posix()
 data=urllib.request.urlopen(url,timeout=60).read()
 assert hashlib.sha256(data).hexdigest()==expected
 p.write_bytes(data)
 print('LFS image SHA256 verified:',p)
PY3
export NEXT_TELEMETRY_DISABLED=1
export NODE_OPTIONS=--max-old-space-size=1536
export NEXT_PUBLIC_CONN_DETAILS_ENDPOINT=/livekit/jwt/connection-details
pnpm install --frozen-lockfile
pnpm build

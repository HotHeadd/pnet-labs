#!/usr/bin/env python3
"""На RTC: запуск собранного upstream LiveKit Meet без API secret."""
import grp,os,pwd,subprocess
from pathlib import Path
if not Path('/opt/livekit-meet/.next/BUILD_ID').exists():raise RuntimeError('Meet build is not complete')
if subprocess.run(['id','meet'],capture_output=True).returncode:
 subprocess.run(['useradd','--system','--home-dir','/opt/livekit-meet','--shell','/usr/sbin/nologin','meet'],check=True)
# Runtime должен писать cache .next; исходники и node_modules остаются публичными.
uid=pwd.getpwnam('meet').pw_uid;gid=grp.getgrnam('meet').gr_gid
for root,dirs,files in os.walk('/opt/livekit-meet/.next'):
 os.chown(root,uid,gid)
 for f in files:os.chown(Path(root)/f,uid,gid)
Path('/etc/systemd/system/sa7-meet.service').write_text('''[Unit]
Description=SA7 LiveKit Meet
After=network-online.target sa7-jwt.service
[Service]
User=meet
Group=meet
WorkingDirectory=/opt/livekit-meet
Environment=PATH=/opt/node22/bin:/usr/bin:/bin
Environment=NODE_ENV=production
Environment=NEXT_TELEMETRY_DISABLED=1
Environment=LIVEKIT_URL=wss://rtc.lab.local/livekit
ExecStart=/opt/node22/bin/node node_modules/next/dist/bin/next start -H 0.0.0.0 -p 3000
Restart=on-failure
RestartSec=5
UMask=0027
[Install]
WantedBy=multi-user.target
''')
subprocess.run(['systemctl','daemon-reload'],check=True)
subprocess.run(['systemctl','enable','--now','sa7-meet'],check=True)
print('Meet upstream 489508e: /call; external JWT endpoint; built-in token endpoint blocked at GW')

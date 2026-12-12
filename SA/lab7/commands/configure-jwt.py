#!/usr/bin/env python3
"""На RTC: служба JWT с серверными сессиями и приватными параметрами."""
import grp,json,os,pwd,shutil,subprocess
from pathlib import Path
os.umask(0o077)
if subprocess.run(['id','sa7-jwt'],capture_output=True).returncode:
 subprocess.run(['useradd','--system','--home-dir','/var/lib/sa7-jwt','--shell','/usr/sbin/nologin','sa7-jwt'],check=True)
uid=pwd.getpwnam('sa7-jwt').pw_uid;gid=grp.getgrnam('sa7-jwt').gr_gid
for name in ('/var/lib/sa7-jwt','/etc/sa7-jwt'):
 p=Path(name);p.mkdir(mode=0o750,exist_ok=True);p.chmod(0o750);os.chown(p,uid,gid)
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
required=('rtc_oidc_client_secret','livekit_key','livekit_secret','flask_secret')
p=Path('/etc/sa7-jwt/secrets.json');p.write_text(json.dumps({k:s[k] for k in required}));p.chmod(0o640);os.chown(p,0,gid)
p=Path('/opt/sa7-jwt/app.py');shutil.copyfile('/tmp/sa7-jwt-app.py',p);p.chmod(0o644)
Path('/etc/systemd/system/sa7-jwt.service').write_text('''[Unit]
Description=SA7 OIDC LiveKit JWT issuer
After=network-online.target livekit.service
Wants=network-online.target
[Service]
User=sa7-jwt
Group=sa7-jwt
WorkingDirectory=/opt/sa7-jwt
Environment=REQUESTS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt
Environment=SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
ExecStart=/opt/sa7-jwt/venv/bin/gunicorn --workers 2 --bind 0.0.0.0:8080 --timeout 60 app:app
Restart=on-failure
RestartSec=5
UMask=0027
[Install]
WantedBy=multi-user.target
''')
subprocess.run(['systemctl','daemon-reload'],check=True)
subprocess.run(['systemctl','enable','--now','sa7-jwt'],check=True)
print('JWT issuer configured: OIDC, SQLite server sessions, 120s room-scoped tokens, no client-provided identity')

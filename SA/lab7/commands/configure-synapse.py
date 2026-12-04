#!/usr/bin/env python3
"""На IM: Synapse PostgreSQL/OIDC, HTTP только loopback."""
import grp,hashlib,hmac,json,os,pwd,subprocess,yaml
from pathlib import Path
os.umask(0o077)
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
if subprocess.run(['id','synapse'],capture_output=True).returncode:
 subprocess.run(['useradd','--system','--home-dir','/var/lib/synapse','--shell','/usr/sbin/nologin','synapse'],check=True)
uid=pwd.getpwnam('synapse').pw_uid;gid=grp.getgrnam('synapse').gr_gid
for name in ('/var/lib/synapse','/var/log/synapse','/etc/synapse'):
 p=Path(name);p.mkdir(mode=0o750,exist_ok=True);p.chmod(0o750);os.chown(p,uid,gid)
config={'server_name':'matrix.lab.local','public_baseurl':'https://matrix.lab.local/',
 'pid_file':'/var/lib/synapse/homeserver.pid','report_stats':False,
 'listeners':[{'port':8008,'tls':False,'type':'http','x_forwarded':True,'bind_addresses':['127.0.0.1'],
 'resources':[{'names':['client'],'compress':False}]}],
 'database':{'name':'psycopg2','args':{'user':'synapse','password':s['synapse_db_pw'],
 'database':'synapse','host':'127.0.0.1','port':5432,'cp_min':2,'cp_max':5}},
 'media_store_path':'/var/lib/synapse/media','signing_key_path':'/var/lib/synapse/signing.key',
 'log_config':'/etc/synapse/log.config','enable_registration':False,
 'registration_shared_secret':s['synapse_registration_secret'],
 'macaroon_secret_key':hmac.new(s['synapse_registration_secret'].encode(),b'macaroon',hashlib.sha256).hexdigest(),
 'form_secret':hmac.new(s['synapse_registration_secret'].encode(),b'form',hashlib.sha256).hexdigest(),'max_upload_size':'50M','trusted_key_servers':[],
 'password_config':{'enabled':False},
 'oidc_providers':[{'idp_id':'keycloak','idp_name':'SA7 Keycloak',
 'issuer':'https://sso.lab.local/realms/lab','client_id':'synapse',
 'client_secret':s['synapse_oidc_client_secret'],'scopes':['openid','profile','email'],
 'backchannel_logout_enabled':True,
 'user_mapping_provider':{'config':{'localpart_template':'{{ user.preferred_username }}',
 'display_name_template':'{{ user.name }}','email_template':'{{ user.email }}'}}}]}
p=Path('/etc/synapse/homeserver.yaml');p.write_text(yaml.safe_dump(config,sort_keys=False));p.chmod(0o640);os.chown(p,0,gid)
# Synapse INFO пишет пути без query, access logs могут включать OIDC code.
# Synapse HTTP access logger отключён, корреляция хранится на nginx с $uri.
logging={'version':1,'formatters':{'precise':{'format':'%(asctime)s %(name)s %(levelname)s %(message)s'}},
 'handlers':{'file':{'class':'logging.handlers.RotatingFileHandler','formatter':'precise','filename':'/var/log/synapse/homeserver.log','maxBytes':10485760,'backupCount':2}},
 'loggers':{'synapse.access.http.8008':{'level':'WARNING'},'synapse.http.server':{'level':'WARNING'},'synapse.http.client':{'level':'WARNING'}},
 'root':{'level':'INFO','handlers':['file']},'disable_existing_loggers':False}
p=Path('/etc/synapse/log.config');p.write_text(yaml.safe_dump(logging));p.chmod(0o640);os.chown(p,0,gid)
Path('/etc/systemd/system/synapse.service').write_text('''[Unit]
Description=SA7 Synapse
After=network-online.target postgresql.service nginx.service
Wants=network-online.target
[Service]
User=synapse
Group=synapse
WorkingDirectory=/var/lib/synapse
Environment=SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
Environment=REQUESTS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt
ExecStart=/opt/synapse/venv/bin/python -m synapse.app.homeserver --config-path /etc/synapse/homeserver.yaml
Restart=on-failure
RestartSec=10
UMask=0027
[Install]
WantedBy=multi-user.target
''')
subprocess.run(['systemctl','daemon-reload'],check=True)
subprocess.run(['systemctl','enable','--now','synapse'],check=True)
print('Synapse configured: PostgreSQL, OIDC, loopback HTTP; local password login disabled')

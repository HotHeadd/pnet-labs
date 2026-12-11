#!/usr/bin/env python3
"""На IM: Element Web и внутренний reverse proxy приложений."""
import hashlib,json,subprocess,tarfile
from pathlib import Path
archive=Path('/home/labadmin/sa7-cache/element-v1.12.36.tar.gz')
assert hashlib.sha256(archive.read_bytes()).hexdigest()=='505a513b5d7957ddec9d6a443b683ec0bf2cf550b9297f4efffb32bde770be48'
static=Path('/var/www/element');static.mkdir(parents=True,exist_ok=True)
with tarfile.open(archive) as t:
 members=t.getmembers();prefix=members[0].name.split('/')[0]+'/'
 for m in members:
  if not m.name.startswith(prefix):continue
  rel=m.name[len(prefix):]
  if not rel:continue
  dest=static/rel
  assert dest.resolve().is_relative_to(static.resolve())
  if m.isdir():dest.mkdir(parents=True,exist_ok=True);dest.chmod(0o755)
  elif m.isfile():
   dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(t.extractfile(m).read());dest.chmod(0o644)
config={'default_server_config':{'m.homeserver':{'base_url':'https://matrix.lab.local','server_name':'matrix.lab.local'}},
 'brand':'SA7 Element','disable_custom_urls':True,'disable_guests':True,
 'disable_3pid_login':True,'show_labs_settings':False,'default_theme':'light'}
(static/'config.json').write_text(json.dumps(config,indent=2)+'\n')
common='''        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For $http_x_forwarded_for;
        proxy_set_header X-Request-ID $http_x_request_id;
        proxy_http_version 1.1;
        proxy_read_timeout 600s;
'''
conf=Path('/etc/nginx/sites-available/sa7')
conf.write_text('''log_format sa7 '$time_iso8601 $remote_addr $host "$request_method $uri" $status request_id=$http_x_request_id';
server {
    listen 10.70.20.20:8088 default_server;
    server_name _;
    return 444;
}
server {
    listen 10.70.20.20:8088;
    server_name sso.lab.local;
    access_log /var/log/nginx/sa7-access.log sa7;
    location / { proxy_pass http://127.0.0.1:8080;
'''+common+'''    }
}
server {
    listen 10.70.20.20:8088;
    server_name matrix.lab.local;
    root /var/www/element;
    client_max_body_size 50m;
    access_log /var/log/nginx/sa7-access.log sa7;
    location ~ ^(/_matrix|/_synapse/client) { proxy_pass http://127.0.0.1:8008;
'''+common+'''    }
    location = /config.json { add_header Cache-Control "no-cache"; }
    location = /.well-known/matrix/client {
        default_type application/json;
        add_header Access-Control-Allow-Origin "*";
        return 200 '{"m.homeserver":{"base_url":"https://matrix.lab.local"}}';
    }
    location / { try_files $uri $uri/ /index.html; }
}
server {
    listen 10.70.20.20:8088;
    server_name xmpp.lab.local xmpp-upload.lab.local;
    access_log /var/log/nginx/sa7-access.log sa7;
    location ^~ /httpfileupload/ {
        proxy_pass http://10.70.20.20:5280;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For $http_x_forwarded_for;
        proxy_http_version 1.1;
        client_max_body_size 10m;
        access_log off;
        error_log /dev/null crit;
    }
    location /http-bind/ { proxy_pass http://10.70.20.20:5280/http-bind/;
'''+common+'''    }
    # The Openfire admin console stays on IM loopback:9090.
    location / { return 404; }
}
''')
link=Path('/etc/nginx/sites-enabled/sa7')
if not link.exists():link.symlink_to(conf)
default=Path('/etc/nginx/sites-enabled/default')
if default.is_symlink():default.unlink()
subprocess.run(['nginx','-t'],check=True)
subprocess.run(['systemctl','enable','--now','nginx'],check=True)
subprocess.run(['systemctl','reload','nginx'],check=True)
print('Element Web 1.12.36: matrix.lab.local; internal nginx 10.70.20.20:8088')

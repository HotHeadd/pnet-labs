#!/usr/bin/env python3
"""На GW: HTTPS и нативный XMPP TLS на едином внешнем порту 443."""
from pathlib import Path
import subprocess
root=Path('/etc/nginx');stream=root/'streams-enabled';stream.mkdir(exist_ok=True)
main=root/'nginx.conf';text=main.read_text()
if 'include /etc/nginx/streams-enabled/*.conf;' not in text:
 main.write_text(text+'\ninclude /etc/nginx/streams-enabled/*.conf;\n')
(stream/'sa7.conf').write_text('''stream {
    map "$ssl_preread_server_name:$ssl_preread_alpn_protocols" $sa7_tls_backend {
        default 127.0.0.1:8443;
        ~^xmpp-tcp\\.lab\\.local: 127.0.0.1:8444;
        ~^xmpp\\.lab\\.local:.*(h2|http/1\\.1) 127.0.0.1:8443;
        ~^xmpp\\.lab\\.local: 127.0.0.1:8444;
        ~^:.*(h2|http/1\\.1) 127.0.0.1:8443;
        ~^: 127.0.0.1:8444;
    }
    server {
        listen 443;
        ssl_preread on;
        proxy_connect_timeout 5s;
        proxy_timeout 1h;
        proxy_pass $sa7_tls_backend;
        proxy_protocol on;
    }
    server {
        listen 127.0.0.1:8444 ssl proxy_protocol;
        ssl_certificate /opt/sa7/tls/gw.crt;
        ssl_certificate_key /opt/sa7/tls/gw.key;
        ssl_protocols TLSv1.2 TLSv1.3;
        proxy_pass 10.70.20.20:5223;
        proxy_ssl on;
        proxy_ssl_server_name on;
        proxy_ssl_name xmpp.lab.local;
        proxy_ssl_verify on;
        proxy_ssl_verify_depth 2;
        proxy_ssl_trusted_certificate /opt/sa7/tls/ca.crt;
        proxy_timeout 1h;
    }
}
''')
(root/'conf.d/sa7-common.conf').write_text('''map $http_upgrade $sa7_connection_upgrade { default upgrade; '' close; }
set_real_ip_from 127.0.0.1;
real_ip_header proxy_protocol;
log_format sa7 '$time_iso8601 $remote_addr $host "$request_method $uri" $status request_id=$request_id';
''')
common='''        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Request-ID $request_id;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $sa7_connection_upgrade;
        proxy_read_timeout 3600s;
'''
server='''server {
    listen 80;
    server_name xmpp.lab.local xmpp-tcp.lab.local xmpp-upload.lab.local matrix.lab.local rtc.lab.local sso.lab.local;
    return 308 https://$host$request_uri;
}
server {
    listen 127.0.0.1:8443 ssl proxy_protocol;
    http2 on;
    server_name xmpp.lab.local xmpp-upload.lab.local matrix.lab.local sso.lab.local;
    ssl_certificate /opt/sa7/tls/gw.crt;
    ssl_certificate_key /opt/sa7/tls/gw.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    access_log /var/log/nginx/sa7-access.log sa7;
    error_log /var/log/nginx/sa7-error.log warn;
    add_header X-Request-ID $request_id always;
    client_max_body_size 50m;
    location ^~ /httpfileupload/ {
        proxy_pass http://10.70.20.20:8088;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Request-ID $request_id;
        proxy_http_version 1.1;
        client_max_body_size 10m;
        access_log off;
        error_log /dev/null crit;
    }
    location / {
        proxy_pass http://10.70.20.20:8088;
'''+common+'''    }
}
'''
# Ubuntu nginx 1.24 использует listen ... http2, отдельная директива появилась позднее.
server=server.replace('listen 127.0.0.1:8443 ssl proxy_protocol;\n    http2 on;','listen 127.0.0.1:8443 ssl http2 proxy_protocol;')
rtc='''server {
    listen 127.0.0.1:8443 ssl http2 proxy_protocol;
    server_name rtc.lab.local;
    ssl_certificate /opt/sa7/tls/gw.crt;
    ssl_certificate_key /opt/sa7/tls/gw.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    access_log /var/log/nginx/sa7-access.log sa7;
    error_log /var/log/nginx/sa7-error.log warn;
    add_header X-Request-ID $request_id always;
    location = / { return 302 https://rtc.lab.local/livekit/jwt/login; }
    location ^~ /livekit/jwt/ {
        proxy_pass http://10.70.10.30:8080;
'''+common+'''    }
    location = /livekit { proxy_pass http://10.70.10.30:7880/;
'''+common+'''    }
    location ^~ /livekit/ { proxy_pass http://10.70.10.30:7880/;
        proxy_buffering off;
'''+common+'''    }
    location ~ ^/(images|icons|background-images)/ {
        proxy_pass http://10.70.10.30:3000/call$request_uri;
    }
    location = /favicon.ico { proxy_pass http://10.70.10.30:3000/call/favicon.ico; }
    location = /manifest.webmanifest { proxy_pass http://10.70.10.30:3000/call/manifest.webmanifest; }
    location = /call/api/connection-details { return 403; }
    location /call { proxy_pass http://10.70.10.30:3000;
'''+common+'''    }
}
'''
(root/'sites-available/sa7').write_text(server+rtc)
link=root/'sites-enabled/sa7'
if not link.exists():link.symlink_to(root/'sites-available/sa7')
default=root/'sites-enabled/default'
if default.is_symlink():default.unlink()
subprocess.run(['nginx','-t'],check=True)
subprocess.run(['systemctl','enable','--now','nginx'],check=True)
subprocess.run(['systemctl','reload','nginx'],check=True)
print('GW: 80 redirect, 443 SNI/ALPN multiplex, XMPP backend TLS verified; query strings omitted from access log')

#!/usr/bin/env python3
"""На RTC: SFU, только явное создание комнат, внешний интерфейс для ICE."""
import grp,hashlib,json,os,pwd,subprocess,tarfile,yaml
from pathlib import Path
os.umask(0o077)
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
a=Path('/home/labadmin/sa7-cache/livekit_1.13.11_linux_amd64.tar.gz')
assert hashlib.sha256(a.read_bytes()).hexdigest()=='1e9ee90ca301e1842b2887fc77cb122759756a9c8aeb4334ee91de3325ec43fb'
with tarfile.open(a) as t:
 m=next(x for x in t.getmembers() if x.isfile() and Path(x.name).name=='livekit-server')
 p=Path('/usr/local/bin/livekit-server');p.write_bytes(t.extractfile(m).read());p.chmod(0o755)
if subprocess.run(['id','livekit'],capture_output=True).returncode:
 subprocess.run(['useradd','--system','--home-dir','/var/lib/livekit','--shell','/usr/sbin/nologin','livekit'],check=True)
gid=grp.getgrnam('livekit').gr_gid
conf=Path('/etc/livekit');conf.mkdir(mode=0o750,exist_ok=True);conf.chmod(0o750);os.chown(conf,0,gid)
data={'port':7880,'bind_addresses':['0.0.0.0'],
 'rtc':{'tcp_port':7881,'port_range_start':50000,'port_range_end':60000,
 'use_external_ip':False,'node_ip':'192.168.15.243','interfaces':{'includes':['ens4']}},
 'room':{'auto_create':False,'empty_timeout':120,'max_participants':6},
 'keys':{s['livekit_key']:s['livekit_secret']},'logging':{'level':'info','json':True},
 'webhook':{'api_key':s['livekit_key'],'urls':['http://127.0.0.1:8080/livekit/jwt/webhook']}}
p=conf/'livekit.yaml';p.write_text(yaml.safe_dump(data,sort_keys=False));p.chmod(0o640);os.chown(p,0,gid)
Path('/etc/systemd/system/livekit.service').write_text('''[Unit]
Description=SA7 LiveKit SFU
After=network-online.target
Wants=network-online.target
[Service]
User=livekit
Group=livekit
ExecStart=/usr/local/bin/livekit-server --config /etc/livekit/livekit.yaml
Restart=on-failure
RestartSec=5
LimitNOFILE=65536
UMask=0027
[Install]
WantedBy=multi-user.target
''')
subprocess.run(['systemctl','daemon-reload'],check=True)
subprocess.run(['systemctl','enable','--now','livekit'],check=True)
subprocess.run(['/usr/local/bin/livekit-server','--version'],check=True)
public=dict(data);public['keys']={'[server-only key]':'[server-only secret]'};public['webhook']['api_key']='[server-only key]'
(conf/'livekit-public.yaml').write_text(yaml.safe_dump(public,sort_keys=False))
print('LiveKit: ICE 192.168.15.243 ens4; room auto_create=false; max participants=6')

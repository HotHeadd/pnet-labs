#!/usr/bin/env python3
"""На WORKSTATION: профиль Gajim Bob, direct TLS через GW443."""
import json,os,pwd,subprocess
from pathlib import Path
# Применение Gajim API от пользователя, пароль передаётся по stdin.
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
code='''import json,sys
from gajim.common import configpaths
from gajim.common.settings import Settings
configpaths.set_profile('sa7-bob');configpaths.init();configpaths.create_paths()
s=Settings();s.init();s.set('use_keyring',False)
if 'sa7-bob' not in s.get_accounts():s.add_account('sa7-bob')
for k,v in {'active':True,'address':'bob@xmpp.lab.local','account_label':'SA7 Bob','use_custom_host':True,'custom_host':'xmpp-tcp.lab.local','custom_port':443,'custom_type':'DIRECT TLS','autoconnect':True,'savepass':True,'password':json.load(sys.stdin),'use_ft_proxies':False,'filetransfer_preference':'jingle'}.items():s.set_account_setting('sa7-bob',k,v)
s.save()
print('Gajim profile: Bob, xmpp-tcp.lab.local:443, DIRECT TLS; password omitted')
'''
r=subprocess.run(['sudo','-u','labadmin','env','DISPLAY=:0','XAUTHORITY=/home/labadmin/.Xauthority',
 '/opt/gajim/venv/bin/python','-c',code],input=json.dumps(s['bob']),text=True,capture_output=True)
if r.returncode:
 err=r.stderr.replace(s['bob'],'[secret]');raise RuntimeError(err)
print(r.stdout)
subprocess.run(['systemd-run','--unit=sa7-gajim','--uid=labadmin','--setenv=DISPLAY=:0',
 '--setenv=XAUTHORITY=/home/labadmin/.Xauthority','/opt/gajim/venv/bin/gajim','--profile','sa7-bob'],check=True)

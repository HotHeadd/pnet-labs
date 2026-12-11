#!/usr/bin/env python3
"""Вывести только публичные конфигурации IM; закрытые значения редактируются на госте."""
import json,re,subprocess,xml.etree.ElementTree as ET
from pathlib import Path
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
def safe(text):
 for value in s.values():
  if isinstance(value,str) and value:text=text.replace(value,'[server-only secret]')
 if 'PRIVATE KEY' in text or '{SSHA}' in text:raise RuntimeError('Private material detected')
 return text
files={}
for name,path in {
 'openfire.xml':'/etc/openfire/openfire.xml','openfire-jvm.conf':'/etc/default/openfire',
 'synapse-homeserver.yaml':'/etc/synapse/homeserver.yaml','synapse.service':'/etc/systemd/system/synapse.service',
 'im-nginx.conf':'/etc/nginx/sites-available/sa7','keycloak.env':'/etc/sa7/keycloak.env'}.items():
 text=Path(path).read_text()
 if name=='openfire.xml':
  root=ET.fromstring(text)
  for elem in root.iter():
   if any(w in elem.tag.lower() for w in ('password','secret','key')):elem.text='[server-only secret]'
  ET.indent(root,space='  ');text=ET.tostring(root,encoding='unicode')
 files[name]=safe(text)
# HMAC-derived Synapse secrets не совпадают с исходными секретами.
files['synapse-homeserver.yaml']=re.sub(r'(?m)^((?:macaroon_secret_key|form_secret):).*$',r'\1 "[server-only secret]"',files['synapse-homeserver.yaml'])
query="SELECT name,propvalue FROM ofproperty WHERE name ~ '^(xmpp[.]|ldap[.]|provider[.]|admin[.]|httpbind[.]|sasl[.]|plugin[.]httpfileupload[.])' AND name !~* '(password|keypass|trustpass|secret|encryption)' ORDER BY name"
r=subprocess.run(['sudo','-u','postgres','psql','-X','-A','-t','-d','openfire','-c',query],capture_output=True,text=True,check=True)
files['openfire-properties.txt']=re.sub(
    r'(?m)^xmpp\.muc\.masterkey\|[^\n]*',
    'xmpp.muc.masterkey|[server-only secret]',
    safe(r.stdout),
)
print(json.dumps(files))

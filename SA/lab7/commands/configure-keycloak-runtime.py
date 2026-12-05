#!/usr/bin/env python3
"""На IM: Keycloak с PostgreSQL, доверенным LDAPS и HTTP только на loopback."""
import json,os,subprocess,time,urllib.request
from pathlib import Path
os.umask(0o077)
creds=json.loads(Path('/root/sa7-private/secrets.json').read_text())
conf=Path('/etc/sa7');conf.mkdir(mode=0o700,exist_ok=True)
env={
 'KC_DB':'postgres','KC_DB_URL':'jdbc:postgresql://127.0.0.1:5432/keycloak',
 'KC_DB_USERNAME':'keycloak','KC_DB_PASSWORD':creds['kc_db_pw'],
 'KC_DB_POOL_INITIAL_SIZE':'2','KC_DB_POOL_MIN_SIZE':'2','KC_DB_POOL_MAX_SIZE':'10',
 'KC_BOOTSTRAP_ADMIN_USERNAME':'labadmin','KC_BOOTSTRAP_ADMIN_PASSWORD':creds['kc_admin_pw'],
 'KC_HOSTNAME':'https://sso.lab.local','KC_HOSTNAME_STRICT':'true',
 'KC_HTTP_ENABLED':'true','KC_HTTP_HOST':'127.0.0.1',
 'KC_PROXY_HEADERS':'xforwarded','KC_PROXY_TRUSTED_ADDRESSES':'127.0.0.1,::1',
 'KC_TRUSTSTORE_PATHS':'/opt/keycloak/conf/truststores/sa7-ca.crt',
 'KC_HTTP_ACCESS_LOG_ENABLED':'true',
 'KC_HTTP_ACCESS_LOG_PATTERN':'%t "%m %U" %s request_id=%{i,X-Request-ID}',
 'KC_LOG_LEVEL':'INFO','JAVA_OPTS_KC_HEAP':'-Xms256m -Xmx768m'}
file=conf/'keycloak.env';file.write_text(''.join(k+'='+v+'\n' for k,v in env.items()));file.chmod(0o600)
name='sa7-keycloak';image='quay.io/keycloak/keycloak:26.8.2'
metadata=json.loads(subprocess.check_output(['docker','image','inspect',image]))[0]
assert metadata['Architecture']=='amd64'
assert metadata['Id'].split(':')[-1] in (
 '4938c322f47d3736c580fc57bb335d35c784489bc7e6d8fbbd52dbdd1b27e72e',
 '75b5c435a83b530caba5923922f93d47b2e3f8b4ad9e79200581122996653e55',
 '7e66a96e4739239070aeaf72e4c5decf0f7f682cfc725b9f7ea2b336eaba38b3')
hosts=['directory.sa7.test:10.70.20.20']+[n+':10.70.20.10' for n in
    ('sso.lab.local','matrix.lab.local','rtc.lab.local','xmpp.lab.local','xmpp-tcp.lab.local')]
result=subprocess.run(['docker','container','inspect',name],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
exists=result.returncode==0
if exists:
 current=json.loads(result.stdout)[0]
 current_env=dict(v.split('=',1) for v in current['Config']['Env'] if '=' in v)
 if current_env.get('KC_DB_URL')!='jdbc:postgresql://127.0.0.1:5432/keycloak' or current_env.get('KC_HOSTNAME')!='https://sso.lab.local':
  raise RuntimeError('Unexpected existing container configuration')
 changed=sorted(current['HostConfig'].get('ExtraHosts') or [])!=sorted(hosts) or any(current_env.get(k)!=v for k,v in env.items())
 if changed:
  # Данные остаются в native PostgreSQL, bind mount содержит только публичный CA.
  subprocess.run(['docker','stop','--time','30',name],check=True,stdout=subprocess.DEVNULL)
  subprocess.run(['docker','rm',name],check=True,stdout=subprocess.DEVNULL)
  exists=False
if not exists:
 args=['docker','run','-d','--name',name,'--label','sa7.component=keycloak','--restart','unless-stopped',
  '--network','host','--memory','2g','--cpus','2']
 for host in hosts:args+=['--add-host',host]
 args+=['--mount','type=bind,src=/opt/sa7/tls/ca.crt,dst=/opt/keycloak/conf/truststores/sa7-ca.crt,readonly',
  '--env-file',str(file),image,'start']
 subprocess.run(args,check=True,stdout=subprocess.DEVNULL)
else:
 subprocess.run(['docker','start',name],check=True,stdout=subprocess.DEVNULL)
request=urllib.request.Request('http://127.0.0.1:8080/realms/master/.well-known/openid-configuration',
 headers={'Host':'sso.lab.local','X-Forwarded-Proto':'https','X-Request-ID':'sa7-runtime-check'})
end=time.monotonic()+180
while time.monotonic()<end:
 try:
  with urllib.request.urlopen(request,timeout=5) as r:data=json.load(r)
  assert data['issuer']=='https://sso.lab.local/realms/master'
  print('Keycloak discovery HTTP 200; issuer:',data['issuer']);break
 except Exception:time.sleep(2)
else:raise RuntimeError('Keycloak discovery was not ready within 180 seconds')
subprocess.run(['docker','ps','--filter','name='+name,'--format','{{.Names}} {{.Image}} {{.Status}}'],check=True)

#!/usr/bin/env python3
"""На IM: realm, read-only LDAPS federation и два confidential OIDC-клиента."""
import json,os,urllib.request,urllib.parse,urllib.error
from pathlib import Path
os.umask(0o077)
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
base='http://127.0.0.1:8080';token=None
headers={'Host':'sso.lab.local','X-Forwarded-Proto':'https','X-Request-ID':'sa7-realm-setup'}
def api(method,path,data=None,form=False):
 h=dict(headers)
 if token:h['Authorization']='Bearer '+token
 body=None
 if data is not None:
  h['Content-Type']='application/x-www-form-urlencoded' if form else 'application/json'
  body=(urllib.parse.urlencode(data) if form else json.dumps(data)).encode()
 try:
  with urllib.request.urlopen(urllib.request.Request(base+path,data=body,headers=h,method=method),timeout=90) as r:
   raw=r.read();return json.loads(raw) if raw else None
 except urllib.error.HTTPError as e:
  # Не выводить тела ответов/запросов: в них могут быть токены или client secret.
  raise RuntimeError(method+' '+path+' HTTP '+str(e.code)) from None
token=api('POST','/realms/master/protocol/openid-connect/token',{
 'client_id':'admin-cli','grant_type':'password','username':'labadmin','password':s['kc_admin_pw']},True)['access_token']
realms=api('GET','/admin/realms')
settings={'realm':'lab','enabled':True,'displayName':'SA7',
 'sslRequired':'external','registrationAllowed':False,'resetPasswordAllowed':False,
 'loginWithEmailAllowed':False,'duplicateEmailsAllowed':False,
 'accessTokenLifespan':300,'ssoSessionIdleTimeout':1800,'ssoSessionMaxLifespan':36000,
 'eventsEnabled':True,'eventsExpiration':86400,'adminEventsEnabled':True,
 'adminEventsDetailsEnabled':False,'bruteForceProtected':True}
if any(x['realm']=='lab' for x in realms):api('PUT','/admin/realms/lab',settings)
else:api('POST','/admin/realms',settings)
realm=api('GET','/admin/realms/lab')
config={k:[v] for k,v in {
 'enabled':'true','priority':'0','vendor':'other','editMode':'READ_ONLY',
 'importEnabled':'true','syncRegistrations':'false',
 'usernameLDAPAttribute':'uid','rdnLDAPAttribute':'uid','uuidLDAPAttribute':'entryUUID',
 'userObjectClasses':'inetOrgPerson','connectionUrl':'ldaps://directory.sa7.test:636',
 'usersDn':'ou=people,dc=lab,dc=local','authType':'simple',
 'bindDn':'cn=reader,ou=services,dc=lab,dc=local','bindCredential':s['ldap_bind_pw'],
 'searchScope':'2','useTruststoreSpi':'always','connectionPooling':'true',
 'pagination':'true','batchSizeForSync':'100','fullSyncPeriod':'-1',
 'changedSyncPeriod':'-1','cachePolicy':'DEFAULT','validatePasswordPolicy':'false',
 'trustEmail':'true','connectionTimeout':'5000','readTimeout':'10000'}.items()}
component={'name':'sa7-ldap','providerId':'ldap','providerType':'org.keycloak.storage.UserStorageProvider',
 'parentId':realm['id'],'config':config}
components=api('GET','/admin/realms/lab/components?type=org.keycloak.storage.UserStorageProvider')
old=next((x for x in components if x['name']=='sa7-ldap'),None)
if old:api('PUT','/admin/realms/lab/components/'+old['id'],dict(component,id=old['id']))
else:api('POST','/admin/realms/lab/components',component)
components=api('GET','/admin/realms/lab/components?type=org.keycloak.storage.UserStorageProvider')
ldap=next(x for x in components if x['name']=='sa7-ldap')
mappers=api('GET','/admin/realms/lab/components?parent='+ldap['id'])
for m in mappers:
 if m.get('providerId')=='user-attribute-ldap-mapper' and m.get('config',{}).get('user.model.attribute')==['firstName']:
  m['config']['ldap.attribute']=['cn'];api('PUT','/admin/realms/lab/components/'+m['id'],m)
sync=api('POST','/admin/realms/lab/user-storage/'+ldap['id']+'/sync?action=triggerFullSync')
print('LDAP synchronization:',{k:sync[k] for k in ('added','updated','failed') if k in sync})
if sync.get('failed',0):raise RuntimeError('LDAP synchronization reported failures')
for client,secret,redirect,origin,logout in [
 ('synapse',s['synapse_oidc_client_secret'],'https://matrix.lab.local/_synapse/client/oidc/callback','https://matrix.lab.local','https://matrix.lab.local/_synapse/client/oidc/backchannel_logout'),
 ('livekit-meet',s['rtc_oidc_client_secret'],'https://rtc.lab.local/livekit/jwt/oidc/callback','https://rtc.lab.local','https://rtc.lab.local/livekit/jwt/backchannel-logout')]:
 attributes={'post.logout.redirect.uris':origin+'/'}
 if logout:attributes.update({'backchannel.logout.url':logout,'backchannel.logout.session.required':'true'})
 rep={'clientId':client,'name':client,'enabled':True,'protocol':'openid-connect',
 'publicClient':False,'clientAuthenticatorType':'client-secret','secret':secret,
 'standardFlowEnabled':True,'implicitFlowEnabled':False,'directAccessGrantsEnabled':False,
 'serviceAccountsEnabled':False,'redirectUris':[redirect],'webOrigins':[origin],
 'defaultClientScopes':['web-origins','acr','profile','roles','email'],
 'attributes':attributes}
 clients=api('GET','/admin/realms/lab/clients?clientId='+client)
 if clients:api('PUT','/admin/realms/lab/clients/'+clients[0]['id'],rep)
 else:api('POST','/admin/realms/lab/clients',rep)
 print('OIDC client:',client,'redirect:',redirect,'password grant: disabled')
users=api('GET','/admin/realms/lab/users?max=100')
print('LDAP users:',', '.join(sorted(u['username'] for u in users)))
assert {u['username'] for u in users}=={'alice','bob','charlie'}
# Публичный снимок создаётся из whitelist, bindCredential/client secrets не экспортируются.
public={'realm':{k:realm.get(k) for k in settings},
 'ldap':{'name':ldap['name'],'config':{k:v for k,v in config.items() if k!='bindCredential'}},
 'users':[{'username':u['username'],'email':u.get('email'),'federated':bool(u.get('federationLink'))} for u in users],
 'clients':[{'clientId':x,'redirectUri':r} for x,r in [('synapse','https://matrix.lab.local/_synapse/client/oidc/callback'),('livekit-meet','https://rtc.lab.local/livekit/jwt/oidc/callback')]]}
Path('/etc/sa7/keycloak-public.json').write_text(json.dumps(public,indent=2)+'\n')
print('Realm lab configured; secrets omitted')

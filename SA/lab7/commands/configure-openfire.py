#!/usr/bin/env python3
"""На IM: Openfire, PostgreSQL, LDAP и отдельные TLS-хранилища."""
import grp,json,os,pwd,subprocess
from pathlib import Path
import xml.etree.ElementTree as ET
import psycopg2
from cryptography import x509
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.serialization import pkcs12
os.umask(0o077)
private=Path('/root/sa7-private')
creds=json.loads((private/'secrets.json').read_text())
def run(args,**kw):
    r=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.PIPE,**kw)
    if r.returncode:
        error=r.stderr.decode(errors='replace') if isinstance(r.stderr,bytes) else r.stderr
        for value in creds.values():error=error.replace(value,'[secret]')
        raise RuntimeError(args[0]+' exit '+str(r.returncode)+': '+error)
    return r.stdout
run(['systemctl','stop','openfire'])
home=Path('/usr/share/openfire');conf=(home/'conf').resolve();tls=conf/'security'
tls.mkdir(mode=0o750,exist_ok=True);tls.chmod(0o750)
uid=pwd.getpwnam('openfire').pw_uid;gid=grp.getgrnam('openfire').gr_gid
os.chown(tls,uid,gid)
password=private/'openfire-keystore.pw';password.write_text(creds['of_keystore_pw']);password.chmod(0o600)
identity=pkcs12.serialize_key_and_certificates(
    name=b'xmpp',key=serialization.load_pem_private_key(Path('/opt/sa7/tls/im.key').read_bytes(),None),
    cert=x509.load_pem_x509_certificate(Path('/opt/sa7/tls/im.crt').read_bytes()),
    cas=[x509.load_pem_x509_certificate(Path('/opt/sa7/tls/ca.crt').read_bytes())],
    encryption_algorithm=serialization.BestAvailableEncryption(creds['of_keystore_pw'].encode()))
(tls/'identity.p12').write_bytes(identity)
run(['keytool','-list','-keystore',str(tls/'identity.p12'),'-storetype','PKCS12',
     '-storepass:file',str(password)])
if not (tls/'trust.p12').exists():
    run(['keytool','-importcert','-noprompt','-alias','sa7-ca','-file','/opt/sa7/tls/ca.crt',
     '-keystore',str(tls/'trust.p12'),'-storetype','PKCS12','-storepass:file',str(password)])
for file in (tls/'identity.p12',tls/'trust.p12'):
    file.chmod(0o640);os.chown(file,0,gid)
conn=psycopg2.connect(host='127.0.0.1',dbname='openfire',user='openfire',password=creds['openfire_db_pw'])
conn.autocommit=True
with conn.cursor() as c:
    c.execute("SELECT to_regclass('public.ofversion')")
    if c.fetchone()[0] is None:
        schema=(home/'resources/database/openfire_postgresql.sql').read_text()
        c.execute(schema)
        c.execute("DELETE FROM ofUser WHERE username='admin'")
props={
 'xmpp.domain':'xmpp.lab.local','xmpp.fqdn':'im.sa7.test',
 'admin.authorizedJIDs':'alice@xmpp.lab.local',
 'provider.auth.className':'org.jivesoftware.openfire.ldap.LdapAuthProvider',
 'provider.user.className':'org.jivesoftware.openfire.ldap.LdapUserProvider',
 'provider.group.className':'org.jivesoftware.openfire.ldap.LdapGroupProvider',
 'ldap.host':'directory.sa7.test','ldap.port':'636','ldap.sslEnabled':'true',
 'ldap.baseDN':'dc=lab,dc=local','ldap.adminDN':'cn=reader,ou=services,dc=lab,dc=local',
 'ldap.adminPassword':creds['ldap_bind_pw'],'ldap.usernameField':'uid','ldap.nameField':'cn',
 'ldap.emailField':'mail','ldap.searchFilter':'(objectClass=inetOrgPerson)',
 'ldap.subTreeSearch':'true','ldap.groupNameField':'cn','ldap.groupMemberField':'member',
 'ldap.groupSearchFilter':'(objectClass=groupOfNames)','ldap.posixMode':'false',
 'ldap.autoFollowReferrals':'false','xmpp.auth.anonymous':'false',
 'xmpp.client.tls.policy':'required','sasl.mechs':'PLAIN',
 'xmpp.socket.plain.port':'5222','xmpp.socket.ssl.port':'5223','xmpp.socket.ssl.active':'true',
 'xmpp.server.socket.port':'5269','httpbind.enabled':'true',
 'httpbind.port.plain':'5280','httpbind.port.secure':'0','httpbind.forwarded.enabled':'true'}
for prefix in ('xmpp.socket.ssl.','xmpp.socket.ssl.client.'):
    props.update({prefix+'storeType':'PKCS12',prefix+'keystore':'conf/security/identity.p12',
     prefix+'truststore':'conf/security/trust.p12',prefix+'keypass':creds['of_keystore_pw'],
     prefix+'trustpass':creds['of_keystore_pw']})
with conn.cursor() as c:
    for key,value in props.items():
        c.execute('INSERT INTO ofProperty(name,propValue,encrypted) VALUES(%s,%s,0) '
          'ON CONFLICT(name) DO UPDATE SET propValue=excluded.propValue,encrypted=0,iv=NULL',(key,value))
    for key,value in [('sharedRoster.showInRoster','everybody'),('sharedRoster.displayName','Employees'),('sharedRoster.groupList','')]:
        c.execute('INSERT INTO ofGroupProp(groupName,name,propValue) VALUES(%s,%s,%s) '
          'ON CONFLICT(groupName,name) DO UPDATE SET propValue=excluded.propValue',('employees',key,value))
root=ET.Element('jive')
def put(path,value):
    elem=root
    for part in path.split('.'):
        child=elem.find(part)
        if child is None:child=ET.SubElement(elem,part)
        elem=child
    elem.text=value
for key,value in {'setup':'true','network.interface':'10.70.20.20',
 'adminConsole.interface':'127.0.0.1','adminConsole.port':'9090','adminConsole.securePort':'-1',
 'connectionProvider.className':'org.jivesoftware.database.DefaultConnectionProvider',
 'database.defaultProvider.driver':'org.postgresql.Driver',
 'database.defaultProvider.serverURL':'jdbc:postgresql://127.0.0.1:5432/openfire',
 'database.defaultProvider.username':'openfire','database.defaultProvider.password':creds['openfire_db_pw'],
 'database.defaultProvider.minConnections':'2','database.defaultProvider.maxConnections':'10',
 'database.defaultProvider.connectionTimeout':'1.0'}.items():put(key,value)
xml=conf/'openfire.xml';ET.indent(root,space='  ')
ET.ElementTree(root).write(xml,encoding='UTF-8',xml_declaration=True)
xml.chmod(0o640);os.chown(xml,uid,gid)
Path('/etc/default/openfire').write_text('JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64\nOPENFIRE_OPTS="-Xms128m -Xmx512m"\nDAEMON_OPTS=""\n')
Path('/etc/default/openfire').chmod(0o644)
with conn.cursor() as c:
    c.execute("SELECT name,version FROM ofVersion WHERE name='openfire'")
    print('Database schema:',c.fetchone())
conn.close()
run(['systemctl','enable','--now','openfire'])
print('Openfire configured: LDAP users, PostgreSQL, required TLS; no passwords printed')

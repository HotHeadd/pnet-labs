#!/usr/bin/env python3
"""На PNET-хосте: убрать повтор basicConstraints, сохранив ключ и serial УЦ."""
import ctypes
import os
from pathlib import Path
import shlex
import shutil
import subprocess
os.umask(0o077)
pki=Path('/root/sa7-private/pki')
config=pki/'ca-openssl.cnf'
config.write_text('[req]\ndistinguished_name=dn\nx509_extensions=ca\nprompt=no\n'
    '[dn]\nCN=SA7 Lab CA\n[ca]\nbasicConstraints=critical,CA:TRUE\n'
    'keyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n')
def run(args):
    return subprocess.check_output(args,stderr=subprocess.STDOUT)
old=pki/'ca.crt'
text=run(['openssl','x509','-in',str(old),'-noout','-text']).decode()
if text.count('X509v3 Basic Constraints:')>1:
    backup=pki/'ca-before-repair.crt'
    if not backup.exists():shutil.copy2(str(old),str(backup))
    serial=run(['openssl','x509','-in',str(old),'-noout','-serial']).decode().strip().split('=',1)[1]
    new=pki/'ca-new.crt'
    run(['openssl','req','-new','-x509','-key',str(pki/'ca.key'),'-days','365',
        '-set_serial','0x'+serial,'-config',str(config),'-out',str(new)])
    for node in ('gw','im'):
        print(run(['openssl','verify','-CAfile',str(new),str(pki/(node+'.crt'))]).decode().strip())
    checked=run(['openssl','x509','-in',str(new),'-noout','-text']).decode()
    assert checked.count('X509v3 Basic Constraints:')==1
    new.replace(old)
for node,ip in [('gw',241),('im',242),('rtc',243),('workstation',244)]:
    command="sudo -n sh -c 'cat > /usr/local/share/ca-certificates/sa7-ca.crt; chmod 644 /usr/local/share/ca-certificates/sa7-ca.crt; update-ca-certificates --fresh'"
    result=subprocess.run(['ssh','-i','/root/.ssh/id_rsa_dy','-o','BatchMode=yes',
        '-o','ConnectTimeout=8','labadmin@192.168.15.'+str(ip),command],input=old.read_bytes(),
        stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    if result.returncode:raise RuntimeError('CA update failed: '+node)
    if node in ('gw','im'):
        cp="sudo -n sh -c 'cp /usr/local/share/ca-certificates/sa7-ca.crt /opt/sa7/tls/ca.crt; chmod 644 /opt/sa7/tls/ca.crt'"
        run(['ssh','-i','/root/.ssh/id_rsa_dy','-o','BatchMode=yes','labadmin@192.168.15.'+str(ip),cp])
    print(node,'CA replaced; trust store rebuilt',flush=True)

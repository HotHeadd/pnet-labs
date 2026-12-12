#!/usr/bin/env python3
"""На PNET-хосте: доставка публичных артефактов и проверка SHA256 на гостях."""
import hashlib,json,subprocess
from pathlib import Path
cache=Path('/root/sa7-cache')
manifest=json.loads((cache/'artifacts.json').read_text())
ips={'im':242,'rtc':243,'workstation':244}
ssh=['ssh','-i','/root/.ssh/id_rsa_dy','-o','BatchMode=yes','-o','ConnectTimeout=8']
for artifact in manifest['artifacts']:
    source=cache/artifact['file']
    assert hashlib.sha256(source.read_bytes()).hexdigest()==artifact['sha256'],source.name
    address='labadmin@192.168.15.'+str(ips[artifact['node']])
    subprocess.run(ssh+[address,'mkdir -p /home/labadmin/sa7-cache'],check=True)
    dest='/home/labadmin/sa7-cache/'+source.name
    existing=subprocess.run(ssh+[address,'sha256sum '+dest],stdout=subprocess.PIPE,stderr=subprocess.PIPE,universal_newlines=True)
    if existing.returncode or existing.stdout.split()[0]!=artifact['sha256']:
        subprocess.run(['scp','-i','/root/.ssh/id_rsa_dy','-o','BatchMode=yes','-o','ConnectTimeout=8',str(source),address+':'+dest],check=True)
    actual=subprocess.check_output(ssh+[address,'sha256sum '+dest]).decode().split()[0]
    assert actual==artifact['sha256'],source.name
    print(artifact['node'],source.name,'SHA256 verified',flush=True)

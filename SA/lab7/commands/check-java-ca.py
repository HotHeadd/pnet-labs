#!/usr/bin/env python3
import os,subprocess
from pathlib import Path
os.umask(0o077)
p=Path('/root/sa7-private/java-cacerts.pw');p.write_text('changeit')
r=subprocess.run(['keytool','-list','-cacerts','-storepass:file',str(p)],capture_output=True,text=True,check=True)
for line in r.stdout.splitlines():
 if 'sa7' in line.lower():print(line)
p.unlink()

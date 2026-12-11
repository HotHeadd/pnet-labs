#!/usr/bin/env python3
import re, ssl, urllib.request, hashlib
from pathlib import Path
history=Path.home()/'.Spark/user/alice@xmpp.lab.local/transcripts'
name='sa7-xmpp-attachment.txt'
pattern=r'https://xmpp-upload\.lab\.local(?::443)?/httpfileupload/[^\s<"\']+/'+re.escape(name)
links=[]
for file in history.glob('bob@xmpp.lab.local*.xml'):
 links.extend(re.findall(pattern,file.read_text(encoding='utf-8',errors='replace')))
print('Spark attachment link in Bob transcript:',bool(links))
if not links:
    raise SystemExit('Attachment link missing from the Spark transcript')

with urllib.request.urlopen(links[-1], context=ssl.create_default_context(), timeout=8) as response:
    received = response.read()
    print('GET', response.status, 'bytes', len(received))

source = (Path.home() / name).read_bytes()
print('source sha256:', hashlib.sha256(source).hexdigest())
print('received sha256:', hashlib.sha256(received).hexdigest())
if received != source:
    raise SystemExit('Downloaded bytes differ from the source')

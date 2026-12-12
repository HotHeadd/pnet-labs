#!/usr/bin/env python3
import base64, json, socket, ssl, urllib.request, xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlsplit
from xml.sax.saxutils import quoteattr
ctx=ssl.create_default_context()
domain='xmpp.lab.local'
upload_host='xmpp-upload.lab.local'
user='alice'
xml_head=f"<stream:stream to='{domain}' version='1.0' xmlns='jabber:client' xmlns:stream='http://etherx.jabber.org/streams'>"
password=json.loads(Path('/root/sa7-private/secrets.json').read_text())[user]
name='sa7-xmpp-protocol-check.txt'
payload=b'SA7 XEP-0363 stand check\n'
with ctx.wrap_socket(socket.create_connection(('xmpp-tcp.lab.local',443),timeout=7),server_hostname='xmpp-tcp.lab.local') as xmpp:
 def send(text):
  xmpp.sendall(text.encode())
 def stanza(name=None, stanza_id=None):
  while True:
   data=xmpp.recv(65536)
   if not data:
    raise RuntimeError('XMPP disconnected')
   parser.feed(data)
   for event,e in parser.read_events():
    if event=='end' and (not name or e.tag.split('}')[-1]==name) and (not stanza_id or e.get('id')==stanza_id):
     return e
 parser=ET.XMLPullParser(events=['end'])
 send(xml_head)
 stanza('features')
 auth=base64.b64encode(f'\0{user}\0{password}'.encode()).decode()
 send(f"<auth xmlns='urn:ietf:params:xml:ns:xmpp-sasl' mechanism='PLAIN'>{auth}</auth>")
 stanza('success')
 parser=ET.XMLPullParser(events=['end'])
 send(xml_head)
 stanza('features')
 send("<iq type='set' id='bind'><bind xmlns='urn:ietf:params:xml:ns:xmpp-bind'><resource>sa7-xep0363-check</resource></bind></iq>")
 assert stanza('iq','bind').get('type')=='result'
 send(f"<iq type='get' to='{domain}' id='items'><query xmlns='http://jabber.org/protocol/disco#items'/></iq>")
 items=stanza('iq','items')
 target=next((e.get('jid') for e in items.iter() if 'upload' in e.get('jid','').lower()),None)
 assert target, 'no upload service in disco'
 send(f"<iq type='get' to={quoteattr(target)} id='slot'><request xmlns='urn:xmpp:http:upload:0' filename='{name}' size='{len(payload)}' content-type='text/plain'/></iq>")
 reply=stanza('iq','slot')
 assert reply.get('type')=='result', 'slot rejected'
 put,get=(reply.find('.//{urn:xmpp:http:upload:0}'+tag) for tag in ('put','get'))
 for element in (put,get):
  p=urlsplit(element.get('url'))
  assert p.scheme=='https' and p.hostname==upload_host and (p.port or 443)==443 and p.path.startswith('/httpfileupload/'), 'slot URL mismatch'
 print('XMPP discovery:',target)
 print(f'Slot origin: https://{upload_host}/httpfileupload/')
 headers={e.get('name'):e.text for e in put if e.get('name') in {'Authorization','Cookie','Expires'}}
 headers['Content-Type']='text/plain'
 try:
  with urllib.request.urlopen(urllib.request.Request(put.get('url'),data=payload,method='PUT',headers=headers),context=ctx,timeout=8) as response:
   print('PUT',response.status)
  with urllib.request.urlopen(get.get('url'),context=ctx,timeout=8) as response:
   identical=response.read()==payload
   print('GET',response.status,'identical:',identical)
   assert identical, 'downloaded bytes differ'
 except urllib.error.HTTPError as error:
  print('HTTP failure:',error.code)
  raise SystemExit(1) from None

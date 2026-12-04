#!/usr/bin/env python3
"""На WORKSTATION: CDP реального Chrome. Пароли берутся только из локального private JSON."""
import argparse,json,time,urllib.request
from pathlib import Path
import websocket
p=argparse.ArgumentParser();p.add_argument('--port',type=int,default=9222)
p.add_argument('--front',action='store_true');p.add_argument('--inspect',action='store_true');p.add_argument('--js');p.add_argument('--click-text');p.add_argument('--login',choices=['alice','bob','charlie']);p.add_argument('--navigate');p.add_argument('--new-tab');p.add_argument('--match')
p.add_argument('--attach', type=Path, help='Test file on WORKSTATION to select in Element')
a=p.parse_args()
with urllib.request.urlopen('http://127.0.0.1:'+str(a.port)+'/json/list') as r:tabs=json.load(r)
tab=next(x for x in tabs if x['type']=='page' and not x['url'].startswith('chrome://') and (not a.match or a.match in x['url']))
w=websocket.create_connection(tab['webSocketDebuggerUrl'],timeout=20,suppress_origin=True);seq=0
def call(method,params=None):
 global seq
 seq+=1;w.send(json.dumps({'id':seq,'method':method,'params':params or {}}))
 while True:
  obj=json.loads(w.recv())
  if obj.get('id')==seq:
   if 'error' in obj:raise RuntimeError('CDP command failed: '+method)
   return obj.get('result',{})
def js(source):
 out=call('Runtime.evaluate',{'expression':source,'returnByValue':True,'awaitPromise':True})
 if 'exceptionDetails' in out:raise RuntimeError('Browser evaluation failed')
 return out.get('result',{}).get('value')
if a.new_tab:call('Target.createTarget',{'url':a.new_tab});print('Browser tab opened')
if a.front:call('Page.bringToFront');print('Browser page brought to front')
if a.navigate:call('Page.navigate',{'url':a.navigate});print('Navigation requested')
if a.inspect:
 print(js('JSON.stringify({origin:location.origin,path:location.pathname,title:document.title,text:document.body.innerText.slice(0,5500),inputs:Array.from(document.querySelectorAll("input")).map(x=>({name:x.name,type:x.type,id:x.id})),buttons:Array.from(document.querySelectorAll("button")).map(x=>({text:x.innerText,aria:x.getAttribute("aria-label")}))})'))
if a.login:
 secret=json.loads(Path('/root/sa7-private/secrets.json').read_text())[a.login]
 code='''(()=>{const u=document.querySelector('#username'),p=document.querySelector('#password'); if(!u||!p) return false;u.value=%s;p.value=%s;document.querySelector('#kc-login').click();return true})()'''%(json.dumps(a.login),json.dumps(secret))
 if not js(code):raise RuntimeError('Keycloak login form not found')
 print('Credentials submitted; values omitted')
if a.click_text:
 rect=js('(()=>{const e=Array.from(document.querySelectorAll("button")).find(x=>x.innerText==='+json.dumps(a.click_text)+');if(!e)return null;const r=e.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()')
 if not rect:raise RuntimeError('Button not found')
 call('Page.bringToFront')
 for kind in ('mousePressed','mouseReleased'):call('Input.dispatchMouseEvent',dict(type=kind,button='left',clickCount=1,**rect))
 print('Button clicked')
if a.attach:
 if not a.match or tab['url'].split('/')[2] != 'matrix.lab.local':
  p.error('--attach requires a matching Element tab')
 file = a.attach.resolve(strict=True)
 if not file.is_relative_to(Path('/home/labadmin/sa7-files/source')) or not file.is_file():
  p.error('--attach accepts files in the SA7 test source directory')
 document = call('DOM.getDocument')['root']['nodeId']
 field = call('DOM.querySelector', {'nodeId': document, 'selector': 'input[type=file]'})['nodeId']
 if not field:
  raise RuntimeError('Element attachment field not found')
 call('DOM.setFileInputFiles', {'nodeId': field, 'files': [str(file)]})
 print('Test file selected')
if a.js:print(json.dumps(js(a.js),ensure_ascii=False))
w.close()

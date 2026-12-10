"""SA7 OIDC → ограниченный LiveKit JWT. Секреты и токены не журналируются."""
import asyncio,datetime,hashlib,json,logging,os,re,secrets,sqlite3,time
from pathlib import Path
import requests
from flask import Flask,abort,jsonify,redirect,request,session
from flask.sessions import SessionInterface,SessionMixin
from werkzeug.datastructures import CallbackDict
from authlib.integrations.flask_client import OAuth
from authlib.jose import JsonWebToken
from livekit import api

os.umask(0o077)
S=json.loads(Path('/etc/sa7-jwt/secrets.json').read_text())
DB='/var/lib/sa7-jwt/sessions.db';ISSUER='https://sso.lab.local/realms/lab'
ORIGIN='https://rtc.lab.local';CLIENT='livekit-meet';TTL=120
logging.basicConfig(level=logging.INFO,format='%(message)s')
log=logging.getLogger('sa7-jwt')
def db():
 c=sqlite3.connect(DB,timeout=10);c.execute('PRAGMA journal_mode=WAL');return c
with db() as c:
 c.execute('CREATE TABLE IF NOT EXISTS sessions (sid TEXT PRIMARY KEY,data TEXT,expires REAL)')
 c.execute('CREATE TABLE IF NOT EXISTS revoked (sid TEXT PRIMARY KEY,expires REAL)')
 c.execute('CREATE TABLE IF NOT EXISTS grants (rid TEXT PRIMARY KEY,kcsid TEXT,room TEXT,identity TEXT,expires REAL)')
class ServerSession(CallbackDict,SessionMixin):
 def __init__(self,data=None,sid=None):
  super().__init__(data or {},lambda obj:setattr(obj,'modified',True));self.sid=sid or secrets.token_urlsafe(32);self.modified=False
class SQLiteSessions(SessionInterface):
 def open_session(self,app,req):
  sid=req.cookies.get('sa7_session','')
  if re.fullmatch(r'[A-Za-z0-9_-]{43}',sid):
   with db() as c:
    row=c.execute('SELECT data FROM sessions WHERE sid=? AND expires>?',(sid,time.time())).fetchone()
   if row:return ServerSession(json.loads(row[0]),sid)
  return ServerSession()
 def save_session(self,app,sess,response):
  response.headers['Cache-Control']='no-store'
  with db() as c:
   revoked=sess.get('kc_sid') and c.execute('SELECT 1 FROM revoked WHERE sid=? AND expires>?',(sess['kc_sid'],time.time())).fetchone()
   if not sess or revoked:
    c.execute('DELETE FROM sessions WHERE sid=?',(sess.sid,));response.delete_cookie('sa7_session',path='/');return
   c.execute('INSERT OR REPLACE INTO sessions VALUES (?,?,?)',(sess.sid,json.dumps(dict(sess)),time.time()+1800))
  response.set_cookie('sa7_session',sess.sid,max_age=1800,secure=True,httponly=True,samesite='Lax',path='/')
app=Flask(__name__);app.secret_key=S['flask_secret'];app.session_interface=SQLiteSessions()
oauth=OAuth(app)
oauth.register(name='keycloak',client_id=CLIENT,client_secret=S['rtc_oidc_client_secret'],
 server_metadata_url=ISSUER+'/.well-known/openid-configuration',
 client_kwargs={'scope':'openid profile email','code_challenge_method':'S256'})
def event(name,**kw):
 log.info(json.dumps(dict(event=name,request_id=request.headers.get('X-Request-ID','local'),**kw),sort_keys=True))
def user():
 if not session.get('uid'):abort(401)
 with db() as c:
  revoked=c.execute('SELECT 1 FROM revoked WHERE sid=? AND expires>?',(session.get('kc_sid',''),time.time())).fetchone()
 if revoked:session.clear();abort(401)
 return session['uid']
def fetch_guard():
 if request.headers.get('Sec-Fetch-Site')=='cross-site':abort(403)
 if request.headers.get('Origin') not in (None,ORIGIN):abort(403)
def client():return api.LiveKitAPI('http://127.0.0.1:7880',S['livekit_key'],S['livekit_secret'])
async def room_create(room):
 lk=client()
 try:await lk.room.create_room(api.CreateRoomRequest(name=room,empty_timeout=120,max_participants=6))
 finally:await lk.aclose()
async def kick(room,identity):
 lk=client()
 try:
  await lk.room.remove_participant(api.RoomParticipantIdentity(room=room,identity=identity))
  return True
 except Exception:
  event('remove_participant_failed',room=room,identity=identity)
  return False
 finally:await lk.aclose()
@app.get('/livekit/jwt/login')
def login():
 fetch_guard()
 return oauth.keycloak.authorize_redirect(ORIGIN+'/livekit/jwt/oidc/callback')
@app.get('/livekit/jwt/oidc/callback')
def callback():
 try:
  token=oauth.keycloak.authorize_access_token();info=token.get('userinfo') or oauth.keycloak.parse_id_token(token)
 except Exception:
  event('oidc_callback_rejected');abort(401)
 uid=info.get('preferred_username')
 if uid not in ('alice','bob','charlie') or not info.get('sid'):abort(403)
 old=session.sid;session.clear();session.sid=secrets.token_urlsafe(32)
 with db() as c:c.execute('DELETE FROM sessions WHERE sid=?',(old,))
 session.update(uid=uid,name=info.get('name',uid),kc_sid=info['sid'],id_token=token['id_token'])
 event('oidc_login',identity=uid)
 return redirect('/call/rooms/sa7-demo')
@app.get('/livekit/jwt/session')
def current():return jsonify(identity=user(),name=session['name'],jwt_ttl=TTL)
@app.get('/livekit/jwt/connection-details')
def connection_details():
 fetch_guard();uid=user();room=request.args.get('roomName','sa7-demo')
 if not re.fullmatch(r'sa7-[a-zA-Z0-9-]{1,48}',room):abort(403)
 rid=request.headers.get('X-Request-ID','')
 if not re.fullmatch(r'[a-zA-Z0-9-]{8,80}',rid):rid=secrets.token_hex(16)
 asyncio.run(room_create(room))
 jwt=(api.AccessToken(S['livekit_key'],S['livekit_secret']).with_identity(uid)
  .with_name(session['name']).with_ttl(datetime.timedelta(seconds=TTL))
  .with_grants(api.VideoGrants(room_join=True,room=room,can_publish=True,can_subscribe=True,can_publish_data=True))
  .with_attributes({'sa7.request_id':rid}).to_jwt())
 with db() as c:
  c.execute('INSERT OR REPLACE INTO grants VALUES (?,?,?,?,?)',(rid,session['kc_sid'],room,uid,time.time()+TTL+60))
 event('jwt_issued',identity=uid,room=room,ttl=TTL,correlation_id=rid)
 return jsonify(serverUrl='wss://rtc.lab.local/livekit',roomName=room,participantName=session['name'],participantToken=jwt)
@app.post('/livekit/jwt/logout')
def logout():
 fetch_guard();user();hint=session.get('id_token');session.clear()
 from urllib.parse import urlencode
 return redirect(ISSUER+'/protocol/openid-connect/logout?'+urlencode({'id_token_hint':hint,'post_logout_redirect_uri':ORIGIN+'/'}))
@app.post('/livekit/jwt/backchannel-logout')
def backchannel():
 raw=request.form.get('logout_token','')
 if not raw or len(raw)>20000:abort(400)
 try:
  jwks=requests.get(ISSUER+'/protocol/openid-connect/certs',timeout=10).json()
  claims=JsonWebToken(['RS256']).decode(raw,jwks,claims_options={
   'iss':{'essential':True,'value':ISSUER},'aud':{'essential':True,'value':CLIENT},
   'iat':{'essential':True},'jti':{'essential':True}})
  claims.validate(leeway=10)
  assert 'http://schemas.openid.net/event/backchannel-logout' in claims.get('events',{})
  assert claims.get('sid') and 'nonce' not in claims
  assert abs(time.time()-claims['iat'])<300
 except Exception:
  event('backchannel_rejected');abort(400)
 sid=claims['sid']
 with db() as c:
  c.execute('INSERT OR REPLACE INTO revoked VALUES (?,?)',(sid,time.time()+36000))
  rows=c.execute('SELECT DISTINCT room,identity FROM grants WHERE kcsid=?',(sid,)).fetchall()
  for sessid,data in c.execute('SELECT sid,data FROM sessions').fetchall():
   if json.loads(data).get('kc_sid')==sid:c.execute('DELETE FROM sessions WHERE sid=?',(sessid,))
 removed=sum(asyncio.run(kick(room,identity)) for room,identity in rows)
 event('backchannel_logout',attempted_removals=len(rows),removed_participants=removed);return '',200
@app.post('/livekit/jwt/webhook')
def webhook():
 try:
  receiver=api.WebhookReceiver(api.TokenVerifier(S['livekit_key'],S['livekit_secret']))
  ev=receiver.receive(request.get_data(as_text=True),request.headers.get('Authorization',''))
 except Exception:abort(401)
 if ev.event=='participant_joined':
  rid=ev.participant.attributes.get('sa7.request_id','')
  with db() as c:
   grant=c.execute('SELECT kcsid,room,identity FROM grants WHERE rid=?',(rid,)).fetchone()
   revoked=grant and c.execute('SELECT 1 FROM revoked WHERE sid=? AND expires>?',(grant[0],time.time())).fetchone()
  if not grant or revoked:
   removed=asyncio.run(kick(ev.room.name,ev.participant.identity))
   event('revoked_join_removed' if removed else 'revoked_join_removal_failed',correlation_id=rid)
  else:event('participant_joined',identity=ev.participant.identity,room=ev.room.name,correlation_id=rid)
 return '',200
@app.errorhandler(Exception)
def error(exc):
 from werkzeug.exceptions import HTTPException
 if isinstance(exc,HTTPException):return jsonify(error=exc.name),exc.code
 event('request_failed',error_type=type(exc).__name__);return jsonify(error='Service unavailable'),503

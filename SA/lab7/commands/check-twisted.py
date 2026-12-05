#!/usr/bin/env python3
from twisted.internet import task,defer
from twisted.web.client import Agent,readBody
@defer.inlineCallbacks
def main(reactor):
 try:
  r=yield Agent(reactor).request(b'GET',b'https://sso.lab.local/realms/lab/.well-known/openid-configuration')
  body=yield readBody(r);print('Twisted HTTPS status:',r.code,'body bytes:',len(body))
 except Exception as e:print('Twisted HTTPS error:',repr(e))
task.react(main)

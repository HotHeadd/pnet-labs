#!/usr/bin/env python3
"""На IM: отдельные роли и базы PostgreSQL для Keycloak, Synapse и Openfire."""
import json
from pathlib import Path
import subprocess
from psycopg2.extensions import adapt

private=Path('/root/sa7-private')
creds=json.loads((private/'secrets.json').read_text())
def sql(text):
    r=subprocess.run(['runuser','-u','postgres','--','psql','-X','-q','-v','ON_ERROR_STOP=1','-At'],
        input=text,text=True,cwd='/tmp',stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    if r.returncode:
        error=r.stderr
        for value in creds.values():error=error.replace(value,'[secret]')
        raise RuntimeError(error)
    return r.stdout.strip()
subprocess.run(['systemctl','enable','--now','postgresql'],check=True)
for name,key in [('keycloak','kc_db_pw'),('synapse','synapse_db_pw'),('openfire','openfire_db_pw')]:
    exists=sql("SELECT 1 FROM pg_roles WHERE rolname='"+name+"';")
    if not exists:sql('CREATE ROLE '+name+' LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;')
    sql("SET password_encryption='scram-sha-256'; ALTER ROLE "+name+' PASSWORD '+adapt(creds[key]).getquoted().decode()+';')
    if not sql("SELECT 1 FROM pg_database WHERE datname='"+name+"';"):
        sql('CREATE DATABASE '+name+" OWNER "+name+" TEMPLATE template0 ENCODING 'UTF8' LC_COLLATE 'C' LC_CTYPE 'C';")
print(sql('SHOW listen_addresses;'))
print(sql("SELECT datname,pg_get_userbyid(datdba),pg_encoding_to_char(encoding),datcollate,datctype FROM pg_database WHERE datname IN ('keycloak','synapse','openfire') ORDER BY datname;"))
print('Database roles configured; password values omitted')

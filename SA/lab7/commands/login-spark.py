#!/usr/bin/env python3
"""Ввести пароль в уже проверенное поле Spark, не выводя значение."""
import json,os,subprocess
from pathlib import Path
s=json.loads(Path('/root/sa7-private/secrets.json').read_text())
env=dict(os.environ,DISPLAY=':0',XAUTHORITY='/home/labadmin/.Xauthority')
subprocess.run(['xdotool','mousemove','846','404','click','1','key','ctrl+a'],env=env,check=True)
subprocess.run(['xdotool','type','--clearmodifiers','--delay','40','--file','-'],
 input=s['alice'].encode(),env=env,check=True)
subprocess.run(['xdotool','mousemove','850','534','click','1'],env=env,check=True)
print('Spark login submitted; credential omitted')

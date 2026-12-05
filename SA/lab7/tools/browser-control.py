#!/usr/bin/env python3
"""Вызвать CDP helper на WORKSTATION через штатный SSH runner."""
from pathlib import Path
import shlex,subprocess,sys
root=Path(__file__).resolve().parents[3]
command=shlex.join(['sudo','/opt/sa7-browser/venv/bin/python','/tmp/sa7-browser.py',*sys.argv[1:]])
raise SystemExit(subprocess.run([sys.executable,str(root/'SA/lab7/tools/run.py'),'workstation',command]).returncode)

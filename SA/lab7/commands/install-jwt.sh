#!/bin/bash
set -euo pipefail
python3 -m venv /opt/sa7-jwt/venv
/opt/sa7-jwt/venv/bin/pip install --disable-pip-version-check Flask Authlib gunicorn livekit-api requests
/opt/sa7-jwt/venv/bin/pip freeze > /opt/sa7-jwt/requirements.lock

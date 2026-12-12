#!/bin/bash
set -euo pipefail
python3 -m venv /opt/synapse/venv
/opt/synapse/venv/bin/pip install --disable-pip-version-check 'matrix-synapse[oidc]==1.165.0' 'Twisted==25.5.0' 'service-identity==26.1.0' 'pyOpenSSL==26.5.1' 'psycopg2-binary==2.9.11'
/opt/synapse/venv/bin/python -c 'import synapse; print("Synapse",synapse.__version__)'

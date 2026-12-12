#!/usr/bin/env bash
set -euo pipefail
test "$(hostname -s)" = sa7-im
# The verified release JAR is staged on IM as /tmp/sa7-httpfileupload-1.5.0.jar.
echo '07ff01a5480c32caca6a51d1c1501c56921b7c52c446f201c603ce79499ae1d8  /tmp/sa7-httpfileupload-1.5.0.jar' | sha256sum -c -
runuser -u postgres -- psql -d openfire -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO ofproperty (name,propvalue) VALUES
 ('plugin.httpfileupload.announcedWebProtocol', 'https'),
 ('plugin.httpfileupload.announcedWebHost', 'xmpp-upload.lab.local'),
 ('plugin.httpfileupload.announcedWebPort', '443'),
 ('plugin.httpfileupload.maxFileSize', '10485760')
ON CONFLICT (name) DO UPDATE SET propvalue = EXCLUDED.propvalue;
SQL
install -m 0644 -o openfire -g openfire /tmp/sa7-httpfileupload-1.5.0.jar /var/lib/openfire/plugins/httpfileupload.jar
systemctl restart openfire
systemctl is-active openfire

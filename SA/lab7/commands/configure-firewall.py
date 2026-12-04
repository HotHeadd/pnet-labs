#!/usr/bin/env python3
"""На серверах СА7: доступ к backend только через GW, SSH только с PNET-хоста."""
from pathlib import Path
import socket,subprocess

host=socket.gethostname()
allowed={
 'sa7-gw':[
  'ip saddr 192.168.15.0/24 tcp dport { 80, 443 } accept',
  'ip saddr { 10.70.10.30, 10.70.20.20 } tcp dport { 80, 443 } accept'],
 'sa7-im':[
  'ip saddr 10.70.20.10 tcp dport { 5222, 5223, 5269, 5280, 8088 } accept'],
 'sa7-rtc':[
  'ip saddr 10.70.10.10 tcp dport { 3000, 7880, 8080 } accept',
  'ip saddr 192.168.15.0/24 tcp dport 7881 accept',
  'ip saddr 192.168.15.0/24 udp dport 50000-60000 accept']}
if host not in allowed:raise SystemExit('Unexpected host: '+host)
# Не очищаем таблицы Docker. Перезагрузка файла заменяет только правила sa7.
text='''#!/usr/sbin/nft -f
# SSH управления: только PNET-хост. Backend: только обратный прокси.
table inet sa7 { }
flush table inet sa7
table inet sa7 {
  chain input {
    type filter hook input priority filter; policy drop;
    iifname "lo" accept
    ct state invalid drop
    ct state established,related accept
    ip protocol icmp accept
    ip6 nexthdr ipv6-icmp accept
    ip saddr 192.168.15.128 tcp dport 22 accept
'''
text+=''.join('    '+line+'\n' for line in allowed[host])
text+='''    counter drop
  }
  chain forward {
    type filter hook forward priority filter; policy drop;
  }
  chain output {
    type filter hook output priority filter; policy accept;
  }
}
'''
config=Path('/etc/nftables.conf')
staging=Path('/etc/sa7-nftables.new')
staging.write_text(text);staging.chmod(0o644)
subprocess.run(['nft','-c','-f',str(staging)],check=True)
staging.replace(config)
subprocess.run(['nft','-f',str(config)],check=True)
subprocess.run(['systemctl','enable','--now','nftables'],check=True)
subprocess.run(['nft','list','chain','inet','sa7','input'],check=True)
print(host,'firewall applied; Docker tables preserved')

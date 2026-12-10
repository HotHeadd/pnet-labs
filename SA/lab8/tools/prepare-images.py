#!/usr/bin/env python3
"""На хосте PNETLab: отдельные загрузочные диски и cloud-init для SA8.

Общий образ Ubuntu не изменяется. Повторный запуск отказывается
перезаписывать уже созданные диски. Запуск: root@pnet-host
  python3 sa8-prepare-images.py
"""
import json
from pathlib import Path
import subprocess

BASE = Path('/opt/unetlab/addons/qemu/linux-ubuntu-server-22.04/virtioa.qcow2')
NODES = [  # (имя, LAN-адрес 10.80.0.x, MGMT 192.168.15.2xx)
    ('gw', 1, 241),
    ('node-a', 21, 242),
    ('node-b', 22, 243),
    ('ctrl', 10, 244),
]
LAN = '10.80.0'
MGMT_GW = '192.168.15.2'


def main():
    key = Path('/root/.ssh/id_rsa_dy.pub').read_text().strip()
    images = BASE.parent.parent
    for name, _, _ in NODES:
        if (images / ('linux-sa8-' + name)).exists():
            raise SystemExit('Уже существует образ linux-sa8-' + name)
    hosts = '127.0.0.1 localhost\n' + ''.join(
        f'{LAN}.{ip} {name}.sa8.test {name}\n' for name, ip, _ in NODES)
    for name, ip, management in NODES:
        image = images / ('linux-sa8-' + name)
        image.mkdir()
        seed = Path('/opt/unetlab/sa8-seeds') / name
        seed.mkdir(parents=True, exist_ok=True)
        network = {'version': 2, 'ethernets': {
            'ens3': {'dhcp4': False, 'addresses': [f'{LAN}.{ip}/24']},
            'ens4': {'dhcp4': False, 'addresses': [f'192.168.15.{management}/24'],
                     'routes': [{'to': 'default', 'via': MGMT_GW}],
                     'nameservers': {'addresses': ['1.1.1.1', '8.8.8.8']}}}}
        user = {'hostname': name, 'fqdn': name + '.sa8.test',
                'manage_etc_hosts': False, 'timezone': 'Europe/Moscow',
                'users': [{'name': 'labadmin', 'groups': ['sudo'],
                           'shell': '/bin/bash', 'sudo': 'ALL=(ALL) NOPASSWD:ALL',
                           'ssh_authorized_keys': [key], 'lock_passwd': True}],
                'disable_root': True, 'ssh_pwauth': False,
                'write_files': [
                    {'path': '/etc/hosts', 'content': hosts},
                    {'path': '/etc/ssh/sshd_config.d/sa8.conf',
                     'content': 'PasswordAuthentication no\nPermitRootLogin no\n'}],
                'runcmd': [['systemctl', 'enable', '--now', 'serial-getty@ttyS0.service']]}
        (seed / 'user-data').write_text('#cloud-config\n' + json.dumps(user))
        (seed / 'meta-data').write_text(json.dumps({
            'instance-id': 'sa8-' + name, 'local-hostname': name}))
        (seed / 'network-config').write_text(json.dumps(network))
        subprocess.run(['qemu-img', 'create', '-f', 'qcow2', '-F', 'qcow2',
                        '-b', str(BASE), str(image / 'virtioa.qcow2')], check=True)
        subprocess.run(['genisoimage', '-quiet', '-output', str(image / 'cdrom.iso'),
                        '-volid', 'cidata', '-joliet', '-rock',
                        'user-data', 'meta-data', 'network-config'], cwd=seed, check=True)
        print(f'{name}: {LAN}.{ip}/24; management 192.168.15.{management}/24', flush=True)


if __name__ == '__main__':
    main()

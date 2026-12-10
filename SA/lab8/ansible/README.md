# Ansible-проект СА-8 (вариант 5): WireGuard с разграничением сетевого доступа

Управляющий узел — ВМ `ctrl` (10.80.0.10). Управляемые узлы — `gw`, `node-a`,
`node-b` (подложка 10.80.0.0/24, overlay WireGuard 10.80.1.0/24).

## Структура

```
ansible.cfg                 параметры ansible, vault-файл пароля
requirements.yml            geerlingguy.nginx 3.2.0, ansible.posix 1.5.4,
                            community.crypto 2.22.0 (версии закреплены)
inventory/hosts.yml         группы vpn_nodes (gw, node-a, node-b), control
inventory/group_vars/all.yml          общие параметры: overlay, порт, матрица wg_allowed_tcp
inventory/group_vars/vpn_nodes/vault.yml   приватные ключи WireGuard (Ansible Vault)
inventory/host_vars/{gw,node-a,node-b}.yml   роль узла, адрес overlay, peers
playbooks/site.yml          точка входа: common -> wireguard_node -> nginx -> demo_web
playbooks/checks.yml        функциональные проверки матрицы доступа
roles/common/               пользователь netops, ограниченный sudo, authorized_key
roles/wireguard_node/       установка wireguard/nftables, wg0.conf из шаблона,
                            sysctl forwarding, nftables с матрицей, проверка пары ключей
roles/wireguard_node/molecule/default/      тест роли (Molecule, docker + systemd)
roles/demo_web/             самоподписанный TLS (community.crypto) и vhost'ы 443/8443
```

## Развёртывание

Управляющий узел: python3-venv + `pip install ansible-core==2.17.8` в
`/opt/ansible-venv`; пароль Vault — `/opt/ansible-venv/.vault-pass` (0600,
в репозиторий не попадает; у разработчика — `ansible/.vault-pass`).

```bash
cd ~/sa8-ansible
/opt/ansible-venv/bin/ansible-galaxy install -r requirements.yml
/opt/ansible-venv/bin/ansible-playbook playbooks/site.yml
/opt/ansible-venv/bin/ansible-playbook playbooks/checks.yml
```

## Смена матрицы (демо по варианту)

Правится `wg_allowed_tcp` в `inventory/group_vars/all.yml` (порт, разрешённое
направление, добавление/удаление peers — в `host_vars`), затем повторный запуск
`playbooks/site.yml`. Прежнее разрешение перестаёт действовать, SSH управляющего
узла сохраняется.

## Тесты роли

`/opt/ansible-venv/bin/molecule test` в `roles/wireguard_node/` — контейнер
ubuntu2204 с systemd, привилегиями и `/dev/net/tun`; проверяет установку,
права 0600, wg show, systemd unit, nftables. Статический анализ —
`ansible-lint` из корня проекта.

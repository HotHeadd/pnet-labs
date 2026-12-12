# Ansible-проект СА-8 (вариант 5): WireGuard с разграничением сетевого доступа

Управляющий узел — ВМ `ctrl` (10.80.0.10). Управляемые узлы — `gw`, `node-a`,
`node-b` (подложка 10.80.0.0/24, overlay WireGuard 10.80.1.0/24).

## Структура

```
ansible.cfg                 параметры ansible, vault-файл пароля
requirements.yml            geerlingguy.nginx 3.2.0, ansible.posix 1.5.4,
                            community.crypto 2.22.0 (версии закреплены)
inventory/hosts.yml         группы vpn_nodes (gw, node-a, node-b), control
inventory/group_vars/all/main.yml     общие параметры: overlay, порт, матрица wg_allowed_tcp
inventory/group_vars/vpn_nodes/vault.yml   приватные ключи WireGuard (Ansible Vault)
inventory/host_vars/{gw,node-a,node-b}.yml   роль узла, адрес overlay, peers
playbooks/site.yml          точка входа: common -> wireguard_node -> nginx -> demo_web
playbooks/checks.yml        функциональные проверки матрицы доступа
roles/common/               пользователь netops, sudo для точных команд диагностики, authorized_key
roles/wireguard_node/       установка wireguard-tools/nftables, wg0.conf из шаблона,
                            sysctl forwarding, nftables с матрицей, проверка пары ключей
roles/wireguard_node/molecule/default/      тест роли (Molecule, docker + systemd)
roles/demo_web/             самоподписанный TLS (community.crypto) и vhost'ы 443/8443
```

## Развёртывание

Топология и адресация описаны в [stand/README.md](../stand/README.md).
Для нового стенда используйте выгрузку топологии или сценарии из
[`tools/`](../tools/) для подготовки дисков и создания узлов в пустой лабе.
Выгрузка не содержит дисков ВМ. При создании схемы скриптом выделите CTRL
2048 МБ, как на стенде отчёта.

До запуска добавьте публичный SSH-ключ пользователя CTRL в `authorized_keys`
пользователя `labadmin` на всех трёх управляемых узлах. Проверьте подключение
и доступность `sudo` без пароля; на управляемых узлах нужен Python 3.
На CTRL установите `python3-venv` и `ansible-core==2.17.8` в окружение
`/opt/ansible-venv`. Скопируйте проект на CTRL, например в `~/sa8/ansible`.
Пароль от `inventory/group_vars/vpn_nodes/vault.yml` поместите в `.vault-pass`
в корне Ansible-проекта с правами `0600`; этот путь задан в `ansible.cfg`.
Для независимой копии без пароля командного Vault нужны собственные пары
WireGuard: зашифруйте приватные ключи под теми же именами переменных,
а публичные замените в `inventory/host_vars/` (собственные и в списках peers).

```bash
cd ~/sa8/ansible
export PATH=/opt/ansible-venv/bin:$PATH
ansible-galaxy install -r requirements.yml
ansible-playbook playbooks/site.yml
ansible-playbook playbooks/checks.yml
```

## Смена матрицы (демо по варианту)

Порт задаётся в `wg_allowed_tcp` в `inventory/group_vars/all/main.yml`.
В репозитории сохранён результат демонстрации (8443). Для повтора задайте
сначала 443, примените `playbooks/site.yml`, проверьте доступность обоих
портов через VPN, затем смените порт на 8443 и повторите прогон и проверки.
Отдельно проверьте SSH с CTRL после смены. Для демонстрации состава peers
переименуйте `inventory/group_vars/all/zz-extra-peer.yml.disabled` в
`zz-extra-peer.yml` и примените `playbooks/site.yml --tags wireguard`;
для удаления верните расширение `.disabled` и повторите прогон.

`checks.yml` ожидает HTTP 200 на разрешённом порту и сетевой таймаут
на запрещённых направлениях. Чтобы подтвердить место блокировки, на GW
можно сопоставить захваты входящего и исходящего трафика на `wg0`
и изменение счётчика `matrix default deny` в цепочке `forward`.

## Тесты роли

На CTRL с Docker и доступом к нему установите в виртуальное окружение
`molecule==24.9.0`, `molecule-docker==2.1.0` и `ansible-lint==24.12.2`.
`molecule test` в `roles/wireguard_node/` использует контейнер
ubuntu2204 с systemd, привилегиями и `/dev/net/tun`; проверяет установку,
права 0600, wg show, systemd unit, nftables. Статический анализ —
`ansible-lint` из корня проекта.

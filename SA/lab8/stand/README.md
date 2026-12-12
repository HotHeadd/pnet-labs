# СА №8, вариант 5 — WireGuard с разграничением сетевого доступа

Лаба: `/SA labs/SA8.unl`, сессия `vlad_pc` (присоединяться через Join, не
создавать вторую работающую копию с облаком pnet0). Выгрузка топологии:
`pnetlab_export-20261210.zip` (хранится одна актуальная).

Узлы — QEMU Ubuntu Server 22.04 (базовый образ `linux-ubuntu-server-22.04`,
overlay-диски `linux-sa8-*` + cloud-init seeds на хосте в
`/opt/unetlab/sa8-seeds/`), консоль VNC, вход `labadmin`
(пароль консоли — на хосте `/opt/unetlab/sa8-seeds/console-password.txt`,
SSH только по ключам).

| Узел | LAN (ens3) | MGMT (ens4) | RAM |
|---|---|---|---|
| GW | 10.80.0.1/24 | 192.168.15.241/24 | 768 МБ |
| NODE-A | 10.80.0.21/24 | 192.168.15.242/24 | 512 МБ |
| NODE-B | 10.80.0.22/24 | 192.168.15.243/24 | 512 МБ |
| CTRL | 10.80.0.10/24 | 192.168.15.244/24 | 2048 МБ |

Сети лабы: `SA8-LAN` (bridge, 10.80.0.0/24), `MGMT` (pnet0).
Overlay WireGuard — 10.80.1.0/24 (gw .1, node-a .21, node-b .22).
Текущее состояние матрицы: NODE-A → NODE-B TCP 8443 разрешено (демо
смены порта с 443), остальное между узлами VPN запрещено nftables на GW.

Ansible-проект — в репо `SA/lab8/ansible/`, на CTRL в `~/sa8/ansible`;
venv с ansible-core 2.17.8 — `/opt/ansible-venv` (в PATH добавлять:
`export PATH=/opt/ansible-venv/bin:$PATH`). Пароль Vault —
`~/sa8/ansible/.vault-pass` на CTRL (и `ansible/.vault-pass` в репо,
gitignored). Сторонние зависимости установлены (geerlingguy.nginx 3.2.0 —
в `ansible/roles/`, коллекции — в `~/.ansible/collections`).

Итоговые проверки выполнены и сняты скриншотами (`../img/`):
galaxy/lint/molecule (20-molecule-final.png), первый прогон
(30-site-first-run.png), идемпотентность (40), wg+nft на GW (50),
матрица (60, 65), checks.yml и SSH (70), смена порта (80–85), дрейф
и восстановление (90–97), peer add/remove (100, 110), пользователь netops (25).
Снимки `120-audit-*`–`140-audit-*` и текстовые результаты `../outputs/audit-*`
относятся к повторному прогону после уточнения разграничения прав и проверок.

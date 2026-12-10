# СА, лабораторная работа №8 — Ansible

Методичка: `preamble/Лабораторная работа №8 (СА).pdf` (17 стр.).
Варианты заданий — раздел 4 (стр. 14–16), общие требования — раздел 3 (стр. 13),
структура отчёта — раздел 5, контрольные вопросы — раздел 6.

## 2026-12-09 — старт лабы, закреплён вариант 5

**Вариант 5. WireGuard с разграничением сетевого доступа.** Выбран по согласованию
с пользователем как самый лёгкий по ресурсам (3 узла, маленькие ВМ) и ближайший
к навыкам команды (сетевая задача, как в БКС). Альтернативы на замену, если
преподаватель не утвердит: №3 (FastAPI + HAProxy + Keepalived) или №6 (PostgreSQL
primary/replica + PgBouncer). Не брать: №2 (GitLab, много памяти хоста), №8, №9
(экзотика для защиты).

Формулировка варианта 5 (стр. 15 методички):

- WireGuard на трёх серверах: шлюз и два узла VPN;
- общая роль конфигурации peers и маршрутов через Ansible;
- приватные ключи в Ansible Vault;
- IP forwarding и правила nftables на шлюзе;
- разрешение заданного TCP-соединения между узлами и запрет остальных
  по матрице доступа;
- добавление/удаление peers, изменение разрешённого порта и правил доступа
  через переменные; проверка, что прежнее разрешение перестаёт действовать,
  а управляющий SSH-доступ сохраняется;
- восстановление остановленной службы и идемпотентность.

Общие требования раздела 3 (выполняются поверх варианта): ≥ 3 управляемых узла
(управляющий Ansible не в счёт); inventory + playbook + собственные роли + Jinja2
+ group_vars/host_vars; одна своя роль минимум на 2 узла с разными параметрами;
≥ 1 сторонняя роль/коллекция Galaxy с закреплённой версией; Vault; управление
пользователями, правами, службами, сетевыми разрешениями; ansible-lint и Molecule
на своей роли до развёртывания; после playbook — работоспособность,
идемпотентность, восстановление после ручного изменения (дрейф).

## План стенда (черновик от 2026-12-09 — уточнён 2026-12-10, см. запись ниже)

Ubuntu Server 22.04 (базовый образ как в прошлых лабах). Рабочая сеть лабы —
внутренняя (не pnet0, чтобы VRRP/трафик лабы не попадал в облако управления);
служебный доступ — через pnet0 (VMnet8 192.168.226.0/24 хоста).

| Узел | Роль | Рабочий адрес (черновик) |
|---|---|---|
| WG-GW | шлюз: WireGuard + IP forwarding + nftables | 10.80.0.1/24 |
| NODE-A | узел VPN, инициатор разрешённого TCP-соединения | 10.80.0.21/24 |
| NODE-B | узел VPN | 10.80.0.22/24 |
| CTRL | управляющий узел Ansible (не в числе трёх) | — |

Открытые решения (спросить пользователя при настройке):

- где управляющий узел: отдельная ВМ CTRL (воспроизводимо для команды, ещё одна
  ВМ) или Ansible с хоста Mac в VMnet8 (без ВМ, но стенд менее самодостаточен);
- адресация 10.80.0.0/24 — сверить на пересечение с другими лабами;
- матрица доступа: какие TCP-соединения разрешить (например, NODE-A → NODE-B:443,
  всё остальное запрещено) — зафиксировать до написания роли.

## 2026-12-10 — стенд начат: лаба создана, образы ещё нет

Хост жив (ping ок, 19 ГБ RAM, 52 ГБ диска свободно). Проверены паттерны прошлых
лаб (SA6): cloud-init seeds + overlay-образы, доступ root@хост по ключу работает.

**Принятые решения** (вместо «открытых» из записи 2026-12-09):

- управляющий узел — **отдельная ВМ CTRL** (стенд самодостаточен, как в методичке);
- рабочая сеть SA8-LAN (bridge) `10.80.0.0/24`; overlay WireGuard `10.80.1.0/24`;
  MGMT pnet0 `192.168.15.0/24`, адреса `.241–.244` (свободны, SA6 занимает .231–.234);
- узлы: GW (10.80.0.1 / .241, 768 МБ), NODE-A (10.80.0.21 / .242, 512 МБ),
  NODE-B (10.80.0.22 / .243, 512 МБ), CTRL (10.80.0.10 / .244, 1024 МБ);
  hostnames `gw/node-a/node-b/ctrl.sa8.test`, пользователь `labadmin` по ключу
  хоста `id_rsa_dy` (cloud-init, ssh_pwauth no) — как в SA6;
- матрица доступа: разрешено только NODE-A → NODE-B по TCP 443 через WG,
  остальное между узлами VPN запрещено nftables на GW (демо: смена порта
  443→8443 переменной, прежнее разрешение перестаёт действовать).

**Сделано:**

- `SA8.unl` создана в `/SA labs/` (пустая, factory/create, код 200);
- `tools/prepare-images.py` (cloud-init seeds + overlay на хосте, диск 10G —
  базовый образ 10G, resize убран, shrink запрещён) и `tools/create-topology.py`
  (4 узла template=linux, image=linux-sa8-*, 2 сети, e0→bridge, e1→pnet0);
- баг в prepare-images.py (unpack 4 полей из 3) найден и исправлен локально.

**Не сделано / следующая сессия:**

1. Залить `prepare-images.py` на хост, запустить (после падения первого запуска
   `linux-sa8-gw` удалён; сейчас на хосте чисто, недоделанных образов нет,
   seeds не создавались). Проверить `ls /opt/unetlab/addons/qemu | grep sa8`.
2. `create-topology.py` с Mac → затем start узлов, дождаться cloud-init (~2 мин).
3. Проверка SSH: host → `ssh labadmin@192.168.15.24x` (ключ id_rsa_dy на хосте).
4. Ansible-проект в `SA/lab8/ansible/` (роль wireguard_node, Vault-ключи,
   nftables-матрица, requirements.yml с pinned ansible.posix/community.general;
   Ansible на CTRL — pip venv, ansible-core 2.16). Molecule — локально на Mac
   (docker 29.10.1 есть). Проект на CTRL возить через host-relay scp
   (Mac → root@host → labadmin@CTRL), не через консольный push.
5. Прогон playbook, все проверки варианта (матрица, смена порта, peer,
   останов службы/восстановление, идемпотентность, дрейф, живой SSH).
6. `download_lab` → `stand/`, журналы, отчёт.

## 2026-12-10 (день 2) — стенд поднят, Ansible-проект написан

Стенд: лаба SA8.unl, узлы 1=GW 2=NODE-A 3=NODE-B 4=CTRL (CTRL ram 2048),
сети 1=SA8-LAN bridge, 2=MGMT pnet0. Все e0→LAN, e1→pnet0. Образы
linux-sa8-{gw,node-a,node-b,ctrl} (cloud-init: labadmin по ключу хоста
id_rsa_dy, ssh_pwauth no). Фактические адреса совпали с планом:
gw 10.80.0.1/.241, node-a 10.80.0.21/.242, node-b 10.80.0.22/.243,
ctrl 10.80.0.10/.244. Хост-SH `ssh -i /root/.ssh/id_rsa_dy labadmin@192.168.15.24x`.

Подготовка до первого playbook (по методичке): CTRL ssh-keygen ed25519 →
публичный добавлен в authorized_keys gw/node-a/node-b (хостовым ключом).
Пароли консольного входа labadmin на всех ВМ: `Sa8wg2026`
(хранится на хосте /opt/unetlab/sa8-seeds/console-password.txt, в репо НЕ
коммитится). SSH-пароли по-прежнему выключены.

Ansible-проект в репо `SA/lab8/ansible/`, на CTRL `~/sa8/ansible`:
- роль wireguard_node (шаблоны wg0.conf.j2 и nftables.conf.j2, keypair check),
- роль common (пользователь netops + ограниченный sudo через visudo validate),
- роль demo_web (community.crypto selfsigned + vhosts 443/8443),
- сторонние: geerlingguy.nginx 3.2.0 + коллекции ansible.posix 1.5.4,
  community.crypto 2.22.0 (requirements.yml, версии закреплены),
- matrix: wg_allowed_tcp в group_vars/all.yml (A→B tcp 443), demo-порты
  443/8443 слушает nginx на node-b (для смены порта в матрице),
- приватные ключи WG в inventory/group_vars/vpn_nodes/vault.yml (Vault 1.1,
  пароль ansible/.vault-pass, 32 hex — gitignored; копия на CTRL).
Vault-файл сгенерирован и проверен расшифровкой по кругу. ВАЖНО: не
перепечатывать hex вручную (была порча при ручной копии), только генерация
командой + проверка. Также: ansible.cfg задаёт vault_password_file → CLI-флаг
--vault-password-file с ним вместе вызывает «too many vault-ids» — не дублировать.

Матрица также разрешает конечный вход на node-b: правило input
`ip saddr wg_vpn_net tcp dport {demo_web_ports}` (иначе drop на input
заблокировал бы и разрешённый трафик).

CTRL: /opt/ansible-venv (ставится ansible-core 2.17.8 — нужен для
systemd_service из методички; 2.16 не знает этот FQCN). Molecule:
24.12 требует py≥3.11, на Ubuntu 22.04 (py3.10) ставится molecule[docker]
24.6.0 + docker.io (фон, на момент записи ещё идёт). Транзит файлов
Mac→CTRL: scp на хост → `cat | ssh labadmin@VM` (sftp-scp до ВМ рвётся).
Тар с Mac: tar с AppleDouble `._*` — exclude + find -delete на месте.

## 2026-12-10 (день 2, финал) — лаба выполнена, отчёт собран

Все требования варианта 5 выполнены и сняты скриншотами в `img/`:

- ansible-galaxy (pinned geerlingguy.nginx 3.2.0 + ansible.posix 1.5.4 +
  community.crypto 2.22.0) — 10-galaxy.png;
- ansible-lint: Passed, профиль production, 0 нарушений — 15-ansible-lint.png
  (конфиг .config/ansible-lint.yml: исключены сторонние роли и отключён
  var-naming[no-role-prefix] с обоснованием);
- Molecule-тест роли (docker-контейнер ubuntu2204 + systemd + /dev/net/tun +
  ro-монтирование /lib/modules; драйвер — пакет molecule-docker 2.1.0,
  molecule 24.9.0) — 20-molecule-final.png;
- первый прогон site.yml: gw/node-a changed=12, node-b changed=23,
  failed=0 — 30-site-first-run.png;
- пользователь netops + ограниченный sudo (wg, nft, systemctl) —
  25-netops-user.png;
- wg show + nft ruleset + ip_forward на GW — 50-gw-wg-nft.png;
- матрица: NODE-A→NODE-B:443=200, :8443=000 — 60; NODE-B→NODE-A — 65;
  checks.yml asserts — 70-checks.png; SSH жив — 70-checks-ssh-alive.png;
- смена порта 443→8443 правкой wg_allowed_tcp: recap gw changed=2 — 80;
  переменная и правило forward — 82; NODE-A 443=000, 8443=200 — 85;
- дрейф (stop + правка wg0.conf → No such device) — 90; восстановление
  Ansible (changed=3) — 95; туннель поднят, drift=0 — 97;
- peer add/remove через файл-переменную zz-extra-peer.yml(.disabled) —
  100 (3 peer'а), 110 (2 peer'а).

Текущее состояние стенда: матрица 8443 (после демо смены), extra-peer
выключен (.disabled), репо и CTRL синхронны. Выгрузка stand/
pnetlab_export-20261210.zip.

Грабли дня (для будущих лаб):
- ansible.cfg на CTRL мог не обновляться при sync — тарифицировано:
  sync делать ДВУмя шагами: (1) cat tar → /tmp на VM с md5-проверкой,
  (2) отдельная ssh-команда tar xzf; конвейер `cat | ssh tar xzf -`
  молча обрывался и оставлял старые файлы (старый ansible.cfg без
  roles_path ломал резолв ролей — "role 'common' was not found").
- group_vars/all.yml (файл) + group_vars/all/ (каталог) одновременно —
  каталог затеняет файл (wg_allowed_tcp становился undefined);
  финальная структура: group_vars/all/{main.yml,zz-extra-peer.yml.disabled}.
- Порядок загрузки внутри каталога — алфавитный: main.yml перезаписывал
  значение из extra-peer.yml; демо-файл переименован в zz-*.
- Пакет `wireguard` тянет DKMS/headers (в контейнере ломается о read-only
  /lib/modules) → ставить только wireguard-tools + install_recommends: false.
- molecule 24.12 требует py≥3.11 (Ubuntu 22.04 = py3.10 → molecule 24.9.0);
  molecule-docker==24.9.0 не существует → molecule-docker 2.1.0;
  labadmin должен быть в группе docker.
- «Висящая» консоль ВМ = часто curl без -m на теперь-заблокированный порт
  (TCP drop) или XOFF (лечится ctrl-q); длинные sed-строки через VNC-набор
  ненадёжны — переносить файлами, не консолью.
- Приватные ключи WG сгенерированы локально (uv + cryptography),
  зашифрованы ansible-vault (format 1.1), проверены расшифровкой;
  НЕ перепечатывать hex-блоки руками (была порча).

## Технические заметки

- На этом Mac пакет `@local/mephi-lab` не был зарегистрирован — `typst init` и
  `make` падали. Исправлено 2026-12-09: `sh mephi-labs/install.sh` (симлинк
  в `~/Library/Application Support/typst/packages/local/mephi-lab/0.1.0`).
  `new-lab.sh` требует несуществующую папку: создавали через `typst init`
  во временную папку + копирование.
- WireGuard-роль тестировать в Molecule на контейнере с systemd + NET_ADMIN
  (`/dev/net/tun`), иначе `wg-quick` не поднимет интерфейс.
- Правки nftables на шлюзе не должны рвать SSH управляющего узла: править
  правилами с `comment` и проверять `--check`; откат — через консоль PNETLab.
- Секреты (приватные ключи peers, пароль Vault) не коммитить в открытом виде;
  репозиторий публичный.

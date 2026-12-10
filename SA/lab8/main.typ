#import "@local/mephi-lab:0.1.0": lab-report, appendixes, device-config, cli-output

#let file-listing(path, caption) = figure(
  {
    show raw: set text(size: 8.5pt)
    raw(read(path), block: true)
  },
  caption: caption,
  kind: raw,
)

#show: lab-report.with(
  lab-number: 8,
  topic: "Автоматизация управления конфигурациями распределённой серверной инфраструктуры с использованием Ansible",
  discipline: "Системное администрирование",
  student: ("Доценко В. А.", "Дзюба С. Д.", "Мартюшев В. А.", "Горячев М. А."),
  group: "Б23-505",
  teacher: "Басыня Е. А.",
  section-pagebreaks: false,
)

= Цель работы

Приобретение практических навыков автоматизации развёртывания и
администрирования распределённой серверной инфраструктуры с использованием
Ansible, включая управление конфигурациями, обеспечение воспроизводимости
и проверку работоспособности сервисов.

Выполнен вариант 5 — WireGuard с разграничением сетевого доступа.

= Задание

Вариант 5 «WireGuard с разграничением сетевого доступа»: развернуть WireGuard
на трёх серверах (шлюз и два узла VPN); средствами Ansible создать общую роль
конфигурации peers и маршрутов, обеспечить хранение приватных ключей в Vault,
IP forwarding и правила nftables на шлюзе; настроить разрешение заданного
TCP-соединения между узлами и запрет остальных соединений по матрице доступа;
автоматизировать добавление и удаление peers, изменение разрешённого порта и
правил доступа через переменные; проверить, что прежнее разрешение прекращает
действовать, а управляющий SSH-доступ сохраняется; обеспечить восстановление
остановленной службы и идемпотентность.

Общие требования: не менее трёх управляемых узлов; inventory, playbook,
собственные роли, шаблоны Jinja2, переменные групп и узлов; одна собственная
роль применяется минимум к двум узлам с разными параметрами; сторонняя роль
или коллекция из Ansible Galaxy с закреплённой версией; Ansible Vault;
управление пользователями, правами доступа, службами и сетевыми разрешениями;
проверка ansible-lint и Molecule до развёртывания; после применения playbook —
работоспособность, идемпотентность, устранение дрейфа.

= Ход работы

== Топология сети

Стенд развёрнут в PNETLab из базового образа Ubuntu Server 22.04: узлы
подготовлены cloud-init (учётная запись `labadmin`, ключи, статическая
адресация), вся последующая настройка выполняется Ansible с управляющего узла
CTRL. Схема приведена на рисунке @fig-topology, адресация — в таблице
@tbl-addressing.

#figure(
  block(width: 100%, height: 215pt, {
    let host(dx, dy, name, addr, role) = place(dx: dx, dy: dy, rect(
      width: 3.4cm, stroke: 0.7pt + black, fill: white, radius: 2pt, inset: 6pt,
    )[
      #align(center)[
        #text(weight: "bold")[#name]
        #linebreak()
        #text(size: 7.5pt)[#addr]
        #linebreak()
        #text(size: 7pt, fill: luma(90))[#role]
      ]
    ])
    let hline(dx, dy, len, dash: "solid", stroke: 0.9pt) = place(
      dx: dx, dy: dy,
      line(start: (0pt, 0pt), end: (len, 0pt), stroke: (paint: black, thickness: stroke, dash: dash)),
    )
    let vline(dx, dy, len, dash: "solid", stroke: 0.8pt) = place(
      dx: dx, dy: dy,
      line(start: (0pt, 0pt), end: (0pt, len), stroke: (paint: black, thickness: stroke, dash: dash)),
    )
    let lbl(dx, dy, body) = place(dx: dx, dy: dy, text(size: 7.5pt, fill: luma(60))[#body])

    // Узлы (верхний ряд)
    host(0.4cm, 55pt, "node-a", "10.80.0.21", "узел VPN")
    host(5.8cm, 55pt, "gw", "10.80.0.1", "шлюз VPN")
    host(11.2cm, 55pt, "node-b", "10.80.0.22", "nginx 443/8443")
    host(5.8cm, 145pt, "ctrl", "10.80.0.10", "Ansible")

    // Overlay WireGuard (пунктир над узлами)
    hline(2.1cm, 38pt, 5.4cm, dash: "dashed", stroke: 0.7pt)
    hline(7.5cm, 38pt, 5.4cm, dash: "dashed", stroke: 0.7pt)
    lbl(2.2cm, 24pt, [overlay 10.80.1.0/24 (wg0)])
    lbl(7.4cm, 24pt, [разрешено: TCP 8443 (после смены с 443)])

    // LAN-шина 10.80.0.0/24
    hline(2.1cm, 110pt, 12.3cm)
    vline(2.1cm, 92pt, 18pt)
    vline(7.5cm, 92pt, 18pt)
    vline(12.9cm, 92pt, 18pt)
    vline(7.5cm, 110pt, 35pt)
    lbl(9.2cm, 113pt, [LAN 10.80.0.0/24])

    // Служебная сеть
    lbl(2.2cm, 196pt, [MGMT pnet0: 192.168.15.241–244 (не показана)])
  }),
  caption: [Топология сети стенда СА-8],
  kind: image,
) <fig-topology>

#figure(
  table(
    columns: (auto, auto, auto, auto),
    align: center,
    table.header([*Узел*], [*Роль*], [*LAN (ens3)*], [*MGMT (ens4)*]),
    [gw], [шлюз VPN: WireGuard, IP forwarding, nftables], [10.80.0.1/24], [192.168.15.241/24],
    [node-a], [узел VPN, инициатор разрешённого соединения], [10.80.0.21/24], [192.168.15.242/24],
    [node-b], [узел VPN, демо-сервис HTTPS], [10.80.0.22/24], [192.168.15.243/24],
    [ctrl], [управляющий узел Ansible], [10.80.0.10/24], [192.168.15.244/24],
  ),
  caption: [Адресация стенда],
  kind: table,
) <tbl-addressing>

Overlay-сеть WireGuard — 10.80.1.0/24: gw — 10.80.1.1, node-a — 10.80.1.21,
node-b — 10.80.1.22. Служебная сеть pnet0 (192.168.15.0/24) используется для
начального доступа и не показана на схеме.

Топология «звезда» (hub-and-spoke) выбрана осознанно: весь трафик между
узлами VPN проходит через шлюз, поэтому матрица доступа применяется в
одной точке — в цепочке forward nftables шлюза. Это упрощает контроль
правил, их изменение через переменные и демонстрацию запрета направлений,
не включённых в матрицу. Узлы VPN содержат только собственный туннель и
входные правила конечной точки; служба WireGuard на них обслуживается
через systemd-юнит `wg-quick@wg0` с автозапуском, что обеспечивает
восстановление туннеля после сбоя или ручной остановки.

== Подготовка узлов стенда

Базовый образ Ubuntu Server 22.04 не изменяется: для каждого узла на хосте
создан отдельный overlay-диск и диск с данными cloud-init (NoCloud): учётная
запись `labadmin` с SSH-ключом, статические адреса обоих интерфейсов
(таблица @tbl-addressing), синхронизированный `/etc/hosts`. SSH-вход по паролю и
вход root отключены. Управляющий узел CTRL готовится вручную до первого
запуска playbook (требование методички): установлен python3-venv,
в виртуальном окружении — ansible-core 2.17.8, сгенерирован SSH-ключ,
публичная часть добавлена в `authorized_keys` управляемых узлов.

Список сторонних зависимостей с закреплёнными версиями приведён в листинге @lst-requirements.

#file-listing("ansible/requirements.yml", [Файл requirements.yml: роли и коллекции Ansible Galaxy]) <lst-requirements>

== Ansible-проект

Проект в репозитории имеет структуру, приведённую в листинге @lst-tree (README.md проекта); полные файлы — в Git-репозитории стенда
https://github.com/HotHeadd/pnet-labs (каталог `SA/lab8/ansible`),
инструкция по воспроизведению включена в README.md проекта.

#file-listing("ansible/README.md", [Структура Ansible-проекта (README.md)]) <lst-tree>

Собственная роль `wireguard_node` применяется ко всем трём узлам с разными
параметрами: режим шлюза и peers задаются в `host_vars` (листинги @lst-gw-vars и @lst-nodea-vars), приватные ключи — в зашифрованном файле Vault. Шаблон конфигурации туннеля — в листинге @lst-wgconf, шаблон правил nftables — в листинге @lst-nft.

#file-listing("ansible/inventory/host_vars/gw.yml", [host_vars/gw.yml: режим шлюза, peers, включение матрицы]) <lst-gw-vars>

#file-listing("ansible/inventory/host_vars/node-a.yml", [host_vars/node-a.yml: та же роль, параметры обычного узла]) <lst-nodea-vars>

#file-listing("ansible/roles/wireguard_node/templates/wg0.conf.j2", [Шаблон Jinja2 конфигурации туннеля wg0.conf.j2]) <lst-wgconf>

#file-listing("ansible/roles/wireguard_node/templates/nftables.conf.j2", [Шаблон Jinja2 правил nftables с матрицей доступа]) <lst-nft>

Матрица доступа описывается переменной `wg_allowed_tcp` в `inventory/group_vars/all/main.yml`:
каждый элемент задаёт разрешённое направление, получателя и TCP-порт (листинг @lst-matrix). Тот же список формирует входные правила конечного узла
(порты демо-сервиса из `host_vars` NODE-B) и правила `forward` на шлюзе.

#file-listing("ansible/inventory/group_vars/all/main.yml", [Общие переменные: overlay, порт и матрица разрешённых TCP-соединений]) <lst-matrix>

Приватные ключи WireGuard хранятся в Ansible Vault (листинг @lst-vault); пароль Vault
задаётся файлом `.vault-pass` на управляющем узле (в репозиторий не входит).
Задачи роли пишут ключ на узел с правами `0600`, а валидация сверяет
публичный ключ, полученный из приватного, с объявленным в `host_vars`.

#figure(
  {
    show raw: set text(size: 8.5pt)
    raw(read("ansible/inventory/group_vars/vpn_nodes/vault.yml").slice(0, 195) + " …", block: true)
  },
  caption: [Приватный ключ узла в inventory/group_vars/vpn_nodes/vault.yml (Ansible Vault)],
  kind: raw,
) <lst-vault>

Роль `common` управляет учётными записями и правами: создаёт оператора
`netops` с SSH-ключом и ограниченным sudo (только `wg`, `nft`, `systemctl`),
правило sudoers проверяется `visudo` перед записью. Роль `demo_web` готовит
на NODE-B самоподписанный сертификат средствами коллекции
community.crypto и vhost'ы nginx на портах 443 и 8443; установка самого
nginx выполняется сторонней ролью geerlingguy.nginx из Ansible Galaxy.

== Проверка проекта до развёртывания

Перед применением проект проверен ansible-lint: нарушений нет, достигнут
профиль `production` (рисунок @fig-lint). Зависимости Ansible Galaxy
устанавливаются `ansible-galaxy install -r requirements.yml` (рисунок
@fig-galaxy). Собственная роль `wireguard_node` протестирована Molecule в
изолированном контейнере Ubuntu 22.04 с systemd и доступом к `/dev/net/tun`:
converge, проверка идемпотентности и verify-проверки (права файла 0600,
`wg show`, автозапуск, ruleset nftables) выполнены успешно (рисунок
@fig-molecule).

#figure(image("img/10-galaxy.png", width: 92%), caption: [Установка зависимостей Ansible Galaxy с закреплёнными версиями], kind: image) <fig-galaxy>

#figure(image("img/15-ansible-lint.png", width: 92%), caption: [ansible-lint: Passed, профиль production, 0 нарушений], kind: image) <fig-lint>

#figure(image("img/20-molecule-final.png", width: 92%), caption: [Molecule-тест роли wireguard_node: verifier completed successfully], kind: image) <fig-molecule>

== Развёртывание стенда

Первый запуск playbook разворачивает всю инфраструктуру: пользователя и
правила sudo на трёх узлах, WireGuard-туннели, IP forwarding и матрицу
nftables на шлюзе, nginx с TLS-сертификатом и vhost'ами на NODE-B
(рисунок @fig-site-run). Все задачи завершились без ошибок: gw — changed=12,
node-a — changed=12, node-b — changed=23, failed=0.

#figure(image("img/30-site-first-run.png", width: 92%), caption: [Первый прогон ansible-playbook site.yml: RECAP без ошибок], kind: image) <fig-site-run>

Учётная запись оператора создана ролью common; sudo ограничен тремя
командами (рисунок @fig-netops).

#figure(image("img/25-netops-user.png", width: 92%), caption: [Узел NODE-A: управляемый пользователь netops и его права sudo], kind: image) <fig-netops>

Состояние шлюза после развёртывания: WireGuard-интерфейс 10.80.1.1/24 с
двумя peer'ами (handshake свежий), ruleset nftables `sa8_filter`
(input: SSH и UDP 51820; forward: policy drop и правило матрицы),
IP forwarding включён (рисунок @fig-gw).

#figure(image("img/50-gw-wg-nft.png", width: 92%), caption: [GW: wg show, nft list ruleset, адрес wg0, IP forwarding], kind: image) <fig-gw>

== Проверка матрицы доступа

С NODE-A разрешённое соединение к NODE-B:443 возвращает HTTP 200, обращение
к запрещённому порту 8443 блокируется (таймаут, exit 28); обратное
направление NODE-B → NODE-A:443 также запрещено (рисунки @fig-nodea,
@fig-nodeb). playbook checks.yml выполняет те же проверки автоматически
и формулирует результат: матрица подтверждена (рисунок @fig-checks);
SSH-доступ управляющего узла к серверам сохраняется после применения
правил nftables (рисунок @fig-ssh).

#figure(image("img/60-nodea-matrix.png", width: 92%), caption: [NODE-A: разрешённый порт 443 (HTTP 200) и заблокированный 8443 (exit 28)], kind: image) <fig-nodea>

#figure(image("img/65-nodeb-reverse.png", width: 92%), caption: [NODE-B: обратное направление к NODE-A:443 запрещено (exit 28)], kind: image) <fig-nodeb>

#figure(image("img/70-checks.png", width: 92%), caption: [Автоматические проверки playbooks/checks.yml: матрица подтверждена], kind: image) <fig-checks>

#figure(image("img/70-checks-ssh-alive.png", width: 92%), caption: [Управляющий SSH-доступ к gw и node-a сохраняется], kind: image) <fig-ssh>

== Изменение матрицы через переменные

Разрешённый порт меняется правкой переменной `wg_allowed_tcp` в
`inventory/group_vars/all/main.yml` (443 → 8443) и повторным запуском playbook.
На шлюзе обновляются только правила nftables (changed=2 — файл и
перезагрузка правил), прежнее разрешение перестаёт действовать: NODE-A
получает таймаут на порту 443 и HTTP 200 на порту 8443 (рисунки
@fig-port-recap, @fig-port-nft, @fig-port-curl).

#figure(image("img/80-port-change.png", width: 92%), caption: [Повторный прогон после смены переменной: изменён только шлюз], kind: image) <fig-port-recap>

#figure(image("img/82-port-nft.png", width: 92%), caption: [Новая переменная матрицы (8443) и правило forward на шлюзе], kind: image) <fig-port-nft>

#figure(image("img/85-nodea-after-port.png", width: 92%), caption: [NODE-A: прежнее разрешение 443 перестало действовать, разрешён 8443], kind: image) <fig-port-curl>

== Идемпотентность и дрейф

Повторный запуск playbook не вносит изменений: changed=0 на всех узлах
(рисунок @fig-idempotence). После ручного вмешательства — остановка службы
`wg-quick@wg0` и посторонняя правка `/etc/wireguard/wg0.conf` — интерфейс
отсутствует (`No such device`); повторное применение роли восстанавливает
конфигурацию и службу (node-b: changed=3), ручная правка удалена
(`grep -c drift` = 0), туннель снова активен с свежим handshake
(рисунки @fig-drift, @fig-repair, @fig-restored).

#figure(image("img/40-idempotence.png", width: 92%), caption: [Повторный прогон playbook: changed=0 на всех узлах], kind: image) <fig-idempotence>

#figure(image("img/90-drift.png", width: 92%), caption: [NODE-B: конфигурационный дрейф — служба остановлена, конфиг правлен вручную], kind: image) <fig-drift>

#figure(image("img/95-repair.png", width: 92%), caption: [Восстановление NODE-B средствами Ansible], kind: image) <fig-repair>

#figure(image("img/97-restored.png", width: 92%), caption: [NODE-B после восстановления: туннель поднят, ручная правка устранена], kind: image) <fig-restored>

== Добавление и удаление peer через переменные

Дополнительный peer шлюза описывается переменной в
`inventory/group_vars/all/zz-extra-peer.yml` (отключён — переименован в
`.disabled`). Включение файла и повторный запуск роли добавляет
третьего peer'а в конфигурацию и живой интерфейс шлюза; исключение файла
удаляет peer (рисунки @fig-peer-add, @fig-peer-remove).

#figure(image("img/100-peer-add.png", width: 92%), caption: [Включение файла переменной: peer node-c-reserved добавлен на шлюз], kind: image) <fig-peer-add>

#figure(image("img/110-peer-remove.png", width: 92%), caption: [Исключение файла переменной: peer удалён], kind: image) <fig-peer-remove>

= Заключение

В ходе работы развёрнут стенд из трёх управляемых узлов и управляющего
узла Ansible; вся настройка выполнена декларативно, средствами
playbook и ролей. Получены практические навыки:

- описание инфраструктуры в виде кода: inventory с группами и
  host_vars/group_vars, собственные роли (wireguard_node, common, demo_web),
  шаблоны Jinja2 для конфигурации туннелей и правил nftables;
- работа с секретами: приватные ключи WireGuard хранятся зашифрованными
  в Ansible Vault и проверяются при применении (сверка пары ключей);
- использование сторонних зависимостей с закреплёнными версиями
  (geerlingguy.nginx, ansible.posix, community.crypto);
- проверка проекта до развёртывания: ansible-lint (профиль production,
  0 нарушений) и Molecule-тест собственной роли в изолированном
  systemd-контейнере;
- разграничение сетевого доступа: матрица TCP-соединений задана
  переменными и применяется nftables на шлюзе; смена разрешённого порта
  (443 → 8443), добавление и удаление peer'ов выполняются правкой
  переменных и повторным запуском playbook, прежние разрешения при этом
  перестают действовать, управляющий SSH-доступ сохраняется;
- идемпотентность (повторный запуск — changed=0) и устранение
  конфигурационного дрейфа: остановленная служба и правленый вручную
  конфигурационный файл восстанавливаются повторным применением роли.

Выявленные ограничения: nftables-матрица фильтрует только транзит через
шлюз и не защищает подложку; для пополнения пар «ключи/peer'ы» при
масштабировании стенда потребуется генерация ключей средствами Ansible
(сейчас ключи предзаданы в Vault); Molecule-сценарий проверяет роль
на отдельном контейнере и не воспроизводит сетевую связность стенда.

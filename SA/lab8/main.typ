#import "@local/mephi-lab:0.1.0": lab-report

#set document(date: none)

#let file-listing(path, caption, lines: none) = figure(
  {
    show raw: set text(size: 8.5pt)
    let source = read(path).split("\n")
    let excerpt = if lines == none { source } else { source.slice(0, lines) }
    let listing = excerpt
      .filter(line => not line.trim().starts-with("#") or line.starts-with("#!"))
      .map(line => line.replace(regex("[ \t]+#.*$"), ""))
      .join("\n").trim()
    raw(listing, block: true)
  },
  caption: caption,
  kind: raw,
)

// Показываем нужные строки VNC-снимка (1024 × 768), сохраняя исходный PNG.
#let console-shot(path, first-row, last-row, caption) = figure(
  layout(size => {
    let pixel = size.width / 1024
    box(width: size.width, height: (last-row - first-row) * pixel, clip: true,
      place(top + left, dy: -first-row * pixel,
        image(path, width: size.width, height: 768 * pixel, fit: "stretch")))
  }),
  caption: caption,
  kind: image,
)

// У титульника разделитель города и года задан шаблоном.
#show regex("Москва\\s+—"): [Москва]
#show: lab-report.with(
  lab-number: 8,
  topic: "Автоматизация управления конфигурациями распределённой серверной инфраструктуры с использованием Ansible",
  discipline: "Системное администрирование",
  student: ("Доценко В. А.", "Дзюба С. Д.", "Мартюшев В. А.", "Горячев М. А."),
  group: "Б23-505",
  teacher: "Басыня Е. А.",
  year: [],
  section-pagebreaks: false,
)

= Цель работы

Приобретение практических навыков автоматизации развёртывания и
администрирования распределённой серверной инфраструктуры с использованием
Ansible, включая управление конфигурациями, обеспечение воспроизводимости
и проверку работоспособности сервисов.

= Задание

Вариант 5 «WireGuard с разграничением сетевого доступа»: развернуть WireGuard
на трёх серверах (шлюз и два узла VPN); создать общую роль Ansible
для настройки соседних узлов WireGuard и маршрутов, обеспечить хранение приватных ключей в Vault,
IP forwarding и правила nftables на шлюзе; настроить разрешение заданного
TCP-соединения между узлами и запрет остальных соединений по матрице доступа;
автоматизировать добавление и удаление узлов в конфигурации WireGuard, изменение разрешённого порта и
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
  layout(size => {
    let (a, gw, b) = (size.width / 6, size.width / 2, size.width * 5 / 6)
    let node-width = size.width / 3 - 20pt
    let host(x, y, name, role) = place(top + left, dx: x - node-width / 2, dy: y,
      rect(width: node-width, height: 38pt, stroke: 0.8pt + black, fill: white,
        align(center + horizon, text(10pt)[*#name* \ #role])),
    )
    let link(x1, y1, x2, y2, dash: "solid") = place(top + left, line(
      start: (x1, y1), end: (x2, y2),
      stroke: (paint: black, thickness: 0.8pt, dash: dash),
    ))
    block(width: size.width, height: 178pt, {
      place(top + center, text(10pt)[WireGuard (пунктир): 10.80.1.0/24])
      link(a, 24pt, gw - 16pt, 24pt, dash: "dashed")
      link(gw + 16pt, 24pt, b, 24pt, dash: "dashed")
      link(a, 108pt, b, 108pt)
      for x in (a, gw - 16pt, gw + 16pt, b) {
        link(x, 24pt, x, 48pt, dash: "dashed")
      }
      for x in (a, gw, b) {
        link(x, 86pt, x, 108pt)
      }
      link(gw, 108pt, gw, 136pt)
      place(top + left, dx: gw + node-width / 2 + 10pt, dy: 114pt,
        text(10pt)[LAN: 10.80.0.0/24],
      )
      host(a, 48pt, "NODE-A", "Узел VPN")
      host(gw, 48pt, "GW", "Шлюз WireGuard")
      host(b, 48pt, "NODE-B", "HTTPS: 443 и 8443")
      host(gw, 136pt, "CTRL", "Управляющий Ansible")
    })
  }),
  caption: [Топология сети стенда СА-8],
  kind: image,
) <fig-topology>

#block(breakable: false)[
  #figure(
    {
      set text(size: 11pt)
      set par(justify: false)
      table(
        columns: (auto, 1fr, auto, auto, auto),
        align: (left, left, right, right, right),
        inset: (x: 7pt, y: 6pt),
        stroke: (top: none, bottom: 0.4pt + black, left: none, right: none),
        table.hline(y: 0, stroke: 0.8pt + black),
        table.header(
          [*Узел*], [*Назначение*], [*LAN* \ ens3],
          [*MGMT* \ ens4], [*WireGuard* \ wg0],
        ),
        table.hline(y: 1, stroke: 0.8pt + black),
        [GW], [Шлюз VPN и фильтрация транзита], [10.80.0.1/24], [192.168.15.241/24], [10.80.1.1/24],
        [NODE-A], [Узел VPN, клиент HTTPS], [10.80.0.21/24], [192.168.15.242/24], [10.80.1.21/24],
        [NODE-B], [Узел VPN, сервер HTTPS], [10.80.0.22/24], [192.168.15.243/24], [10.80.1.22/24],
        [CTRL], [Управляющий узел Ansible], [10.80.0.10/24], [192.168.15.244/24], [—],
      )
    },
    caption: [Адресация узлов стенда],
    kind: table,
  ) <tbl-addressing>
]

Служебная сеть pnet0 (192.168.15.0/24) используется для начального доступа
и не показана на схеме. Прочерк в таблице означает отсутствие интерфейса
WireGuard у CTRL.

Топология «звезда» направляет трафик NODE-A ↔ NODE-B в VPN через GW:
на конечных узлах диапазон `10.80.1.0/24` указан в `AllowedIPs` шлюза,
а на GW за каждым узлом закреплён его адрес `/32`. Поэтому правила
транзита можно менять в одной точке — в цепочке `forward` шлюза.
Чтобы смена порта проверяла именно фильтрацию, NODE-B обслуживает HTTPS
на обоих портах до и после изменения матрицы.

== Подготовка узлов стенда

Базовый образ Ubuntu Server 22.04 не изменяется: для каждого узла на хосте
создан отдельный overlay-диск и диск с данными cloud-init (NoCloud): учётная
запись `labadmin` с SSH-ключом, статические адреса обоих интерфейсов
(таблица @tbl-addressing), синхронизированный `/etc/hosts`. SSH-вход по паролю и
вход root по SSH отключены. До первого запуска playbook на CTRL установлен `python3-venv`,
в виртуальном окружении — ansible-core 2.17.8, сгенерирован SSH-ключ,
публичная часть добавлена в `authorized_keys` управляемых узлов.

== Ansible-проект

В инвентаре три управляемых узла входят в `vpn_nodes`,
а CTRL указан отдельно в `control`. Ansible подключается по SSH
к адресам LAN. В `site.yml` сначала применяется
`common`, затем `wireguard_node` на всех узлах `vpn_nodes`; на NODE-B
после этого применяются `geerlingguy.nginx` и `demo_web`.
Проверки доступности вынесены в `checks.yml`.

Версии сторонних зависимостей закреплены в `requirements.yml`
(листинг @lst-requirements).

#block(breakable: false)[
  #file-listing("ansible/requirements.yml", [Роли и коллекции Ansible Galaxy]) <lst-requirements>
]

Собственная роль `wireguard_node` применяется ко всем трём узлам с разными
параметрами: режим шлюза и список соседних узлов задаются в `host_vars`
(листинги @lst-gw-vars и @lst-nodea-vars), приватные ключи — в зашифрованном
файле Vault. Шаблон конфигурации туннеля — в листинге @lst-wgconf, шаблон
правил nftables — в листинге @lst-nft.

#file-listing("ansible/inventory/host_vars/gw.yml", [Параметры GW: режим шлюза, список соседних узлов и включение матрицы]) <lst-gw-vars>

#file-listing("ansible/inventory/host_vars/node-a.yml", [Параметры роли для узла NODE-A]) <lst-nodea-vars>

#file-listing("ansible/roles/wireguard_node/templates/wg0.conf.j2", [Шаблон Jinja2 конфигурации туннеля wg0.conf.j2]) <lst-wgconf>

#file-listing("ansible/roles/wireguard_node/templates/nftables.conf.j2", [Шаблон Jinja2 правил nftables с матрицей доступа]) <lst-nft>

Матрица доступа описывается общей переменной `wg_allowed_tcp`:
каждый элемент задаёт адреса источника и назначения и TCP-порт (листинг
@lst-matrix). На GW цепочка `forward` по умолчанию отбрасывает пакеты,
но пропускает `established,related` и трафик по правилам матрицы.
На NODE-B отдельная переменная `demo_web_ports` открывает оба порта для
источников из VPN-подсети в цепочке `input`, поэтому при смене матрицы
входные правила NODE-B не меняются.

#file-listing("ansible/inventory/group_vars/all/main.yml", [Фрагмент общих переменных: матрица доступа], lines: 12) <lst-matrix>

Приватные ключи WireGuard хранятся в зашифрованном файле
`vault.yml`; пароль читается из `.vault-pass`
на CTRL и хранится вне Git. Роль записывает ключ и `wg0.conf` с правами
`0600`; обе задачи отключают вывод результата и содержимого diff.
Проверка сверяет публичный ключ, вычисленный из приватного, со
значением из `host_vars`.

Роль `common` создаёт оператора `netops` с SSH-ключом и записывает
правило sudoers после проверки `visudo`. Правило разрешает только
конкретные команды чтения: список соседних узлов и время последних рукопожатий `wg0`, таблицу
`inet sa8_filter` и проверку состояния служб WireGuard и nftables.
Роль `demo_web` готовит
на NODE-B самоподписанный сертификат средствами коллекции
community.crypto и vhost'ы nginx на портах 443 и 8443; установка самого
nginx выполняется сторонней ролью geerlingguy.nginx из Ansible Galaxy.

== Проверка проекта: ansible-lint и Molecule

Команда `ansible-galaxy install -r requirements.yml` подтвердила установку
роли nginx версии 3.2.0; требуемые коллекции к тому моменту уже были
установлены (рисунок @fig-galaxy). По итогам `ansible-lint` достигнут
профиль `production`, ноль нарушений. В выводе также есть предупреждения
окружения о дубликатах коллекций и устаревшем криптографическом API
(рисунок @fig-lint). Конфигурация линтера исключает сторонние роли
и правило `var-naming[no-role-prefix]`.

Сценарий Molecule запускает `wireguard_node` в контейнере Ubuntu 22.04
с systemd и `/dev/net/tun`. На этапе `verify` проверяются права `0600`
у `wg0.conf`, наличие интерфейса и ожидаемого соседнего узла, ссылка автозапуска
службы и наличие таблицы `sa8_filter` (рисунок @fig-molecule).
При повторной проверке на CTRL перед применением обновлённого проекта
на ВМ `ansible-lint` подтвердил профиль `production`, а `molecule test`
успешно завершил этапы `idempotence` и `verify` (рисунок @fig-predeploy).

#console-shot("img/10-galaxy.png", 704, 755, [Установка nginx 3.2.0; коллекции уже установлены]) <fig-galaxy>

#console-shot("img/15-ansible-lint.png", 574, 768, [Итог ansible-lint: профиль production, 0 нарушений]) <fig-lint>

#console-shot("img/20-molecule-final.png", 30, 240, [Molecule: проверки verify завершены успешно]) <fig-molecule>

#console-shot("img/120-audit-predeploy.png", 16, 164, [Повторная проверка: ansible-lint, Molecule idempotence и verify]) <fig-predeploy>

== Развёртывание стенда

Первый запуск playbook разворачивает всю инфраструктуру: пользователя и
правила sudo на трёх узлах, WireGuard-туннели, IP forwarding и матрицу
nftables на шлюзе, nginx с TLS-сертификатом и vhost'ами на NODE-B
(рисунок @fig-site-run). Все задачи завершились без ошибок: gw — changed=12,
node-a — changed=12, node-b — changed=23, failed=0.

#console-shot("img/30-site-first-run.png", 670, 768, [Первый прогон site.yml: итог по трём узлам]) <fig-site-run>

На рисунке @fig-netops показано исходное правило sudo для `netops`.
При повторной проверке правило сузили до команд диагностики с точными
аргументами.

#console-shot("img/25-netops-user.png", 62, 192, [NODE-A: учётная запись netops и её правило sudoers]) <fig-netops>

Состояние шлюза после развёртывания: WireGuard-интерфейс 10.80.1.1/24 с
двумя соседними узлами (видны недавние рукопожатия), набор правил nftables `sa8_filter`
(input: SSH и UDP 51820; forward: policy drop и правило матрицы),
IP forwarding включён (рисунок @fig-gw).

#console-shot("img/50-gw-wg-nft.png", 142, 768, [GW: состояние WireGuard, правила nftables и IP forwarding]) <fig-gw>

Повторный запуск `site.yml` при исходной матрице с TCP 443 завершился
с `changed=0` и `failed=0` на всех трёх узлах (рисунок @fig-idempotence).

#console-shot("img/40-idempotence.png", 670, 768, [Повторный прогон site.yml: changed=0 на всех узлах]) <fig-idempotence>

== Проверка матрицы доступа

С NODE-A запрос к VPN-адресу NODE-B на TCP 443 возвращает HTTP 200,
а запрос к TCP 8443 завершается по таймауту (`curl`: код выхода 28).
В обратном направлении запрос NODE-B → NODE-A:443 также завершился по
таймауту (рисунки @fig-nodea и @fig-nodeb). Запросы проверяют доступность
через VPN; проверка доверия к самоподписанному сертификату отключена.

Исходный `checks.yml` подтвердил HTTP 200 на разрешённом порту и отсутствие
HTTP-ответа на другом порту NODE-B (рисунок @fig-checks). Для обратного
запроса исходный тест принимал любой результат кроме HTTP 200.
В обновлённом тесте оба запрета требуют именно сетевого таймаута.
При исходной матрице отдельные SSH-подключения с CTRL к GW и NODE-A
успешны (рисунок @fig-ssh).

#console-shot("img/60-nodea-matrix.png", 526, 610, [NODE-A → NODE-B: HTTP 200 на TCP 443 и таймаут на TCP 8443]) <fig-nodea>

#console-shot("img/65-nodeb-reverse.png", 526, 578, [NODE-B → NODE-A: таймаут на TCP 443]) <fig-nodeb>

#console-shot("img/70-checks.png", 286, 663, [Проверки checks.yml и итог по двум узлам]) <fig-checks>

#console-shot("img/70-checks-ssh-alive.png", 0, 84, [Управляющий SSH-доступ с CTRL к GW и NODE-A при исходной матрице]) <fig-ssh>

== Изменение матрицы через переменные

Разрешённый порт меняется правкой переменной `wg_allowed_tcp` (443 → 8443)
и повторным запуском playbook.
В итогах прогона изменения есть только на GW (`changed=2`). В цепочке
`forward` правило для TCP 443 заменено правилом для TCP 8443. Команда
чтения этой цепочки выполнена с CTRL по SSH (рисунок @fig-port-nft).
Новый TCP-запрос с NODE-A к прежнему порту завершается по таймауту,
а к новому порту возвращает HTTP 200 (рисунок @fig-port-curl).

#console-shot("img/82-port-nft.png", 640, 753, [Правило для TCP 8443 в цепочке forward на GW]) <fig-port-nft>

#console-shot("img/85-nodea-after-port.png", 0, 84, [После смены: TCP 443 — таймаут, TCP 8443 — HTTP 200]) <fig-port-curl>

== Восстановление после дрейфа

После ручного вмешательства — остановки службы
`wg-quick@wg0` и посторонняя правка `/etc/wireguard/wg0.conf` — интерфейс
отсутствует (`No such device`); повторное применение роли восстанавливает
конфигурацию и службу (`node-b: changed=3`). После прогона `wg show`
показывает интерфейс и недавнее рукопожатие, а `sudo grep -c drift`
выводит `0` (рисунки @fig-drift, @fig-repair и @fig-restored).
Успешный HTTPS-запрос на разрешённый порт после восстановления отдельно
не зафиксирован.

#console-shot("img/90-drift.png", 558, 675, [NODE-B: остановка службы и ручная правка wg0.conf]) <fig-drift>

#console-shot("img/95-repair.png", 429, 768, [Повторное применение роли: перезапуск WireGuard и итог прогона]) <fig-repair>

#console-shot("img/97-restored.png", 464, 720, [NODE-B: интерфейс восстановлен; sudo grep находит 0 строк дрейфа]) <fig-restored>

== Добавление и удаление узла через переменные

Дополнительный узел задан переменной в `zz-extra-peer.yml`. Подключение
файла и повторный запуск роли добавляют третий узел в конфигурацию
и на работающий интерфейс шлюза; смена расширения файла на `.disabled`
и повторный запуск роли удаляют запись (рисунки @fig-peer-add и
@fig-peer-remove). Проверялся только состав соседних узлов на GW:
отдельную ВМ `node-c-reserved` не разворачивали.

#console-shot("img/100-peer-add.png", 606, 768, [После добавления узла шлюз показывает три публичных ключа]) <fig-peer-add>

#console-shot("img/110-peer-remove.png", 622, 768, [После удаления узла шлюз снова показывает два публичных ключа]) <fig-peer-remove>

== Повторная проверка итоговой конфигурации

После успешных проверок проекта на CTRL повторена смена порта:
при 443 запрос к NODE-B:443 вернул HTTP 200, а к 8443 завершился по
таймауту. После перехода на 8443 результаты поменялись местами. Затем с
CTRL открыты три новых SSH-соединения — к GW, NODE-A и NODE-B
(рисунок @fig-audit-port).

#console-shot("img/125-audit-port-ssh.png", 0, 320, [Смена порта и новые управляющие SSH-подключения ко всем узлам]) <fig-audit-port>

Для запроса NODE-B → NODE-A:443 сняты два захвата на интерфейсе `wg0`
шлюза с одинаковым фильтром по адресам и порту. На входе виден TCP SYN,
на выходе пакетов этого потока нет. За время пробы счётчик завершающего
правила `matrix default deny` в цепочке `forward` вырос с 7 до 9.
`checks.yml` с итоговой матрицей TCP 8443 завершился без ошибок
(рисунок @fig-audit-reverse).

#console-shot("img/130-audit-reverse.png", 0, 320, [Обратный TCP-запрос доходит до GW, но не пересылается; итог checks.yml]) <fig-audit-reverse>

После повторной остановки WireGuard на NODE-B и ручной правки `wg0.conf`
роль снова восстановила службу и файл (`changed=3` на NODE-B).
Прогон с `--diff` не вывел содержимое ключа. После восстановления
запрос NODE-A → NODE-B:8443 вернул HTTP 200, а следующий полный
`site.yml` завершился с `changed=0` и `failed=0` на всех узлах
(рисунок @fig-audit-recovered).

#console-shot("img/135-audit-recovered.png", 0, 434, [Восстановление NODE-B, HTTP 200 и итог повторного полного прогона]) <fig-audit-recovered>

На NODE-A проверены диагностические команды `netops`: чтение списка
соседних узлов, вывод таблицы nftables и проверка состояния WireGuard.
Проверка разрешений `sudo -l` подтвердила, что остановка службы этому
пользователю не разрешена (рисунок @fig-audit-netops).

#console-shot("img/140-audit-netops.png", 0, 242, [NODE-A: разрешённая диагностика и отказ в праве остановить службу]) <fig-audit-netops>

#block(breakable: false)[
= Заключение

В ходе работы развёрнут стенд из трёх управляемых узлов и управляющего
узла Ansible. Общая роль настраивает WireGuard и nftables, используя
переменные inventory и приватные ключи из Vault. На стенде подтверждены
смена разрешённого порта для новых соединений, изменение списка соседних узлов
на шлюзе и идемпотентность повторного прогона при обеих матрицах.
После ручного вмешательства восстановлены интерфейс и конфигурация
NODE-B; разрешённый HTTPS-запрос снова выполнился успешно.

Матрица действует на транзит через GW; прямой трафик в LAN не
контролируется его цепочкой `forward`. Правило `established,related`
может пропускать уже установленные соединения после смены порта:
в демонстрации проверялись новые подключения. Molecule проверяет
состояние отдельного узла, тогда как межузловые проверки выполняются
на стенде PNETLab.
]

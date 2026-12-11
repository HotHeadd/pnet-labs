#import "@local/mephi-lab:0.1.0": lab-report

#show regex("[–—]"): "-"
#set figure.caption(separator: [ - ])
#show table.cell: set par(justify: false)
#show figure.where(kind: table): set block(breakable: false)
#show figure.where(kind: raw): set block(breakable: false)
#show: lab-report.with(
  lab-number: 8,
  topic: "Мониторинг безопасности, корреляция событий и реагирование на инциденты",
  discipline: "Безопасность компьютерных сетей",
  student: ("Доценко В. А.", "Дзюба С. Д.", "Мартюшев В. А.", "Горячев М. А."),
  group: "Б23-505", teacher: "Басыня Е. А.",
  section-pagebreaks: false,
)

#let listing(caption, body) = figure(
  block(breakable: false, { set text(size: 8pt); raw(body.trim(), block: true) }),
  caption: caption,
  kind: raw,
)

#let shot(path, caption) = figure(image(path, width: 88%), caption: caption, kind: image)
#let console-shot(path, caption, rows) = figure(
  layout(size => block(
    width: 100%,
    height: size.width * rows / 1024,
    clip: true,
    place(top + left, image(path, width: size.width, height: size.width * 768 / 1024)),
  )),
  caption: caption,
  kind: image,
)
#let source-config(path, pattern) = read(path).matches(regex(pattern)).map(match => match.text.trim()).join("\n\n")

= Цель работы

Изучить методы корреляции событий безопасности и оценить обоснованность ответных мер.

= Задание

Вариант 9: N = 3 запроса, T = 75 с, W = 120 с. На учебном стенде настроить Wazuh для обнаружения серии
HTTP-запросов к /soc8/check с адреса CLIENT и выполнить пять этапов: проверка доставки контрольных
событий, проверка порога обнаружения (четыре опыта), сопоставление последовательности
A (стартовый запрос) — B (серия запросов) — C (изменение контрольного файла) с отрицательными
контролями, проверка временной блокировки средствами Active Response и интерпретация результатов
расследования с расчётом временных характеристик.

= Ход работы

== Топология и адресация стенда

Стенд собран в PNETLab из четырёх виртуальных машин Ubuntu Server 22.04 (образ
`linux-ubuntu-server-22.04`). CLIENT и первый порт IDS подключены к сегменту A, второй порт IDS
и WEB — к сегменту B; SOC, WEB и третий интерфейс IDS — к сети управления 10.80.0.0/24. Сегменты
A и B соединены только прозрачным мостом на IDS, IP-маршрутизация на IDS и WEB отключена.
Ресурсы узлов: SOC — 4 vCPU, 8 ГБ ОЗУ, диск 50 ГБ; WEB — 2 vCPU и 4 ГБ; IDS — 2 vCPU и 2 ГБ;
CLIENT — 1 vCPU и 1 ГБ. Схема стенда — рисунок @fig-topology.

#figure(image("img/topology.svg", width: 100%),
  caption: [Топология стенда: датчик Suricata в прозрачном мосте между CLIENT и WEB, доставка событий в SIEM],
  kind: image,
) <fig-topology>

#figure(
  table(
    columns: (auto, auto, auto, 1fr),
    align: left,
    table.header([*Узел*], [*Интерфейс*], [*IPv4 / префикс*], [*Сеть*]),
    [SOC], [ens3], [10.80.0.10/24], [MGMT],
    [WEB], [ens3], [10.80.0.20/24], [MGMT],
    [WEB], [ens4], [10.81.0.20/24], [NET-B],
    [CLIENT], [ens3], [10.81.0.30/24], [NET-A],
    [IDS], [ens3 / ens4], [Нет], [NET-A / NET-B, порты br0],
    [IDS], [ens5], [10.80.0.40/24], [MGMT, вне моста],
  ),
  caption: [Адресация учебного стенда],
) <tbl-addr>

В таблице @tbl-addr указана итоговая адресация. После установки сеть доставки пакетов DL
отсоединена и удалена из netplan. На итоговых снимках SOC (@soc-time) и WEB (@web-time)
бывшие интерфейсы DL не имеют адресов и находятся в состоянии DOWN. Архив PNETLab
в `stand/` содержит топологию; диски настроенных ВМ остались в рабочей сессии.
Отдельные снимки дисков ВМ до исходных опытов не сохранены; архив топологии не заменяет их.

== Синхронизация времени

Часовой пояс всех четырёх узлов — UTC. После отсоединения DL SOC использует локальный
источник chrony (stratum 8, @soc-time). WEB и IDS выбрали SOC 10.80.0.10
(@web-time и @ids-offload), CLIENT синхронизируется с WEB 10.81.0.20 через
systemd-timesyncd (@client-time). На снимках оценки смещения составили +31 мкс для WEB,
+102 мкс для IDS и −1,056 мс для CLIENT относительно их источников. Это оценки внутренней
синхронизации; отдельного внешнего эталона времени на изолированном стенде нет.

#console-shot("img/review-soc-time.png", [SOC: адресация, chrony и состояние агентов], 735) <soc-time>
#console-shot("img/review-web-time.png", [WEB: адресация, источник времени, IP-маршрутизация и версии пакетов], 420) <web-time>
#console-shot("img/review-client-time.png", [CLIENT: адрес и выбранный NTP-сервер WEB], 510) <client-time>

== Мост IDS и проверка прозрачности

Порты ens3 и ens4 объединены мостом br0 без STP. IPv6 link-local отключён для моста
настройкой `link-local: []` в `configs/61-ids-bridge.yaml`; у br0 и обоих портов нет
IP-адресов. Оба порта в состоянии forwarding, управление работает через ens5.
Захват на ens3 подтверждает прохождение ICMP-трафика в обоих направлениях с сохранением
адресов 10.81.0.30 и 10.81.0.20 (@ids-bridge). На ens3 подтверждены `promiscuity = 3`
и отключённые GRO/LRO/TSO (@ids-offload); `net.ipv4.ip_forward = 0` на IDS и WEB.

#console-shot("img/review-ids-bridge.png", [IDS: мост без IP, порты forwarding и двунаправленный захват на ens3], 460) <ids-bridge>
#console-shot("img/review-ids-offload.png", [IDS: promiscuity, параметры разгрузки ens3 и источник времени], 705) <ids-offload>

== Установка Wazuh и агентов

На SOC развёрнута серверная конфигурация Wazuh установочным сценарием `wazuh-install.sh -a`.
Изучено содержимое сценария до запуска (ветвь Wazuh 4.14, Filebeat 7.10.2); для индексатора
задано vm.max_map_count = 262144. Созданные установщиком архив и административные учётные данные
сохранены вне материалов отчёта. Состояние служб и версии компонентов — рисунки @soc-services
и @soc-versions. Версии пакетов manager, indexer, dashboard и обоих агентов — 4.14.11-1,
Filebeat — 7.10.2-2, nginx — 1.18.0-6ubuntu14.24, Suricata — 1:8.0.8-0ubuntu2
(@web-time и @ids-version).

#console-shot("img/soc-services.png", [SOC: состояние wazuh-manager, wazuh-indexer и wazuh-dashboard], 115) <soc-services>
#console-shot("img/review-versions.png", [SOC: версии установленных компонентов Wazuh и Filebeat], 100) <soc-versions>
#console-shot("img/review-ids-time.png", [IDS: версии Suricata и агента, состояние перед отключением link-local на br0], 470) <ids-version>

Агенты направляют данные на 10.80.0.10 по TCP/1514; TCP/1515 используется для регистрации.
В `agent_control -l` оба агента Active: 001 web-lab и 002 ids-lab. Поле регистрации IP у
обоих равно `any`, а `ss` показывает фактические соединения на 1514 с 10.80.0.20 и 10.80.0.40
(@soc-firewall). В разделе Endpoints панели Wazuh видны те же ID, адреса и состояние
active обоих агентов (@panel-agents). На SOC nftables разрешает доступ к 1514/1515 только через ens3 от
10.80.0.0/24 (`configs/bks8-wazuh-ingress.nft`). Оба порта доступны из MGMT; при проверке
с loopback оба соединения истекли по тайм-ауту, счётчик DROP вырос.

При повторной проверке 12 декабря 2026 г. по московскому времени на SOC были активны
Manager, Indexer, Dashboard, Filebeat и служба фильтрации портов. На WEB работали nginx,
rsyslog и агент Wazuh, на IDS — Suricata и агент Wazuh. Оба агента отображались как Active;
с WEB и IDS установились TCP-соединения с портами 1514 и 1515. С loopback оба соединения
истекли по тайм-ауту, счётчик DROP увеличился с 3 до 7 пакетов. В 23:22:53 UTC
11 декабря новый запрос с CLIENT к /soc8/start получил HTTP 200.

#console-shot("img/review-soc-firewall.png", [SOC: фильтр портов 1514/1515 и подключения агентов из MGMT], 480) <soc-firewall>
#shot("img/confirm-panel-agents.png", [Панель Wazuh: активные агенты 001 web-lab и 002 ids-lab, адреса в MGMT]) <panel-agents>

== Источники телеметрии

На WEB созданы контрольные ресурсы `/var/www/html/soc8/start` и `/var/www/html/soc8/check`
(файлы с содержимым «ready»), контрольный файл `/opt/soc8/policy.conf` (revision=0) и формат
журнала запросов `soc8` (листинг @lst-nginx). Журнал подключён к агенту web-lab в формате syslog;
системные события агент читает из journald — проверено командой `logger -t soc8-op "baseline ready"`.
Для контроля целостности в секцию syscheck добавлен каталог `/opt/soc8` с `realtime="yes"`
и `check_all="yes"`;
архив журнала агента на WEB подтверждает постановку `/opt/soc8` под мониторинг
и завершение исходного сканирования 9 декабря 2026 г. в 16:43:24 UTC (сообщение 6009).
Первичные записи из `ossec-09.log.gz` сохранены в `outputs/fim-initial-scan.txt`.

#listing([WEB: /etc/nginx/conf.d/soc8.conf], read("configs/soc8.conf")) <lst-nginx>

На IDS агенту ids-lab передаётся журнал Suricata `/var/log/suricata/eve.json` (формат json).
Настройки обоих агентов приведены в листингах @lst-web-sources и @lst-ids-source.
Suricata 8.0.8 (PPA OISF для Jammy) работает в режиме IDS через AF_PACKET на порту со стороны
CLIENT с правилами лабораторной работы № 5 (SID 1000501—1000503). Переменная HOME_NET сужена до
адреса WEB (10.81.0.20): в ЛР8 клиент и сервер находятся в одной подсети, и при HOME_NET
10.81.0.0/24 клиент входил в `$HOME_NET` и исключался из `$EXTERNAL_NET`, поэтому контрольный
запрос не давал срабатывания. Для ens3 в блоке af-packet включён `promisc`.

Контрольный запрос CLIENT к `/wp-admin/` (безопасен: IDS не блокирует, nginx отвечает 404)
зарегистрирован Suricata (SID 1000503 в fast.log и eve.json) и доставлен в Wazuh агентом ids-lab
как оповещение rule 86601 (группы ids, suricata) в 17:18:06 UTC. В конфигурации IDS также
есть штатный источник `journald`; контрольное сообщение оператора отправлено с WEB.

#listing([WEB: источники nginx и journald, каталог FIM (ossec.conf)],
  source-config("configs/ossec-web.conf", "(?s)<directories[^>]*>/opt/soc8</directories>|<localfile>\\s*(?:<location>/var/log/nginx/soc8\\.log</location>|<log_format>journald</log_format>).*?</localfile>"),
) <lst-web-sources>
#listing([IDS: источник EVE JSON (ossec.conf)],
  source-config("configs/ossec-ids.conf", "(?s)<localfile>\\s*<location>/var/log/suricata/eve\\.json</location>.*?</localfile>"),
) <lst-ids-source>

== Декодер и локальные правила

Декодер распознаёт строки формата SOC8 и заполняет поля srcip (адрес непосредственного TCP-клиента)
и url (путь запроса) — листинг @lst-decoder. Заполнение srcip необходимо для группировки обращений
и передачи адреса средству реагирования. Правила группы soc8 (листинг @lst-rules): 100813 —
стартовый запрос к /soc8/start; 100810 — обращение к контрольному ресурсу /soc8/check;
100811 — частотное правило варианта 9 (level 12, frequency 3, timeframe 75, same_srcip,
srcip 10.81.0.30); 100812 — отметка готовности оператора. Идентификаторы в зарезервированном
диапазоне 100000—120000. Проверка `wazuh-analysisd -t` ошибок не выявила.

#listing([SOC: /var/ossec/etc/decoders/local_decoder.xml], read("configs/local_decoder.xml")) <lst-decoder>
#listing([SOC: /var/ossec/etc/rules/local_rules.xml], read("configs/local_rules.xml")) <lst-rules>

В сохранённом результате `wazuh-logtest` (`outputs/soc-logtest.txt`) декодер выделяет
`srcip = 10.81.0.30` и поле `url`;
при трёх передачах строки `SOC8 peer=10.81.0.30 uri=/soc8/check` оповещение 100811 формируется
на третьем обращении (frequency 3); строка `uri=/soc8/start` соответствует правилу 100813.

#console-shot("img/review-logtest.png", [SOC: результат третьего ввода и отдельного запроса /soc8/start в wazuh-logtest], 768) <soc-logtest>

== Этап 1. Проверка полноты доставки контрольных сообщений

До опытов автоматическое реагирование отключено (секция active-response в конфигурации менеджера
появляется только на этапе 4). Доставка проверена по трём независимым каналам; для каждого
оповещения указаны поля, связывающие его с первичной записью (таблица @tbl-stage1).

#block(breakable: false)[
  #figure(
  table(
    columns: (auto, 1.15fr, 1fr, 1.1fr),
    align: left,
    table.header([*Канал*], [*Первичная запись*], [*Оповещение Wazuh*], [*Связующие поля*]),
    [Suricata (ids-lab)], [eve.json: alert, signature_id 1000503, src 10.81.0.30 → dst 10.81.0.20],
      [86601, 17:18:06 UTC; @panel-86601], [agent.id = 002; SID, адреса источника и назначения],
    [nginx (web-lab)], [soc8.log: peer = 10.81.0.30, uri = /soc8/start],
      [100813, 17:10:18.982 UTC], [agent.id = 001; data.srcip, data.url],
    [journald (web-lab)], [logger -t soc8-op «baseline ready»],
      [100812, 17:11:01.004 UTC], [agent.id = 001; program_name = soc8-op; текст сообщения],
  ),
    caption: [Доставка контрольных сообщений трёх источников],
  ) <tbl-stage1>
]

При повторной проверке 10 декабря запись EVE в 05:53:24.955901 UTC и оповещение 86601
в 05:53:26.879 UTC (id `1796882006.138252`, агент 002) имеют общий `flow_id`
1276859498292408, SID 1000503, интерфейс ens3 и одинаковые адреса источника и назначения.
Записи сохранены в `outputs/review-stage1-eve.jsonl` и `outputs/review-stage1-alerts.jsonl`.
Там же сохранены 100813 (id `1796882006.137599`, `data.srcip` 10.81.0.30,
`data.url` /soc8/start, журнал на @review-nginx) и 100812 (id `1796882199.239443`,
сообщение `baseline ready review` из journald, @review-logger). В @panel-86601 открыта
карточка оповещения Suricata `1796836686.2642868` от 9 декабря. В Wazuh Indexer
проверены документы с фильтрами `agent.name = ids-lab`, `rule.groups = suricata`
и `rule.id = 86601`. Для первого
и повторного опытов совпадают SID 1000503 и адреса 10.81.0.30 → 10.81.0.20. Идентификаторы
документов, экземпляров и связующие поля сохранены в `outputs/review-indexed-events.jsonl`.

#shot("img/confirm-index-suricata.png", [Панель: документ gMvPW6IBJkEshJNK_mZJ, оповещение 1796836686.2642868]) <panel-86601>
#console-shot("img/review-eve.png", [IDS: поля первичной записи EVE для контрольного запроса], 185) <review-eve>
#console-shot("img/review-86601.png", [SOC: те же поля в оповещении 86601 агента 002], 185) <review-86601>
#console-shot("img/review-nginx.png", [WEB: записи контрольных запросов в журнале nginx], 285) <review-nginx>
#console-shot("img/review-logger.png", [WEB: контрольное сообщение и соответствующая запись journald], 90) <review-logger>

== Этап 2. Экспериментальная проверка частотного правила

Повторные опыты выполнены 10 декабря 2026 г. при `frequency = 3`, `timeframe = 75` и
отключённом Active Response. Между сериями выдерживали более 75 с. Границы запросов
и HTTP-коды зафиксированы в консолях CLIENT и WEB. На WEB перед каждой серией и после
проверяли позицию в `/var/log/nginx/soc8.log`: этот формат не содержит времени, поэтому
строки разделены по границам чтения файла, а не по меткам Wazuh. На рисунке @stage2-nginx
показаны все 11 строк в порядке опытов: 1–2, 3–5, 6–8 и 9–11. В
`outputs/stage2-confirmation.json` сохранены байтовые границы, строки каждой серии и
соответствующие оповещения в окне наблюдения, включая их id и метки Wazuh.

#let stage2 = json("outputs/stage2-confirmation.json")
#let stage2-result(index) = {
  let e = stage2.at(index)
  let base = e.alerts.filter(alert => alert.rule.id == "100810").len()
  let threshold = e.alerts.filter(alert => alert.rule.id == "100811").len()
  [#e.requests_utc; строк nginx: #e.nginx.len(); 100810: #base, 100811: #threshold.]
}

#block(breakable: false)[
  #figure(
    block[
      #set text(size: 9pt)
      #table(
        columns: (0.9fr, 1fr, 1.15fr),
        align: left,
        table.header([*Опыт и действие*], [*Ожидаемый результат*], [*Границы запросов (UTC) и результат*]),
        [1. Два запроса CLIENT], [2 × 100810, без 100811], stage2-result(0),
        [2. Два запроса CLIENT и один с WEB к своему адресу],
          [У CLIENT два совпадения, 100811 нет], stage2-result(1),
        [3. Два запроса CLIENT, пауза 80 с, ещё один запрос],
          [К третьему запросу первые два вне окна, 100811 нет], stage2-result(2),
        [4. Три запроса CLIENT за время меньше T],
          [100811 на третьем запросе CLIENT], stage2-result(3),
      )
    ],
    caption: [Ожидания и результаты повторной проверки частотного правила],
  ) <tbl-stage2>
]

Все 11 запросов вернули HTTP 200: 2 в опыте 1, 2 с CLIENT и 1 с WEB в опыте 2,
по 3 в опытах 3 и 4 (рисунки @stage2-client-1, @stage2-client-2, @stage2-web-2,
@stage2-client-3, @stage2-client-4). В опыте 2 адрес WEB 10.81.0.20 отличался от адреса
CLIENT и не дополнил его серию: `same_srcip` и ограничение `srcip` действуют совместно.
В опыте 3 между вторым и третьим оповещениями 100810 прошло 80,036 с, поэтому два первых
запроса оказались вне окна третьего. В опыте 4 два первых запроса
дали 100810, а третий — 100811 (id #stage2.at(3).alerts.last().id, время менеджера
#stage2.at(3).alerts.last().timestamp.slice(11, 23) UTC). В 100811 текущий запрос записан
в `full_log`, предыдущие — в `previous_output`.

#console-shot("img/confirm-stage2-1-client.png", [Опыт 1: два HTTP-кода и границы серии на CLIENT], 270) <stage2-client-1>
#console-shot("img/confirm-stage2-2-client.png", [Опыт 2: два запроса с CLIENT], 270) <stage2-client-2>
#console-shot("img/confirm-stage2-2-web.png", [Опыт 2: один запрос с WEB], 230) <stage2-web-2>
#console-shot("img/confirm-stage2-3-client.png", [Опыт 3: коды ответов и пауза 80 с перед третьим запросом], 350) <stage2-client-3>
#console-shot("img/confirm-stage2-4-client.png", [Опыт 4: три запроса CLIENT в пределах окна], 300) <stage2-client-4>
#console-shot("img/confirm-stage2-nginx.png", [WEB: 11 последовательных первичных записей nginx для четырёх опытов], 270) <stage2-nginx>

Панель @panel-100811-events показывает оповещения 100811 первоначальных опытов за
9 декабря. В видимой строке с меткой 20:29:51.507 UTC+3 находится оповещение
`1796837391.2674411`, соответствующее B в @tbl-stage3 (17:29:51.507 UTC).
#shot("img/panel-events-rule-100811.png", [Панель, Events: таблица срабатываний 100811 с метками времени]) <panel-100811-events>

== Этап 3. Сопоставление оповещений HTTP и FIM

При отключённом реагировании выполнена серия: запрос /soc8/start (A), три запроса /soc8/check
в пределах T (B) и изменение контрольного файла с консоли WEB (C):
`printf "revision=1\n" >> /opt/soc8/policy.conf`. Найденные оповещения (таблица @tbl-stage3)
удовлетворяют условиям связи таблицы 4 методички.

#block(breakable: false)[
  #figure(
    table(
      columns: (1fr, auto, 1.2fr),
      align: left,
      table.header([*Событие и источник*], [*Время UTC и id экземпляра*], [*Агент и условие связи*]),
      [A. nginx: 100813, /soc8/start], [17:29:43.498 \ 1796837383.2672382],
        [Агент 001, srcip 10.81.0.30],
      [B. nginx: 100811], [17:29:51.507 \ 1796837391.2674411],
        [Агент 001, srcip 10.81.0.30; tB − tA = 8,009 с ≤ 75 с],
      [C. FIM: modified, policy.conf], [17:30:20.009 \ 1796837420.2676049],
        [Агент 001; tC − tB = 28,502 с ≤ 120 с],
    ),
    caption: [Тройка оповещений A, B, C (9 декабря 2026 г.)],
  ) <tbl-stage3>
]

Первичные записи nginx для A и B находятся в `full_log` соответствующих оповещений
из `outputs/soc8-events.jsonl` (по `id` из @tbl-stage3). У B поле `previous_output`
содержит два предыдущих запроса к /soc8/check. Запись C находится в той же выгрузке
и содержит `syscheck.event`, `syscheck.path` и контрольные суммы файла.
Атрибуты файла в оповещении FIM: md5 9464b890ad854fc94203b46f7f81c23c →
32bf316166a01f08ad35b872d6631107; sha256 aed680fc…8920d4 → 6b2d11c2…fd06f9c.
Полные суммы сохранены в `outputs/stage3-fim-attrs.txt`. Кандидат A один, неоднозначности нет.
В карточке C (@panel-fim-550) видны агент 001, правило 550, изменение /opt/soc8/policy.conf
и техника MITRE Stored Data Manipulation. В индексе за 9 декабря проверены поля агента,
пути и типа изменения для экземпляров `1796837420.2676049` и `1796837695.2691872`
из основного и контрольного опытов. Результаты сохранены в `outputs/review-indexed-events.jsonl`.

Программа `commands/correlate.py` читает записи JSONL, использует строковые `rule.id` из
выгрузки и сравнивает временные метки менеджера в UTC. Для каждого B она выбирает A с теми же
`agent.id` и `srcip` при 0 ≤ tB − tA ≤ T. При нескольких кандидатах A выбирает ближайшего к B
и выводит число кандидатов. Затем выводит каждое C с подходящим путём, тем же `agent.id`
и 0 ≤ tC − tB ≤ W. Узел web-lab — WEB: HTTP-служба в NET-B, агент в MGMT.

Для воспроизведения запустить `python3 commands/correlate.py <выборка.jsonl> 75 120` из
каталога лабы. Положительная серия и две её копии проверены на интервале
17:29:40 ≤ t < 17:30:22 UTC. Полные исходные выгрузки лежат в `outputs/`.

- *Положительный опыт:* для `soc8-events.jsonl` ожидалась одна тройка; получены три id из таблицы @tbl-stage3.
- *Без A:* из полной копии `soc8-events-noA.jsonl` исключены три стартовых оповещения.
  В интервале опыта из 15 записей удалено только нужное A. Как и ожидалось, тройки нет.
- *Запоздалое C:* в `soc8-events-ctrl2.jsonl` B имеет id `1796837537.2690234`
  (17:32:17.587 UTC), C — `1796837695.2691872` (17:34:55.375 UTC).
  Разница 157,788 с превышает W = 120 с, тройки нет. Полученный интервал больше
  заданного W + 5 = 125 с. При повторе 10 декабря запись `revision=3` запланировали
  на момент B + 125 с. В Wazuh B зарегистрировано в 05:57:37.171 UTC
  (id `1796882257.253022`), C — в 05:59:42.244 UTC (id `1796882382.273235`).
  Разница 125,073 с; `correlate.py` не нашёл тройки в `outputs/review-stage3.jsonl`.
  Изменение контрольных сумм показано на снимке @stage3-review.
- *Опыт варианта 9:* в `soc8-events-dupC.jsonl` добавлена копия C с id `9990000001.0000001`
  и `agent.id = 777` при неизменных времени и пути. Ожидалась единственная тройка с исходным
  C; программа выбрала C `1796837420.2676049` и исключила дубль по несовпадению `agent.id`.

#shot("img/confirm-index-fim.png", [Панель: оповещение 1796837420.2676049 об изменении policy.conf]) <panel-fim-550>
#console-shot("img/review-fim.png", [SOC: изменился policy.conf, контрольные суммы до и после повтора], 165) <stage3-review>

== Этап 4. Проверка применения и снятия ограничения

Перед включением реагирования сохранён исходный вывод `iptables -S` на WEB (только политики
ACCEPT, `outputs/stage4-iptables-before.txt`); подтверждено наличие исполняемого файла
/var/ossec/active-response/bin/firewall-drop и параметр timeout_allowed = yes команды firewall-drop.
Адрес CLIENT (10.81.0.30) выделен отдельной виртуальной машиной и не используется для управления.
В white_list секции global добавлены 10.80.0.10 (SOC), 10.80.0.40 (IDS) и подсеть 192.168.15.0/24,
через которую администрировали стенд до отключения DL. Для проверки панели
административное подключение прошло через IDS в сети MGMT. Dashboard принял вход
с адреса 10.80.0.40, который входит в white_list.
Адрес CLIENT остался вне списка. Секция реагирования приведена
в листинге @lst-ar (последний блок ossec_config менеджера).

#block(breakable: false)[
  #listing([SOC: секция active-response менеджера (фрагмент ossec.conf)],
    source-config("configs/ossec-soc.conf", "(?s)<active-response>\\s*<disabled>no</disabled>\\s*<command>firewall-drop</command>.*?</active-response>"),
  ) <lst-ar>
]

После проверки `wazuh-analysisd -t` менеджер перезапущен. Блокировку инициирует
100811 (B) независимо от наличия A и C. В таблице @tbl-stage4 показан полный цикл
от 10 декабря 2026 г. Записи `add` и `delete` связаны по id оповещения
`1796882707.337506` и приведены в `outputs/review-stage4.jsonl`, строки 1 и 2 соответственно.

#figure(
  table(
    columns: (auto, 1.35fr, 1fr),
    align: left,
    table.header([*Время (UTC)*], [*Событие*], [*Источник*]),
    [06:04:47], [Исходный фильтр: политики ACCEPT, правил DROP для CLIENT нет], [WEB, `iptables -S` (@ar-web)],
    [06:05:07.219], [100811; id 1796882707.337506], [Wazuh, агент 001],
    [06:05:07], [Команда `add` для агента 001], [WEB, запись 1 журнала реагирования],
    [06:05:22], [Новый запрос к /soc8/start: тайм-аут, curl 28], [CLIENT (@ar-client)],
    [06:05:31], [Действуют DROP в INPUT и FORWARD для 10.81.0.30/32], [WEB, `iptables -S` (@ar-web)],
    [06:05:32], [Локальный запрос к 127.0.0.1/soc8/start: HTTP 200], [WEB, заголовок HTTP Date (@ar-web)],
    [06:06:08], [Команда `delete` для агента 001], [WEB, запись 2 журнала реагирования],
    [06:06:12], [Правил DROP для CLIENT больше нет], [WEB, `iptables -S` (@ar-web)],
    [06:06:16], [Повторный запрос к /soc8/start: HTTP 200], [CLIENT (@ar-client)],
  ),
  caption: [Полный цикл реагирования (настроенный timeout = 60 с)],
) <tbl-stage4>

#console-shot("img/review-ar-web.png", [WEB: фильтр до, во время и после ограничения; локальный HTTP 200], 560) <ar-web>
#console-shot("img/review-ar-client.png", [CLIENT: тайм-аут во время ограничения и HTTP 200 после снятия], 450) <ar-client>

По журналу WEB разность меток `delete` и `add` составляет 61 с при заданном
тайм-ауте 60 с. Для реакции видно лишь, что метка команды `add` попала в ту же секунду UTC,
что и оповещение менеджера: это оценка порядка секунды при согласованных часах. У менеджера
метки записаны с миллисекундами, у агента — с секундами. Журнал фиксирует выполнение
команды; точный момент изменения фильтра и погрешность синхронизации отдельно не измерялись.

== Этап 5. Интерпретация результатов расследования

Хронология сопоставления событий (опыт этапа 3): 17:29:43.498 — стартовый запрос CLIENT
(nginx и 100813); 17:29:51.507 — третье обращение к /soc8/check и оповещение 100811; 17:30:20.009 —
регистрация изменения policy.conf (FIM, режим realtime). Порядок регистрации менеджером совпадает
с порядком действий на источниках. Интервалы в таблице @tbl-stage3 относятся к оповещениям менеджера;
задержка доставки между узлами по ним не измеряется.

Хронология реагирования — таблица @tbl-stage4. Пара команд `add`/`delete` и контрольные запросы
показывают временное ограничение для адреса CLIENT. Локальный nginx на WEB отвечал во время
того же ограничения.

Обоснованность трёх утверждений:

+ *Обращение с адреса CLIENT.* Подтверждено: журнал nginx содержит строки `SOC8 peer=10.81.0.30
  uri=…` (адрес непосредственного TCP-клиента), идентификатор агента (001) и поля data.srcip/data.url связывают
  оповещения с первичными записями. Недостающие данные — для идентификации оператора за CLIENT
  (учётные записи внутри ВМ клиентского сегмента не наблюдаются).
+ *Изменение файла на WEB.* Подтверждено: оповещение FIM syscheck.event = modified для
  /opt/soc8/policy.conf с контрольными суммами до и после (md5, sha256) и временем события.
  Недостающие данные — инициатор изменения: режим real-time (inotify) не сообщает пользователя
  и процесс; для этого требуется whodata = yes с подсистемой auditd.
+ *Причинная связь запроса и изменения.* По оповещениям не устанавливается: разница 28,502 с
  и общий агент допускают независимые действия. В опыте оператор изменил файл вручную.
  Связать изменение файла с обработкой конкретного HTTP-запроса в реальном расследовании
  позволили бы записи аудита о процессе (auditd: пользователь, PID, путь) или журнал приложения
  с идентификатором запроса, передаваемым между компонентами.

При общем NAT или прокси адресная блокировка затрагивает всех пользователей этого адреса.
Оповещения без автоматического вмешательства достаточно, если источник нельзя однозначно
отнести к одному клиенту, правило даёт ложные срабатывания или блокировка затрагивает
критичные компоненты.

= Заключение

На стенде из четырёх виртуальных машин развёрнут SIEM (Wazuh 4.14.11) с двумя агентами и сетевым
датчиком Suricata 8.0.8 в прозрачном мосте; настроены доставка журналов nginx и системного журнала,
контроль целостности каталога /opt/soc8 и частотное правило варианта 9 (N = 3, T = 75 с).

Проверено: контрольные события всех трёх источников доставляются (suricata — rule 86601,
nginx — 100813 с data.srcip/data.url, системный журнал — 100812); в положительном опыте
100811 сформировалось на третьем запросе с адреса CLIENT в пределах 75 с, в трёх отрицательных
опытах 100811 отсутствовало; корреляция по таблице 4 выделяет тройку
A—B—C с идентификаторами экземпляров и отбрасывает серии без A и с C за пределами окна W;
дубль C с другим agent.id игнорируется. Для Active Response подтверждены правила DROP,
тайм-аут нового соединения CLIENT и восстановление доступа. Локальный запрос WEB прошёл
во время того же цикла; разность меток `add` и `delete` в журнале агента составила 61 с.

Обоснованность мер: автоматическая блокировка оправдана при подтверждённом одиночном адресе
источника и проверенном правиле; при клиентах за общим NAT или прокси ограничение создаёт риск
отказа в обслуживании, поэтому необходимы white_list критичных узлов и режим оповещения.
Причинная связь HTTP-запроса и изменения файла на стенде не доказана: для её установления нужны
данные аудита об инициаторе изменения (whodata/auditd) или сквозной идентификатор запроса.

#import "@local/mephi-lab:0.1.0": lab-report, device-config, cli-output

#show: lab-report.with(
  lab-number: 7,
  topic: "Инфраструктура корпоративных коммуникаций: системы обмена сообщениями и видеоконференцсвязи",
  discipline: "Системное администрирование",
  student: ("Доценко В. А.", "Дзюба С. Д.", "Мартюшев В. А.", "Горячев М. А."),
  group: "Б23-505",
  teacher: "Басыня Е. А.",
  section-pagebreaks: false,
)

#set text(size: 12pt)
#set par(leading: 0.55em, spacing: 0.65em)
#set figure(gap: 0.4em)

#let terminal-shot(path, caption) = figure(image(path, width: 82%), caption: caption)

#set raw(theme: none)
#show raw.where(block: true): set text(size: 9pt)
#show raw.where(block: true): set par(leading: 0.32em)
#show figure.where(kind: raw): set figure.caption(position: top)
#show figure.where(kind: raw): set block(above: 0.65em, below: 0.65em)

#let config-listing(path, lang, caption, keep: _ => true) = figure(
  {
    show raw.line: line => {
      // Wrap only in the PDF, preferring spaces when a line is too wide.
      if line.text.clusters().len() <= 85 {
        line.body
      } else {
        line.text.matches(regex(".{1,84}(?: |$)|.{1,85}"))
          .map(part => text(part.text)).join(linebreak() + h(1em))
      }
    }
    raw(read(path).split("\n").filter(keep).join("\n"), lang: lang, block: true)
  },
  kind: raw,
  caption: [#caption \ #raw(path)],
)

#let shell-listing(command, caption) = figure(
  raw(command, lang: "bash", block: true),
  caption: caption,
)

= Цель работы

Развернуть стенд варианта 1 с Openfire 5.1.2, Synapse 1.165.0 и LiveKit 1.13.11.
Проверить, как Spark и Gajim входят по паролю OpenLDAP, а Element и Meet
используют общую сессию Keycloak. Опубликовать сервисы через nginx на TCP 443
и проверить передачу медиа по UDP отдельно от сигнализации.

= Задание

Вариант 1: «Базовая пара: Openfire и Synapse с единым входом».

- На IM развернуть Openfire для `xmpp.lab.local` с портами 5222, 5269, 5280
  и проверить чат Spark ↔ Gajim. Там же развернуть Synapse с PostgreSQL 16
  для `matrix.lab.local`, привязать API к `127.0.0.1:8008` и проверить Element Web.
- Использовать OpenLDAP как источник учётных записей и Keycloak (`realm lab`)
  для OIDC. Для Openfire вариант допускает вход по паролю каталога, если
  клиент не поддерживает XEP-0493.
- На RTC запустить LiveKit, сервис выдачи JWT и собранный из исходников Meet.
  Проверить комнату на три участника, демонстрацию экрана, канал данных и
  отказ во входе без токена и с просроченным токеном.
- Опубликовать сервисы через nginx на GW с отдельными именами,
  терминацией TLS и редиректом с 80 на 443. Закрыть прямой доступ к
  прикладным портам, включая 5222, и сравнить захваты до и после TLS.
- Сопоставить XMPP и Matrix по результатам работы клиентов, настройке,
  единому входу и расходу ресурсов; выполнить эксперименты раздела 5
  методических указаний.

= Теоретические сведения

XMPP открывает длительный XML-поток между клиентом и сервером
(источник 1). Openfire обслуживает учётные записи каталога, а Spark и
Gajim устанавливают Direct TLS к `xmpp-tcp.lab.local:443`. Метод передачи
файла согласуется отдельно, поэтому рабочий чат сам по себе не подтверждает
совместимость при обмене файлами.

В Matrix Element обращается к Synapse по HTTP Client-Server API
(источник 2). nginx передаёт `/_matrix` на `127.0.0.1:8008`; Synapse
хранит состояние в PostgreSQL. TLS защищает участок до GW, а сквозное
шифрование личного чата Element защищает содержимое на уровне клиента.

Keycloak проверяет пользователя по OpenLDAP и обслуживает два отдельных
OIDC-клиента: `synapse` и `livekit-meet` (источники 3 и 4).
Браузер повторно использует сессию Keycloak при переходе из Meet в
Element. Для доступа к SFU сервис на RTC выпускает отдельный JWT на
120 секунд с правом входа в конкретную комнату (источник 5).

LiveKit как SFU пересылает подписчикам исходные медиапотоки. Сигнализация
идёт через WebSocket на GW:443, а ICE выбирает отдельный путь для медиа;
в проверенной схеме это UDP к RTC. Статистика DTLS и SRTP позволяет
проверить защиту медиаканала отдельно от TLS сигнализации (источник 6).

= Ход работы

== Схема и параметры стенда

Четыре ВМ распределили по трём сегментам (@lst-topology-config,
@fig-topology). Клиент должен получать HTTPS через GW, а медиа напрямую от
RTC. Адреса всех интерфейсов совпали со схемой (@fig-gw-platform,
@fig-im-platform, @fig-rtc-platform, @fig-ws-platform).

#figure(image("img/topology.svg", width: 100%), caption: [Сегменты и назначение узлов СА7]) <fig-topology>

Узлам выделено: GW 2 ГиБ, IM 6 ГиБ, RTC 4 ГиБ, WORKSTATION 3 ГиБ.
Таблица 5 методических указаний предусматривает по 8 ГиБ для IM и RTC.
В фактической конфигурации проверена конференция на трёх участниках.

На GW хосты `xmpp.lab.local`, `matrix.lab.local` и `sso.lab.local`
соответствуют разным маршрутам IM через TCP 8088. Через тот же маршрут
Matrix проходит загрузка вложений; нативный XMPP отделён по имени
`xmpp-tcp.lab.local` и передаётся на IM:5223 по TLS. Для `rtc.lab.local`
GW передаёт `/call/` на RTC:3000, `/livekit/jwt/` на RTC:8080
и сигнализацию `/livekit/` на RTC:7880.
Для ссылок XMPP-вложений выделено имя `xmpp-upload.lab.local`.
Этот SNI выбирает HTTPS даже без объявления ALPN.

#figure(
  table(
    columns: (auto, 2fr, 1fr),
    table.header([*Узел*], [*Компоненты*], [*Версия*]),
    [Все ВМ], [Ubuntu Server LTS], [24.04],
    [GW, IM], [nginx], [1.24],
    [IM], [Openfire / PostgreSQL], [5.1.2 / 16],
    [IM], [Synapse / Element Web], [1.165.0 / 1.12.36],
    [IM], [Keycloak], [26.8.2],
    [RTC], [LiveKit Server / livekit-cli], [1.13.11 / 2.20.2],
    [RTC], [LiveKit Meet (ревизия)], [`489508e`],
    [WORKSTATION], [Spark / Gajim], [3.0.2 / 1.9.5],
  ),
  caption: [Версии программного обеспечения стенда],
) <tab-versions>

#shell-listing("python3 SA/lab7/tools/create-topology.py", [Создание узлов и сетей СА7]) <lst-topology-config>

== Подготовка виртуальных машин

Для всех узлов выбран официальный cloud-образ Ubuntu Server 24.04 LTS.
Контрольная сумма образа совпала с записью в `SHA256SUMS`:
#raw("04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94").
До установки приложений проверили загрузку ВМ, адреса интерфейсов и
доступ по SSH:

```bash
hostname; cloud-init status; ip -br -4 addr; systemctl is-active ssh
```

Для каждой ВМ ожидались `status: done`, адреса по схеме и `active` у SSH.
Все четыре узла сессии PNETLab 16 прошли эту проверку
(рисунки @fig-gw-platform, @fig-im-platform, @fig-rtc-platform, @fig-ws-platform).

#terminal-shot("img/gw-platform.png", [GW: завершение cloud-init, адреса трёх интерфейсов и работа SSH]) <fig-gw-platform>
#terminal-shot("img/im-platform.png", [IM: внутренняя сеть и отдельный адрес управления]) <fig-im-platform>
#terminal-shot("img/rtc-platform.png", [RTC: адреса DMZ и внешнего сегмента]) <fig-rtc-platform>
#terminal-shot("img/workstation-platform.png", [WORKSTATION: адрес внешнего клиента и работа SSH]) <fig-ws-platform>

== Настройка корневого удостоверяющего центра

Для шлюза и внутренних служб выпустили SA7 Lab CA: его сертификат
нужен клиентам для проверки доверия к серверам в `lab.local`.
Закрытый ключ оставили на PNET-хосте. Параметры выпуска включают
`basicConstraints` со значением `CA:TRUE` (@lst-ca-config).

#figure(raw(read("configs/ca-openssl.cnf"), lang: "ini", block: true), caption: [Параметры сертификата локального УЦ]) <lst-ca-config>

=== Проверка доверия в APT

На GW проверили параметры УЦ в системном хранилище и загрузку
`InRelease` по HTTPS (@lst-ca-verify). OpenSSL показал одно расширение `basicConstraints`
со значением `CA:TRUE`; сертификаты GW и IM прошли проверку подписи.
APT загрузил 256 кБ с включённой проверкой сертификата (@fig-ca-after).

#figure(image("img/ca-fixed.png", width: 100%), caption: [Один basicConstraints и успешная загрузка через APT]) <fig-ca-after>

#config-listing("commands/screens/ca-fixed.txt", "bash", [Проверка сертификата УЦ и загрузка InRelease на GW]) <lst-ca-verify>

== Каталог пользователей

XMPP и Keycloak используют OpenLDAP на IM (@lst-directory-config). Alice,
Bob и Charlie входят в `employees`, приложения читают каталог под учётной
записью `reader`. На IM подтвердились ожидаемые сокеты LDAP на loopback и
LDAPS на TCP 636, а также пути TLS-файлов (@fig-ldap-settings).

#figure(image("img/im-ldap-settings.png", width: 100%), caption: [Параметры TLS OpenLDAP и слушающие адреса]) <fig-ldap-settings>

#shell-listing("sudo python3 /tmp/sa7-configure-directory.py", [Настройка каталога на IM]) <lst-directory-config>

=== Поиск пользователей по LDAPS

Чтение каталога проверили по LDAPS, чтобы передавать учётные данные
только после проверки сертификата. `ldapsearch` должен был найти
три записи из `ou=people`; в ответе получили три пары uid/mail
и `result: 0 Success` (@fig-ldap-users).

#config-listing("commands/screens/ldap-users.txt", "bash", [Поиск пользователей по LDAPS на IM]) <lst-ldap-search>

#terminal-shot("img/im-ldap-users.png", [Три пользователя каталога, полученные по LDAPS]) <fig-ldap-users>

Отдельно проверили Root DSE и bind отсутствующего пользователя
(листинг @lst-ldap-boundaries). В первом ответе ожидалась база
`dc=lab,dc=local`, во втором — отказ с кодом 49. Оба результата
совпали с ожидаемыми (@fig-ldap-boundaries).

#figure(raw(read("commands/check-ldap-boundaries.sh"), lang: "bash", block: true), caption: [Проверка Root DSE и отказа в LDAP bind]) <lst-ldap-boundaries>
#terminal-shot("img/im-ldap-boundaries.png", [База поиска каталога и отказ в аутентификации]) <fig-ldap-boundaries>

== Базы данных приложений

Для изоляции приложений создали три базы PostgreSQL с отдельными владельцами
(@lst-postgres-config). Запрос подтвердил ожидаемые параметры: три базы в
UTF8 с локалью C и `listen_addresses=localhost` (@fig-postgres).

#terminal-shot("img/im-postgres.png", [Базы приложений и доступ PostgreSQL только через localhost]) <fig-postgres>

#shell-listing("sudo python3 /tmp/sa7-configure-postgres.py", [Создание ролей и баз PostgreSQL на IM]) <lst-postgres-config>

== Ограничение сетевого доступа

Клиентам нужен доступ к GW и медиапортам RTC. Поэтому на трёх серверах
задали `DROP` для входящих и транзитных пакетов, а SSH разрешили только
с `192.168.15.128`. У клиента должны были остаться TCP 80 и 443 на GW
и UDP 50000–60000 на RTC. Прикладные порты IM и RTC доступны только со
шлюза; TCP 7881 закрыт для клиентской сети.

Правила задали сценарием @lst-firewall-setup. Итоговые файлы приведены
в @lst-gw-firewall, @lst-im-firewall и @lst-rtc-firewall.
Загруженные правила на всех трёх ВМ подтвердили
заданную политику (@fig-gw-fw, @fig-im-fw, @fig-rtc-fw).

#terminal-shot("img/gw-firewall.png", [Правила доступа на GW]) <fig-gw-fw>
#terminal-shot("img/im-firewall.png", [Доступ к приложениям IM только со шлюза]) <fig-im-fw>
#terminal-shot("img/rtc-firewall-final.png", [Итоговые правила RTC: UDP для медиатрафика, TCP к приложениям только от GW]) <fig-rtc-fw>

#shell-listing("sudo python3 /tmp/sa7-configure-firewall.py", [Настройка nftables: команда выполняется на GW, IM и RTC]) <lst-firewall-setup>

=== Проверка внешних портов

С WORKSTATION проверили внешнюю доступность (@lst-external-ports). Как и
ожидалось, TCP 80/443 на GW открыты, GW:5222 и RTC:7881 фильтруются. HTTP
вернул 308, Matrix по HTTPS — 200 с проверкой сертификата
(@lst-external-ports-result).

#shell-listing("sudo bash /tmp/sa7-check-external-ports.sh", [Проверка TCP-портов и HTTP-редиректа с рабочей станции]) <lst-external-ports>

#figure(
  raw(read("outputs/workstation-external-ports.txt").split("\n")
    .filter(line => not line.starts-with("/tmp/"))
    .join("\n").trim(), block: true, lang: "text"),
  caption: [Доступность TCP-портов, редирект и результат проверки сертификата],
) <lst-external-ports-result>

== Сервер XMPP Openfire

Для Openfire 5.1.2 выбрали LDAP для входа пользователей и PostgreSQL
для хранения состояния XMPP. Клиентский трафик должен идти по TLS:
шлюз соединяется с `xmpp.lab.local` на внутреннем TCP 5223. Панель
управления слушает loopback:9090. В итоговой конфигурации GW не публикует
панель через `xmpp.lab.local` (проверка @fig-proxy-trust). Настройки внесли сценарием
@lst-openfire-setup. На IM подтвердились домен,
LDAP-провайдер, обязательный TLS и слушающие порты (@fig-openfire-settings).

#figure(image("img/im-openfire-settings.png", width: 100%), caption: [LDAP-провайдер, домен и обязательный TLS в Openfire]) <fig-openfire-settings>
#shell-listing("sudo python3 /tmp/sa7-configure-openfire.py", [Настройка Openfire, LDAP и PostgreSQL на IM]) <lst-openfire-setup>

== Федерация пользователей в Keycloak

В Keycloak 26.8.2 подключили OpenLDAP в режиме `READ_ONLY`, чтобы
каталог оставался источником учётных записей. Для Synapse и Meet
завели два confidential-клиента с разными адресами возврата.
Контейнер и realm настроили командами из листинга @lst-keycloak-setup.
В `realm lab` ожидались
три пользователя из `ou=people,dc=lab,dc=local` и оба клиента с выключенным
password grant. Проверка подтвердила параметры и синхронизацию Alice,
Bob и Charlie (@fig-keycloak). Access token действует 300 секунд.
Настройка LDAP-федерации соответствует #link("https://www.keycloak.org/docs/26.8.1/server_admin/")[руководству Keycloak].

#figure(image("img/im-keycloak.png", width: 100%), caption: [Realm lab, LDAP READ_ONLY, пользователи и OIDC-клиенты]) <fig-keycloak>

#shell-listing(
  "sudo python3 /tmp/sa7-configure-keycloak-runtime.py\n"
  + "sudo python3 /tmp/sa7-configure-keycloak.py",
  [Запуск Keycloak и настройка realm на IM],
) <lst-keycloak-setup>

== Synapse и Element Web

Synapse 1.165.0 привязали к `127.0.0.1:8008`, чтобы клиент не мог обойти
nginx. Element Web 1.12.36 открывает `matrix.lab.local` и использует
сессию Keycloak вместо локального пароля. Команды настройки IM
приведены в листинге @lst-synapse-setup.
После запуска ожидались `active`, сокет на loopback и провайдер SA7 Keycloak
в API входа. На IM получили все три результата (@fig-synapse).
Журнал IM зафиксировал запуск `synapse.service` (листинг @lst-synapse-start).

#figure(
  raw(read("outputs/im-synapse-state.txt").split("\n")
    .find(line => line.contains("Started synapse.service")).trim(), block: true, lang: "text"),
  caption: [Строка запуска Synapse из журнала systemd на IM],
) <lst-synapse-start>

OIDC и back-channel logout настроены по #link("https://element-hq.github.io/synapse/v1.163/openid.html")[руководству Synapse].

#figure(image("img/im-synapse.png", width: 100%), caption: [Версия Synapse, loopback HTTP и доступные способы входа]) <fig-synapse>

#shell-listing(
  "sudo python3 /tmp/sa7-configure-im-web.py\n"
  + "sudo python3 /tmp/sa7-configure-synapse.py",
  [Настройка прокси, Element Web и Synapse на IM],
) <lst-synapse-setup>

=== Проверка адреса возврата OIDC

Проверили защиту адреса возврата и отказ в обходе OIDC
(@lst-identity-checks). Как ожидалось, зарегистрированный callback вернул
форму входа и 200, `/not-a-callback` — 400 с `Invalid parameter:
redirect_uri`. Локальный вход Synapse через `m.login.password` вернул 400
(@fig-identity-checks).

#figure(image("img/workstation-identity-boundaries.png", width: 100%), caption: [Отказ локального входа Synapse и проверка OIDC callback]) <fig-identity-checks>

#shell-listing("sudo bash /tmp/sa7-check-identity-boundaries.sh", [Проверка входа в Synapse и адреса возврата Keycloak]) <lst-identity-checks>

== Общий внешний TLS-порт

HTTPS и нативный XMPP опубликовали через один внешний порт TCP 443.
По SNI и ALPN nginx должен направлять HTTPS на 8443, а XMPP на 8444
и далее в Openfire с проверкой сертификата IM. Настройки шлюза
загрузили командой из листинга @lst-gateway-setup. Шлюз применил маршруты (@fig-nginx-mux);
через TCP 443 заработали HTTPS и чат Spark/Gajim
(@lst-external-ports-result, @fig-gajim-chat).

#figure(image("img/gw-nginx-mux.png", width: 100%), caption: [Маршрутизация TLS по SNI и ALPN на GW]) <fig-nginx-mux>

#shell-listing("sudo python3 /tmp/sa7-configure-gateway.py", [Настройка nginx на GW]) <lst-gateway-setup>

== Видеосвязь LiveKit

LiveKit Server 1.13.11 настроили на `192.168.15.243` (`ens4`), чтобы
клиент передавал UDP напрямую. С параметром `auto_create=false`
комнату создаёт авторизованный сервис выдачи JWT. Код сервиса
`jwt-app.py` передали на RTC в `/tmp/sa7-jwt-app.py`; затем
на RTC выполнили команды из листинга @lst-livekit-setup.
После запуска ожидались три активные службы,
UDP 50000–60000 и предел шесть участников. На RTC все три службы
запустились с этими параметрами (@fig-livekit-settings).

#figure(image("img/rtc-livekit-settings.png", width: 100%), caption: [Параметры SFU и службы LiveKit, JWT и Meet]) <fig-livekit-settings>

#shell-listing(
  "sudo python3 /tmp/sa7-configure-livekit.py\n"
  + "sudo python3 /tmp/sa7-configure-jwt.py\n"
  + "sudo python3 /tmp/sa7-configure-meet.py",
  [Настройка SFU, сервиса выдачи JWT и Meet на RTC],
) <lst-livekit-setup>

=== Вход и три участника

Для входа трёх участников открыли отдельные профили Chrome, чтобы
не смешивать их сессии. В каждом профиле перешли на
`https://rtc.lab.local/livekit/jwt/login`, вошли в Keycloak и выбрали
`Join Room`. В профиле Alice проверили общий вход: открыли
`https://matrix.lab.local/` и последовательно нажали `Sign in`,
`Continue with SA7 Keycloak` и `Continue`.

Ожидали три подключения в `sa7-demo` и переход Alice в Element без
ввода пароля. Element открылся как #raw("@alice:matrix.lab.local")
в уже действующей сессии Keycloak (@fig-matrix-alice).

#figure(image("img/workstation-matrix-alice.png", width: 100%), caption: [Element после входа Alice через действующую сессию Keycloak]) <fig-matrix-alice>

В `sa7-demo` отобразились все трое (@fig-meet-three). Для камеры и
микрофона использовали тестовые источники Chrome; захват рабочего
стола проверили отдельно.

#figure(image("img/workstation-meet-three.png", width: 100%), caption: [Три участника LiveKit Meet с тестовыми видеопотоками]) <fig-meet-three>

=== Повторный вход при закрытом ICE/TCP

После закрытия TCP 7881 (@lst-rtc-firewall) проверили новый вход Charlie. В
его профиле повторили вход через Keycloak и `Join Room`. Запрос в DevTools
(@lst-rtc-udp-query) подтвердил ожидаемый UDP-маршрут к
`192.168.15.243:50246`. Воспроизводились все три потока
(@fig-rtc-udp-rejoin, @lst-rtc-udp-rejoin).

#figure(
  ```js
  const pc = window.__lk_room.engine.pcManager.publisher._pc;
  const stats = await pc.getStats();
  const transport = [...stats.values()].find(x => x.type === 'transport');
  const pair = stats.get(transport.selectedCandidatePairId);
  const remote = stats.get(pair.remoteCandidateId);
  console.log(remote.protocol, remote.address, remote.port,
    transport.dtlsState);
  ```,
  kind: raw,
  caption: [Запрос для повторной проверки ICE-маршрута],
) <lst-rtc-udp-query>

#figure(image("img/workstation-rtc-udp-rejoin.png", width: 100%), caption: [Новый вход Charlie в комнату при закрытом TCP 7881]) <fig-rtc-udp-rejoin>

#config-listing("outputs/rtc-udp-rejoin.json", "json", [Сохранённая статистика нового подключения Charlie]) <lst-rtc-udp-rejoin>

=== Обмен данными

Для проверки канала данных сначала запустили обработчик у Bob, затем
отправили сообщение от Alice командами из @lst-data-command.
Тема `sa7-proof` отделяет контрольное сообщение от других, а
`reliable: true` включает надёжный режим передачи. У Bob ожидались строка
`SA7 data-channel: Alice to Bob and Charlie`, тема `sa7-proof` и отправитель
`alice`. Обработчик получил все три значения (@fig-data-channel).

#figure(image("img/workstation-data-channel.png", width: 100%), caption: [Получение данных Alice на стороне Bob и захват рабочего стола]) <fig-data-channel>

#figure(raw(
  "// Bob: install the receiver before sending from Alice.\n"
  + "window.__sa7Data = [];\n"
  + "window.__lk_room.on('dataReceived', (bytes, sender, kind, topic) => {\n"
  + "  if (topic === 'sa7-proof') window.__sa7Data.push({\n"
  + "    from: sender.identity, text: new TextDecoder().decode(bytes), topic\n"
  + "  });\n"
  + "});\n"
  + "// Alice: send in the same room.\n"
  + "await window.__lk_room.localParticipant.publishData(\n"
  + "  new TextEncoder().encode('SA7 data-channel: Alice to Bob and Charlie'),\n"
  + "  { reliable: true, topic: 'sa7-proof' }\n"
  + ");\n"
  + "// Bob: read the received payload.\n"
  + "JSON.stringify(window.__sa7Data);",
  lang: "js", block: true,
), caption: [Последовательность команд SDK в браузерных профилях Bob и Alice]) <lst-data-command>

=== Передача окна рабочего стола

Для проверки захвата реального окна в профиле Alice отключили тестовые
устройства, камеру и микрофон. В Meet выбрали `Share screen → Window`,
указали терминал и нажали `Share`. У Bob появился ожидаемый поток
`screen_share` с окном Alice (@fig-screen-bob).

#figure(image("img/workstation-screen-on-bob.png", width: 100%), caption: [Окно терминала Alice в конференции на стороне Bob]) <fig-screen-bob>

=== Проверка срока действия JWT

Проверка токена сама по себе не подтверждает вход в комнату, поэтому
сценарий @lst-rtc-token-validation отдельно обращается к
`/livekit/rtc/validate` и сигнальному WebSocket `/livekit/rtc`.
У действующего JWT ожидался HTTP 200 при валидации; у отсутствующего
и просроченного — HTTP 401 в обеих проверках. Получили 200 / 401 / 401
на валидации и 401 / 401 на WebSocket без переключения протокола
(@fig-rtc-token-validation).

#terminal-shot("img/rtc-token-validation.png", [Коды ответа LiveKit для действующего, отсутствующего и просроченного JWT]) <fig-rtc-token-validation>

#shell-listing("sudo /opt/sa7-jwt/venv/bin/python /tmp/sa7-check-livekit-token.py", [Проверка токенов без вывода ключа и JWT]) <lst-rtc-token-validation>

=== Вход через livekit-cli

Сигнализацию через GW проверили отдельно от браузера с помощью
`lk` 2.20.2. Чтобы не менять состав основной конференции, сценарий
@lst-rtc-cli создаёт комнату `sa7-cli-check` с удалением через 5 секунд
после выхода последнего участника. Ожидалось, что `lk room join` подключит
`cli-check` через `wss://rtc.lab.local/livekit` и завершится с кодом 0.
Участник вошёл через GW:443, код выхода — 0 (@fig-rtc-cli).

#terminal-shot("img/rtc-cli-check.png", [Вход тестового участника через livekit-cli 2.20.2]) <fig-rtc-cli>

#shell-listing("sudo /opt/sa7-jwt/venv/bin/python /tmp/sa7-check-livekit-cli.py", [Создание тестовой комнаты и проверка входа CLI]) <lst-rtc-cli>

== Нативные клиенты XMPP

Чтобы проверить нативный XMPP через внешний порт GW, в Spark открыли
`Advanced`, указали `xmpp-tcp.lab.local:443`, отключили автообнаружение
и включили `Required` и `Direct TLS`. Проверку имени в сертификате
оставили включённой (@fig-spark-connection, @fig-spark-tls).
Alice вошла в Spark, а Bob — в профиль Gajim из листинга @lst-gajim-config.
В диалоге отправили по одному сообщению с каждого клиента. Ожидали,
что оба клиента подключатся через GW и доставят текст в обе стороны.

#figure(image("img/spark-connection-settings.png", width: 100%), caption: [Маршрут подключения Spark через внешний порт 443]) <fig-spark-connection>
#figure(image("img/spark-tls-settings.png", width: 100%), caption: [Обязательный Direct TLS и проверка имени сертификата в Spark]) <fig-spark-tls>

Alice вошла в Spark 3.0.2, Bob — в Gajim 1.9.5. Оба клиента использовали
учётные записи OpenLDAP и подключились к GW по TCP 443. Alice отправила
сообщение из Spark; в Gajim видны полученный текст и ответ Bob
(@fig-spark-chat, @fig-gajim-chat). Ответ дошёл до Spark. Для входа
в XMPP используется разрешённая вариантом альтернатива с паролем каталога.
Для #link("https://xmpp.org/extensions/xep-0493.html")[XEP-0493] клиент должен
иметь механизм SASL `OAUTHBEARER`. Его нет в списке механизмов
установленной библиотеки nbxmpp у Gajim 1.9.5 (@lst-gajim-sasl).
Поэтому браузерная сессия Keycloak используется в Element и LiveKit Meet,
а Spark и Gajim входят в тот же каталог по паролю через проверенный TLS.

#figure(image("img/spark-message-sent.png", width: 100%), caption: [Отправка сообщения из Spark]) <fig-spark-chat>
#figure(image("img/gajim-chat.png", width: 100%), caption: [Сообщение из Spark и ответ в Gajim]) <fig-gajim-chat>
#figure(raw(read("outputs/workstation-gajim-sasl.txt"), lang: "python", block: true), caption: [Механизмы SASL установленной библиотеки Gajim]) <lst-gajim-sasl>

#shell-listing("sudo python3 /tmp/sa7-configure-gajim.py", [Настройка профиля Gajim на WORKSTATION]) <lst-gajim-config>

=== Передача файла по HTTP Upload в XMPP

Для совместимой передачи файлов установили HTTP File Upload 1.5.0
(XEP-0363). Слот выдаёт `httpfileupload.xmpp.lab.local`, файл идёт через
GW:443 и `/httpfileupload/` на Openfire:5280. Лимит — 10 МиБ, запись URL
слотов в журналы прокси отключена. Проверка с WORKSTATION после входа по
Direct TLS дала ожидаемые PUT 201, GET 200 и совпадение байтов
(@lst-xmpp-upload-result).

Затем Bob отправил из Gajim файл `sa7-xmpp-attachment.txt` размером
33 байта (@fig-gajim-http-upload). Ссылка появилась в истории чата Alice
в Spark. Скачивание по ссылке из истории вернуло `200`, SHA-256 исходника
и полученных данных совпали (@lst-xmpp-client-download).

#shell-listing("sudo bash /tmp/sa7-final-install", [Установка и настройка HTTP File Upload на IM]) <lst-install-xmpp-upload>
#shell-listing("sudo python3 /tmp/sa7-final-probe", [Проверка XEP-0363 с рабочей станции]) <lst-check-xmpp-upload>
#config-listing("outputs/workstation-xmpp-upload.txt", "text", [Обнаружение службы, загрузка и скачивание файла по HTTPS]) <lst-xmpp-upload-result>
#figure(image("img/gajim-http-upload.png", width: 100%), caption: [Bob отправил вложение Alice из Gajim]) <fig-gajim-http-upload>
#shell-listing("python3 check-xmpp-client-download.py", [Загрузка файла по ссылке из истории Spark без вывода URL]) <lst-xmpp-client-download-command>
#config-listing("outputs/workstation-xmpp-client-download.txt", "text", [Проверка файла, полученного через чат Spark]) <lst-xmpp-client-download>

== Чат и вложение в Element

Для проверки личного чата Alice и Bob использовали разные профили
Chrome, чтобы отправитель и получатель работали в независимых сессиях.
Alice выбрала `Start chat`, ввела #raw("@bob:matrix.lab.local"), нажала
`Go` и `Continue`, затем отправила сообщение. Bob открыл приглашение,
выбрал `Start chatting` и ответил. В чате ожидались два сообщения
и индикатор шифрования; на стороне Alice видны оба сообщения
и статус шифрования (@fig-matrix-chat).

#figure(image("img/workstation-matrix-chat.png", width: 100%), caption: [Сообщения Alice и Bob в личном чате Element]) <fig-matrix-chat>

=== Передача файла в Element

В том же чате Alice отправила `sa7-xmpp.txt` через `Attachment` и
`Upload`, а Bob выбрал `Download`. У файла на 57 байт после передачи
должна остаться прежняя SHA-256: по одному размеру нельзя проверить
содержимое. На WORKSTATION выполнили команду:

```bash
sha256sum /home/labadmin/Downloads/sa7-xmpp.txt \
  /home/labadmin/sa7-files/source/sa7-xmpp.txt
```

Chrome показал завершённую загрузку (@fig-matrix-file), обе суммы
совпали (@lst-matrix-file).

#figure(image("img/workstation-matrix-file.png", width: 100%), caption: [Вложение Alice скачано в браузерном профиле Bob]) <fig-matrix-file>
#figure(raw(read("outputs/matrix-file.sha256").replace("  /home/", "\n  /home/"), block: true, lang: "text"), caption: [SHA-256 скачанного и исходного файлов]) <lst-matrix-file>

== Наблюдение HTTP, TLS и медиатрафика

Для сравнения HTTP и TLS запустили один маршрут в двух режимах
(@lst-same-route-command). При неизменных имени, порте, URI и сервере
разницу в захвате можно отнести к TLS. Временный nginx на GW слушал
`127.0.0.1:18443`. В обоих запусках сохранены имя
`matrix-control.lab.local`, путь `/_matrix/client/versions` и сервер
`10.70.20.20:8088`. Первый запуск принимал HTTP, второй — TLS 1.3.
В обоих случаях использовались один интерфейс `lo` и один фильтр;
в каждой трассе показаны первые десять кадров. Для HTTPS `curl`
проверял отдельный сертификат через `--cacert`. Ожидались два ответа
HTTP 200 с одинаковым JSON; URI должен был остаться виден только без TLS.

Оба ответа — HTTP 200 и побайтово одинаковый JSON. В открытом захвате
`tshark` декодировал `GET /_matrix/client/versions` и ответ JSON.
После включения TLS этот же фильтр HTTP не нашёл ни одного запроса,
зато в захвате есть `Client Hello`, `Server Hello` и `Application Data`.
Подтверждена конфиденциальность пути и ответа на входном участке
контрольного маршрута. После опыта порт 18443 больше не слушал.

В рабочей схеме участок GW → IM:8088 передаёт HTTP внутри отдельного
сегмента. Доступ от WORKSTATION идёт по HTTPS через GW:443.

#let trace(file) = {
  let rows = read(file).split("\n").filter(line => not line.starts-with("Running as") and not line.starts-with("/tmp/"))
  raw(rows.join("\n").replace(", Application Data, Application Data", ",\n   Application Data, Application Data"), lang: "text", block: true)
}

#shell-listing("sudo bash /tmp/sa7-check-same-route-tls.sh", [Два последовательных захвата на одном маршруте]) <lst-same-route-command>

#block(breakable: false)[
  #figure(trace("outputs/gw-same-route-tls.txt"), caption: [Десять кадров HTTP и десять кадров TLS 1.3 на том же маршруте]) <lst-same-route-result>
]
#terminal-shot("img/gw-same-route-tls.png", [GW: видимость URI до и после TLS и совпадение SHA-256 тел ответа]) <fig-same-route>

=== Проверка медиатранспорта

Во время конференции проверили и маршрут медиа, и шифрование.
UDP в захвате показывает путь до RTC; для подтверждения шифрования
нужна статистика WebRTC. Команды в @lst-media-command должны были
показать 10 UDP-пакетов между клиентом и RTC, `dtlsState=connected`
и название шифра SRTP.

На `ens3` рабочей станции получили 10 пакетов по фильтру
`host 192.168.15.243 and udp portrange 50000-60000` (@lst-rtc-udp).
В статистике Bob зафиксировали `dtlsState=connected`,
`SRTP_AES128_CM_HMAC_SHA1_80`; выбранный адрес SFU `192.168.15.243:51200/UDP`,
RTT в этом замере — 2 мс (@lst-media-stats). Это разовая величина,
без усреднения по звонку.

#figure(raw(read("outputs/workstation-rtc-udp.txt").split("\n").slice(1).join("\n").replace("\t", "  "), lang: "text", block: true), caption: [Медиасегмент: номер кадра, два адреса, два UDP-порта и длина кадра в байтах]) <lst-rtc-udp>

#figure(raw(
  "sudo tshark -Q -i ens3 \\\n"
  + "  -f 'host 192.168.15.243 and udp portrange 50000-60000' \\\n"
  + "  -a duration:4 -c 10 -T fields -e frame.number -e ip.src \\\n"
  + "  -e ip.dst -e udp.srcport -e udp.dstport -e frame.len\n\n"
  + "// Bob, Chrome DevTools evaluation on the Meet page:\n"
  + "const stats = await window.__lk_room.engine.pcManager.publisher._pc.getStats();\n"
  + "const transport = [...stats.values()].find(x => x.type === 'transport');\n"
  + "const pair = stats.get(transport.selectedCandidatePairId);\n"
  + "const remote = stats.get(pair.remoteCandidateId);\n"
  + "console.log({dtlsState: transport.dtlsState, tlsVersion: transport.tlsVersion,\n"
  + "  dtlsCipher: transport.dtlsCipher, srtpCipher: transport.srtpCipher,\n"
  + "  protocol: remote.protocol, remoteAddress: remote.address,\n"
  + "  remotePort: remote.port, rttSeconds: pair.currentRoundTripTime});",
  block: true, lang: "text",
), caption: [Команда захвата UDP и запрос статистики WebRTC у Bob]) <lst-media-command>

#figure(raw(
  read("outputs/workstation-rtc-transport.json").replace(", ", ",\n"),
  lang: "json", block: true,
), caption: [Фактические параметры DTLS, SRTP и выбранного UDP-кандидата]) <lst-media-stats>

= Дополнительные эксперименты

== Повторная проверка внешней доступности

С WORKSTATION выполнили совместное TCP/UDP-сканирование трёх адресов
(@lst-surface-command). На GW открылись TCP 80 и 443, прямые TCP-порты
Openfire, Synapse, Keycloak, LiveKit и JWT получили `filtered`
(@lst-surface-result). Результат UDP `open|filtered` означает отсутствие
ответа, а не подтверждённый открытый порт. Три пробных порта RTC
50000, 55000 и 60000 ответили `closed`, когда конференция не использовала
их. Наличие рабочего медиапорта подтверждено отдельным опытом с вызовом.

#shell-listing("sudo bash /tmp/sa7-check-stand-surface.sh", [Проверка TCP- и UDP-портов с WORKSTATION]) <lst-surface-command>
#config-listing("outputs/workstation-stand-surface.txt", "text", [Результаты Nmap для GW, IM и RTC]) <lst-surface-result>

== Публичный сертификат и маршруты nginx

`openssl s_client` и `curl -v` подтвердили цепочку до `SA7 Lab CA` и
наличие `matrix.lab.local` в SAN (@lst-public-tls). CN сертификата —
`xmpp.lab.local`, имя Matrix проверяется по SAN. Сертификат рассчитан на
один год. В контрольном опыте сервер на `127.0.0.1:19443` дважды запустили
с одним именем, сначала с доверенным сертификатом, затем с другим
самоподписанным сертификатом. Хранилище клиента не меняли. Первый запрос
вернул HTTP 200, второй завершился до HTTP: ошибка `curl` 60 и код
проверки 18. Сертификат рабочего входа на GW не заменяли.

Панель Openfire оставили на `127.0.0.1:9090`, а через шлюз опубликовали
BOSH и Direct TLS. На IM настроили JSON-ответ Matrix discovery, на GW —
редирект на `https://rtc.lab.local/livekit/jwt/login`. Контрольные запросы
подтвердили маршруты: внешний URL панели вернул 404, BOSH и Direct TLS
вернули параметры XMPP-потока, Matrix discovery и редирект RTC вернули
заданные адреса (@fig-proxy-trust).

#shell-listing(
  "sudo bash /tmp/sa7-check-public-tls.sh\nbash /tmp/sa7-check-proxy-routes.sh\nbash /tmp/sa7-check-tls-trust-control.sh",
  [Проверки сертификата, маршрутов и подмены сертификата в контрольном опыте],
) <lst-proxy-audit>
#config-listing(
  "outputs/workstation-public-tls.txt", "text",
  [Сертификат и ответ Matrix discovery: строки измерения],
  keep: line => line.starts-with(regex("subject=|issuer=|notBefore=|notAfter=|X509v3 Subject|    DNS:|Verify return code:|\\* SSL connection|\\*  subjectAltName:|> GET|HTTP 200; TLS verify:")),
) <lst-public-tls>
#figure(image("img/workstation-proxy-trust.png", width: 100%), caption: [Проверка итоговых маршрутов nginx и отказ для недоверенного сертификата]) <fig-proxy-trust>

== Сигнализация при недоступном медиаканале

Для временного ограничения создали отдельную таблицу `sa7_media_audit`
на RTC с автоматическим удалением. Правило отбрасывало только UDP
50000–60000 от WORKSTATION. TCP 7881 оставался закрытым, TURN не
настраивали. Успешный Upgrade на сигнальном маршруте подтвердил HTTP 101
(@lst-token-audit). При повторном входе в `sa7-demo` ICE оставался в
`checking`, выбранной пары не было; счётчик правила вырос до 927 пакетов.
После удаления правила новый вход дал `connected` для ICE и DTLS,
пару UDP и два воспроизводимых видеоэлемента. Разовые RTT до и после —
9 и 32 мс соответственно (@lst-media-outage).

#shell-listing("bash SA/lab7/tools/check-media-outage.sh", [Отключение UDP и повторные входы с проверкой ICE]) <lst-media-outage-command>
#config-listing("outputs/workstation-media-outage.txt", "text", [Состояние WebRTC и счётчик правила до, во время и после ограничения]) <lst-media-outage>

== Поля JWT и границы доступа

В контрольном токене проверили `exp`, `nbf`, `sub`, совпадение `iss` с
идентификатором ключа и права. Интервал `exp − nbf` — 120 секунд.
Токен разрешает вход в `sa7-demo` и подписку, но не публикацию аудио,
видео и данных. Сервер отклонил неверную подпись, отсутствие `roomJoin`,
отсутствующий и просроченный JWT. Для отдельной временной комнаты
проверили метод `ListParticipants`: право администратора нужной
комнаты дало HTTP 200, то же право для другой комнаты — HTTP 401.
Эти два запроса проверяют область действия комнатного права API.

#shell-listing("sudo /opt/sa7-jwt/venv/bin/python /tmp/sa7-check-livekit-token.py", [Проверка полей, прав и HTTP Upgrade без вывода токена]) <lst-token-audit-command>
#config-listing("outputs/rtc-token-audit.txt", "text", [Поля проверочного JWT и результаты запросов]) <lst-token-audit>

== Завершение сессии Keycloak

В авторизованном профиле запросили JWT на 120 секунд, проверили его,
а затем выполнили POST на `/livekit/jwt/logout`. Сервис дальше вернул
HTTP 401 для сессии, но ранее выданный JWT ещё проходил локальную
валидацию LiveKit. Через 42 секунды после `exp` LiveKit вернул 200,
через 88 — 401 (@lst-logout-audit). Это соответствует минутному
допуску времени в #link("https://github.com/livekit/protocol/blob/46332a036e25/auth/verifier.go")[проверке LiveKit].
Срок по `exp` и отзыв OIDC-сессии следует считать отдельно; короткий
TTL и удаление участников по back-channel и webhook ограничивают
окно риска. Ответ `validate` не доказывает, что отозванная сессия
может удержаться в комнате. В отдельной проверке Alice уже находилась
в комнате: после logout Meet вернулся к `/call`, сессия вернула 401,
а журнал back-channel подтвердил одно успешное удаление из одного
запрошенного (@lst-logout-connected).

#shell-listing("bash SA/lab7/tools/check-livekit-logout.sh", [Получение JWT, logout и проверка его срока без вывода токена]) <lst-logout-audit-command>
#config-listing("outputs/workstation-livekit-logout.txt", "text", [Статусы сессии и проверки JWT до и после logout]) <lst-logout-audit>
#config-listing("outputs/workstation-livekit-logout-connected.txt", "text", [Завершение активного участия в LiveKit после logout]) <lst-logout-connected>

== Нагрузка на SFU

Три 15-секундных прогона `lk` 2.20.2 использовали временный LiveKit
1.13.11 на loopback, один поток VP8 `low` без simulcast и 1, 3 или 5
подписчиков. В каждом прогоне сняли восемь замеров CPU, RSS и трафика
`lo`. Для RTT и jitter приведены интервалы гистограмм RTCP.
Измерения относятся к локальному SFU без nginx.

#block(breakable: false)[
#figure(
  table(
    columns: (1.45fr, 1fr, 1fr, 1fr),
    table.header([*Показатель*], [*2 участника*], [*4 участника*], [*6 участников*]),
    [CPU SFU, % одного vCPU], [2,50 (0,99–4,00)], [3,00 (1,99–7,00)], [5,99 (4,00–6,99)],
    [RSS SFU, МиБ], [58,23 (58,18–58,27)], [63,01 (62,88–63,10)], [68,71 (68,57–68,74)],
    [TX `lo`, Мбит/с], [0,49 (0,28–0,75)], [0,97 (0,32–1,50)], [1,45 (0,39–2,24)],
    [Битрейт подписчиков, кбит/с суммарно], [174,6], [533,2], [882,5],
    [Потери пакетов], [0 (0%)], [0 (0%)], [0 (0%)],
    [RTT, мс: медианный интервал и диапазон], [(0; 50\]], [(0; 50\]], [(0; 50\]],
    [Jitter, мс: медианный интервал; диапазон], [(1; 10\]; (1; 10\]], [(1; 10\]; (0; 10\]], [(1; 10\]; (0; 10\]],
  ),
  caption: [Нагрузка локального SFU: медианы и диапазоны],
) <tab-load-audit>
]

При росте с одного до пяти подписчиков суммарный битрейт вырос с 174,6 до
882,5 кбит/с, а медиана CPU процесса — с 2,50 до 5,99% одного vCPU.
Во всех трёх запусках измеряли рассылку одного видеопотока.

#shell-listing("sudo python3 /tmp/sa7-check-livekit-load.py", [Три запуска livekit-cli с фиксированным профилем]) <lst-load-audit-command>
#config-listing(
  "outputs/rtc-load-audit.txt", "text",
  [Условия запусков и итоговые строки замеров для 2, 4 и 6 участников],
  keep: line => line.starts-with(regex("livekit-server version|[246] participants:|│ Total  |SFU |Loopback TX:|RTCP ")),
) <lst-load-audit>

== Проверка ограничений адреса возврата OIDC

В контрольном запросе с незарегистрированным адресом `https://matrix.lab.local/not-a-callback`
Keycloak вернул HTTP 400 и записал `LOGIN_ERROR` с причиной
`invalid_redirect_uri` (@lst-keycloak-callback-error). Адрес запроса
не совпадал с зарегистрированным callback клиента `synapse`. В
контрольном повторе подставили зарегистрированный путь
`/_synapse/client/oidc/callback`: сервер вернул HTTP 200 и показал форму
входа. Расширять допустимый шаблон адреса возврата не потребовалось.

#shell-listing("sudo bash /tmp/sa7-check-identity-boundaries.sh", [Проверка зарегистрированного и неверного OIDC callback]) <lst-oidc-audit-command>
#config-listing("outputs/im-oidc-callback-error.txt", "text", [Событие LOGIN_ERROR в журнале контейнера Keycloak на IM]) <lst-keycloak-callback-error>

== Корреляция журналов

После отдельного входа Alice открыла комнату `sa7-audit-log-chain`.
В журнале Keycloak и на GW совпал `request_id` запроса входа; событие
`oidc_login` и строку callback связали по другому `request_id` и по
следующей секунде. Запрос `/livekit/jwt/connection-details` на GW,
выдача JWT и webhook `participant_joined` совпали по идентификатору
выдачи. Таким образом, разные HTTP-запросы имеют свои идентификаторы,
а webhook несёт исходный `correlation_id`. `timedatectl` и `chronyc`
подтвердили синхронизацию четырёх ВМ.

В Keycloak исключили URL из формата access log: в проверенной записи
остались время, метод, статус и `request_id`. GW использует `$uri`
без строки запроса. Для проверки брали только события этого контура,
служебные идентификаторы и учебную учётную запись; JWT, пароли и
параметры callback в листинг не включены (@lst-log-correlation).

Для текущих журналов GW nginx, IM nginx, Keycloak, Synapse, JWT и LiveKit
проверили до 500 последних непустых записей на источник. Сценарий считал
строки с типовыми признаками паролей, токенов, параметров OIDC callback
и адресов почты без вывода текста. Во всех шести журналах счётчики равны
нулю (@lst-log-field-result). Учебные псевдонимы и сетевые адреса
в журнале используются для диагностики.

#config-listing(
  "outputs/stand-log-correlation.txt",
  "text",
  [Связь журналов Keycloak, nginx, выдачи JWT и подключения LiveKit; состояние часов],
  keep: line => not line.contains("270f6d90b685bfef312b3974f4bb1017"),
) <lst-log-correlation>
#shell-listing(
  "sudo tail -n 500 /var/log/nginx/sa7-access.log | python3 check-log-fields.py\n"
  + "sudo docker logs --tail 500 sa7-keycloak 2>&1 | python3 check-log-fields.py\n"
  + "sudo journalctl --no-pager -u synapse -n 500 -o cat | python3 check-log-fields.py\n"
  + "sudo journalctl --no-pager -u sa7-jwt -n 500 -o cat | python3 check-log-fields.py\n"
  + "sudo journalctl --no-pager -u livekit -n 500 -o cat | python3 check-log-fields.py",
  [Команды для журналов nginx на GW и IM, Keycloak и Synapse на IM, JWT и LiveKit на RTC],
) <lst-log-field-command>
#config-listing("outputs/stand-log-field-audit.txt", "text", [Счётчики по шести журналам]) <lst-log-field-result>

#pagebreak(weak: true)
= Конфигурации

Пароли, токены и закрытые ключи заменены в листингах пометками.
Например, файл `/etc/sa7/keycloak.env` на IM доступен только владельцу
с правами `0600`; в отчёте приведена его версия без секретов.

== nginx на GW и IM

На GW конфигурация `stream` разделяет HTTPS и XMPP по SNI и ALPN.
`Host` сохраняет имя виртуального хоста, `X-Forwarded-Proto` передаёт
схему HTTPS, а `X-Request-ID` связывает записи прокси и приложений.
`Upgrade` и `Connection` пропускают переключение на WebSocket;
`proxy_read_timeout 3600s` задаёт предел простоя между чтениями от
сервера. На IM входящие запросы разнесены по виртуальным хостам
на общем порту 8088.

#config-listing("configs/gw-nginx-stream.conf", "nginx", [Разделение HTTPS и XMPP с проверкой TLS до Openfire]) <lst-nginx-mux>
#config-listing("configs/gw-nginx-common.conf", "nginx", [Общие директивы nginx на GW]) <lst-gw-common>
#config-listing("configs/gw-nginx-http.conf", "nginx", [Внешние виртуальные хосты и маршруты nginx на GW]) <lst-gw-http>
#config-listing("configs/im-nginx.conf", "nginx", [Виртуальные хосты и внутренние маршруты nginx на IM]) <lst-im-http>

== Openfire, Synapse и Element

Домен XMPP задаётся в свойствах Openfire, соединение с базой и
провайдером LDAP — в XML. Synapse слушает `127.0.0.1:8008`; в
`homeserver.yaml` выбран OIDC-провайдер Keycloak и отключён вход по
локальному паролю. Element использует `https://matrix.lab.local`.
Параметры журналирования Synapse и файл Element взяты из сценариев,
которые запускаются командами из листинга @lst-synapse-setup.

#config-listing("configs/openfire.xml", "xml", [Файл параметров Openfire с заменителями секретов]) <lst-openfire-config>
#config-listing("configs/openfire-properties.txt", "text", [Параметры Openfire из базы приложения]) <lst-openfire-properties>
#config-listing("configs/openfire-jvm.conf", "bash", [Параметры Java для Openfire]) <lst-openfire-jvm>
#config-listing("configs/synapse-homeserver.yaml", "yaml", [Конфигурация Synapse, PostgreSQL и Keycloak]) <lst-synapse-config>
#config-listing("configs/synapse.service", "ini", [Запуск Synapse через systemd]) <lst-synapse-service>
#config-listing("configs/synapse-log.yaml", "yaml", [Настройка журналирования Synapse]) <lst-synapse-log>
#config-listing("configs/element-config.json", "json", [Настройка Element Web]) <lst-element-config>

== Keycloak

Переменные контейнера связывают Keycloak с PostgreSQL на IM и задают
адрес `https://sso.lab.local`. Параметры `realm lab` включают LDAP в
режиме `READ_ONLY` и два клиента OIDC с отдельными адресами возврата.
JSON содержит открытые параметры из конфигурации стенда. Команды
запуска сценариев приведены в журнале (@lst-keycloak-setup).

#config-listing("configs/keycloak.env", "bash", [Публичные параметры контейнера Keycloak]) <lst-keycloak-runtime>
#config-listing("configs/keycloak-public.json", "json", [Параметры realm, LDAP и двух OIDC-клиентов]) <lst-keycloak-config>

== LiveKit, Meet и сервис выдачи JWT

LiveKit принимает медиа на UDP 50000–60000 и создаёт комнаты только
по запросу авторизованного сервиса. Сервис берёт имя участника из OIDC
и выдаёт JWT на 120 секунд для одной комнаты. Файлы `.service`
определяют, от каких системных пользователей запускаются компоненты.
Файл `livekit.service` приведён по сценарию @lst-livekit-setup.

#config-listing("configs/livekit-public.yaml", "yaml", [Параметры LiveKit Server]) <lst-livekit-config>
#config-listing("configs/livekit.service", "ini", [Запуск LiveKit Server через systemd]) <lst-livekit-service>
#config-listing("configs/sa7-meet.service", "ini", [Служба веб-клиента Meet]) <lst-meet-service>
#config-listing("configs/sa7-jwt.service", "ini", [Запуск сервиса OIDC и выдачи JWT]) <lst-jwt-service>
#config-listing("commands/jwt-app.py", "python", [Код сервиса авторизации и выдачи JWT]) <lst-jwt-app>

== Правила доступа

На GW открыты TCP 80 и 443, на RTC — UDP 50000–60000. Входящий SSH
разрешён только с `192.168.15.128`. Файл каждого узла загружает свою
таблицу `inet sa7`; остальные таблицы, включая Docker, сохраняются.

#config-listing("configs/gw-nftables.conf", "text", [Итоговые правила nftables GW]) <lst-gw-firewall>
#config-listing("configs/im-nftables.conf", "text", [Итоговые правила nftables IM]) <lst-im-firewall>
#config-listing("configs/rtc-nftables.conf", "text", [Итоговые правила nftables RTC]) <lst-rtc-firewall>

= Результаты проверок

#show figure.where(kind: table): set figure.caption(position: top)
#show figure.where(kind: table): set block(breakable: true)
#show table.cell: set par(justify: false, first-line-indent: 0pt)
#show table.cell: set text(size: 12pt)
#set table(
  align: left + top,
  inset: (x: 5pt, y: 5pt),
  stroke: (_, row) => (bottom: if row == 0 { 0.6pt } else { 0.3pt + gray }),
)

== Соответствие варианту 1

#figure(
  table(
    columns: (1.05fr, 1.65fr, auto),
    table.header([*Требование*], [*Фактический результат*], [*Подтверждение*]),
    [Openfire, Spark и Gajim], [Вход по паролю OpenLDAP и чат в обе стороны через Direct TLS.], [Рис.~@fig-spark-chat, @fig-gajim-chat],
    [Synapse, PostgreSQL 16, Element], [API на `127.0.0.1:8008`; чат и файл работают, SHA-256 совпала.], [Рис.~@fig-synapse, @fig-matrix-chat; лист.~@lst-matrix-file],
    [LiveKit, три участника, экран, data-канал], [Трое в `sa7-demo`; Bob получил окно Alice и сообщение `sa7-proof`.], [Рис.~@fig-meet-three, @fig-screen-bob, @fig-data-channel],
    [OpenLDAP, Keycloak и единый вход], [Три записи из LDAP; Meet → Element без повторного пароля. Для XMPP выбран допуск LDAP из-за отсутствия `OAUTHBEARER` в клиенте.], [Рис.~@fig-keycloak, @fig-matrix-alice; лист.~@lst-gajim-sasl],
    [nginx, TLS и редирект], [Виртуальные хосты опубликованы через GW:443; GW:80 возвращает 308, а прямой TCP 5222 фильтруется.], [Лист.~@lst-gw-http, @lst-external-ports-result],
    [Перехват до и после TLS], [По 10 кадров на одном маршруте: URI виден только по HTTP, ответы совпали.], [Лист.~@lst-same-route-result],
    [Отказ во входе LiveKit без JWT и по истечении срока], [Оба запроса на сигнальное соединение получили HTTP 401.], [Рис.~@fig-rtc-token-validation],
  ),
  caption: [Требования варианта и результаты демонстрации],
) <tab-variant>

== Положительные и отрицательные сценарии

#figure(
  table(
    columns: (1.45fr, 1.05fr, 1.2fr, auto),
    table.header([*Сценарий*], [*Ожидалось*], [*Получено*], [*Подтверждение*]),
    [OpenLDAP: запрос Root DSE], [Доступна база поиска], [`dc=lab,dc=local`], [Рис.~@fig-ldap-boundaries],
    [OpenLDAP: поиск по LDAPS], [Три пользователя], [Alice, Bob, Charlie; код 0], [Рис.~@fig-ldap-users],
    [Вход с отсутствующей учётной записью LDAP], [Отказ во входе], [LDAP 49], [Рис.~@fig-ldap-boundaries],
    [PostgreSQL: базы приложений], [Три раздельные базы в UTF8], [Три базы с разными владельцами], [Рис.~@fig-postgres],
    [PostgreSQL: `listen_addresses`], [Слушает только на loopback], [`localhost`], [Рис.~@fig-postgres],
    [PostgreSQL: доступ с рабочей станции], [TCP 5432 недоступен], [`filtered`], [Лист.~@lst-external-ports-result],
    [Keycloak: синхронизация LDAP], [Три пользователя без ошибок], [Три записи, `failed: 0`], [Рис.~@fig-keycloak],
    [Keycloak: запрос с точным OIDC callback], [Форма входа], [HTTP 200], [Рис.~@fig-identity-checks],
    [Неверный адрес возврата в Keycloak], [Отказ до входа], [HTTP 400], [Рис.~@fig-identity-checks],
    [Synapse: вход Alice через SSO], [Учётная запись Alice без повторного пароля], [Профиль Alice в Element], [Рис.~@fig-matrix-alice],
    [Synapse: чат и вложение], [Два сообщения, файл без изменений], [Оба сообщения доставлены, SHA-256 совпала], [Рис.~@fig-matrix-chat; лист.~@lst-matrix-file],
    [Вход в Synapse по паролю без OIDC], [Отказ во входе], [HTTP 400], [Рис.~@fig-identity-checks],
    [Openfire: подключение Spark и Gajim], [Обе сессии на GW:443], [Два установленных TCP-соединения], [Лист.~@lst-native-connections],
    [Openfire: двусторонний чат], [Доставка в обе стороны], [По одному сообщению доставлено каждому клиенту], [Рис.~@fig-spark-chat, @fig-gajim-chat],
    [Openfire: HTTP Upload], [Вложение Gajim доступно получателю Spark], [GET 200, 33 байта, SHA-256 совпала], [Рис.~@fig-gajim-http-upload, лист.~@lst-xmpp-client-download],
    [Прямое подключение к XMPP на TCP 5222], [Нет соединения], [`filtered`], [Лист.~@lst-external-ports-result],
    [nginx: HTTP на GW], [Перенаправление на HTTPS], [308, `https://matrix.lab.local/`], [Лист.~@lst-external-ports-result],
    [nginx: запрос Matrix по HTTPS], [Успех с проверкой доверия], [HTTP 200, `TLS verify: 0`], [Лист.~@lst-external-ports-result],
    [nginx: встроенная выдача токена Meet], [Доступ отклонён], [HTTP 403], [Лист.~@lst-meet-token-boundary],
    [Подключение к внутренним портам IM и RTC, включая TCP 7881], [Порты недоступны с WORKSTATION], [`filtered`], [Лист.~@lst-external-ports-result],
    [LiveKit: вход и медиапоток], [Три участника, экран виден у Bob], [Три участника, захват одного окна получен], [Рис.~@fig-meet-three, @fig-screen-bob],
    [LiveKit: канал данных], [Bob получает сообщение Alice], [Тема `sa7-proof`, отправитель `alice`], [Рис.~@fig-data-channel],
    [JWT: выдача токена для Meet], [Вход после Keycloak], [Alice вошла в `sa7-demo`], [Рис.~@fig-meet-three],
    [JWT: проверка действующего токена], [LiveKit принимает токен], [HTTP 200], [Рис.~@fig-rtc-token-validation],
    [JWT: токен без сессии], [Отказ в выдаче], [HTTP 401], [Лист.~@lst-meet-token-boundary],
    [Запрос LiveKit без JWT или с просроченным JWT], [Отказ при проверке токена и входе], [HTTP 401 в обоих случаях], [Рис.~@fig-rtc-token-validation],
  ),
  caption: [Проверки компонентов с рабочей станции],
) <tab-results>

#block(breakable: false)[
  #config-listing("outputs/workstation-native-connections.txt", "text", [TCP-соединения Gajim и Spark с GW:443]) <lst-native-connections>
]
#config-listing("outputs/workstation-rtc-negative.txt", "text", [Проверки доступа к Meet и сервисам выдачи токена]) <lst-meet-token-boundary>

== Сравнение XMPP и Matrix

Память служб измерена одновременно на IM через `systemctl show`.
`free -m` показал 5925 МиБ всего и 1725 МиБ занятых на узле; значения
для служб не включают общие PostgreSQL, Keycloak и nginx
(@fig-im-messenger-memory).

#figure(
  table(
    columns: (2fr, 1fr, 1fr),
    align: (left, right, right),
    table.header([*Критерий*], [*Openfire*], [*Synapse*]),
    [Установка серверного ПО на IM, с], [46], [78],
    [Шаги развёртывания контура], [4], [5],
    [Память службы, МиБ], [340], [94],
    [Строки настройки], [75], [52],
    [Проверенные клиенты], [2], [1],
    [Повторные вводы пароля после Meet], [1], [0],
    [Доставленные сообщения], [2 из 2], [2 из 2],
  ),
  caption: [Сравнение Openfire и Synapse на узле IM],
) <tab-messengers>

#terminal-shot("img/im-messenger-memory.png", [Память служб Openfire и Synapse и общий расход IM]) <fig-im-messenger-memory>

Для Openfire считали строки XML, свойств и настроек JVM; для Synapse —
`homeserver.yaml`. В обоих случаях учтены пустые строки и комментарии.
Время установки посчитали между `Starting` и `Finished` соответствующего
сценария по журналу systemd на одной ВМ IM (@lst-install-times).
В 46 и 78 секунд входит только успешный этап установки серверного ПО
при уже подготовленной ВМ. Загрузку исходного образа, настройку, исправления
после установки и запуск клиентских программ измерение не охватывает.

Шагом в сравнении считали отдельное действие с проверяемым результатом.
Для XMPP их четыре: установка Openfire, настройка сервера с LDAP,
публикация через nginx, подключение Spark и Gajim. Для Matrix их пять:
установка Synapse, регистрация клиента в Keycloak, настройка Synapse с
OIDC, публикация Element и API, вход в Element. Общую подготовку ВМ,
PostgreSQL, OpenLDAP и Keycloak в оба счётчика не включали.

#shell-listing(
  "sudo journalctl -o short-iso -u sa7-install-openfire -u sa7-install-synapse --grep='Starting|Finished|Failed to start' --no-pager",
  [Замер времени установки по журналу systemd на IM],
) <lst-install-times-command>
#config-listing("outputs/im-messenger-install-times.txt", "text", [Начало и конец запусков установочных сценариев]) <lst-install-times>

Из клиентов проверили Spark и Gajim для Openfire и Element Web для Synapse.
В Element контрольная сумма SHA-256 скачанного файла совпала с исходной
(листинг @lst-matrix-file). RTT измерялся в общем контуре LiveKit
(@lst-media-stats).

Для браузерных пользователей этого стенда, которым нужны вход после Meet
без второго пароля и передача вложений, подходит Matrix: проверенный
сценарий дал 0 повторных вводов пароля и 1 успешную передачу из 1.
Openfire подходит для обмена между установленными Spark и Gajim:
оба текстовых сообщения доставлены, а файл от Gajim получен через ссылку
в Spark. Для входа используется пароль каталога.

= Заключение

В Element Alice и Bob обменялись сообщениями, а скачанный файл на 57 байт
совпал с исходным по SHA-256. Alice перешла из Meet в Element без повторного
ввода пароля. Spark и Gajim вошли в Openfire с учётными записями OpenLDAP
и обменялись сообщениями через Direct TLS.
Файл от Bob в Gajim дошёл до Alice в Spark через HTTP Upload.

Стенд рассчитан на один внутренний сегмент клиентов и локальный УЦ.
RTC проверен в комнате с тремя браузерными профилями на одной ВМ:
для камеры и микрофона использовались тестовые источники, окно
терминала передавалось с рабочего стола. Медиа идёт напрямую по
UDP 50000–60000, сигнализация — через GW.
На внутренних участках GW → IM и GW → RTC часть прикладного трафика
передаётся по HTTP; защищённость этих участков зависит от изоляции сети.
При назначенных 6 ГиБ на IM и 4 ГиБ на RTC проверен основной сценарий.
Серия из шести участников измеряет локальную рассылку одного потока SFU.
Параллельная работа шести браузеров через внешний шлюз не измерялась.

= Источники

+ RFC 6120. #link("https://www.rfc-editor.org/rfc/rfc6120")[XMPP: Core].
+ Matrix Specification. #link("https://spec.matrix.org/latest/client-server-api/")[Client-Server API].
+ OpenID Foundation. #link("https://openid.net/specs/openid-connect-core-1_0.html")[OpenID Connect Core 1.0].
+ Keycloak. #link("https://www.keycloak.org/docs/latest/server_admin/")[Server Administration Guide].
+ LiveKit. #link("https://docs.livekit.io/frontends/reference/tokens-grants/")[Access tokens and grants].
+ RFC 8825. #link("https://www.rfc-editor.org/rfc/rfc8825")[Overview: Real-Time Protocols for Browser-Based Applications].
+ XMPP Standards Foundation. #link("https://xmpp.org/extensions/xep-0363.html")[XEP-0363: HTTP File Upload].
+ Ignite Realtime. #link("https://www.igniterealtime.org/projects/openfire/plugin-archive.jsp?plugin=httpfileupload")[Openfire HTTP File Upload Plugin].

= Материалы стенда

Сценарии установки, настройки и проверок хранятся в каталогах
`SA/lab7/commands/` и `SA/lab7/tools/`. Расширенные журналы и исходные
результаты измерений находятся в `SA/lab7/outputs/`.
#link("https://github.com/HotHeadd/pnet-labs")[Репозиторий стенда], ветка `sa-7`.

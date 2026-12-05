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
#set par(leading: 0.6em, spacing: 0.8em)
#set figure(gap: 0.4em)

#let terminal-shot(path, caption) = figure(image(path, width: 82%), caption: caption)

#set raw(theme: none)
#show raw.where(block: true): set text(size: 10pt)
#show raw.where(block: true): set par(leading: 0.45em)
#show figure.where(kind: raw): set figure.caption(position: top)
#show figure.where(kind: raw): set block(above: 1em, below: 1em)

#let config-listing(path, lang, caption) = figure(
  {
    show raw.line: line => {
      // Wrap only in the PDF, preferring spaces when a line is too wide.
      if line.text.clusters().len() <= 73 {
        line.body
      } else {
        line.text.matches(regex(".{1,72}(?: |$)|.{1,73}"))
          .map(part => text(part.text)).join(linebreak() + h(1em))
      }
    }
    raw(read(path), lang: lang, block: true)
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

Вариант 1: Openfire и Synapse с единым входом. Развернуть отдельные сервисы
XMPP и Matrix, OpenLDAP, Keycloak, PostgreSQL, LiveKit и клиент LiveKit Meet.
Проверить сообщения и файлы, конференцию трёх участников, демонстрацию экрана,
data-канал, единый вход, TLS и отказы доступа. Сопоставить XMPP и Matrix.

= Ход работы

Сценарии, запускаемые на ВМ из `/tmp/sa7-*`, находятся в `SA/lab7/commands/`.
Перед запуском `tools/run.py --file` передаёт файл на нужную ВМ и
проверяет его SHA-256. В листингах ниже команды с путём `/tmp/sa7-*`
показаны для запуска уже переданного файла на указанной ВМ.

== Схема и параметры стенда

Для четырёх ВМ создали три сегмента (листинг @lst-topology-config).
По схеме клиент должен обращаться к GW за HTTPS, а за медиа напрямую к RTC.
Так прикладные порты серверов остаются во внутренних сетях.
Схема @fig-topology показывает итоговые связи: внешняя сеть `192.168.15.0/24`,
DMZ между GW и RTC `10.70.10.0/24` и сеть между GW и IM `10.70.20.0/24`.
Адреса интерфейсов сверили при запуске ВМ (рисунки @fig-gw-platform,
@fig-im-platform, @fig-rtc-platform, @fig-ws-platform).

#figure(image("img/topology.svg", width: 100%), caption: [Сегменты и назначение узлов СА7]) <fig-topology>

Узлам выделено: GW 2 ГиБ, IM 6 ГиБ, RTC 4 ГиБ, WORKSTATION 3 ГиБ.

#config-listing("tools/create-topology.py", "python", [Создание узлов и сетей СА7]) <lst-topology-config>

== Подготовка виртуальных машин

Для всех узлов выбран официальный cloud-образ Ubuntu Server 24.04 LTS.
Контрольная сумма образа совпала с записью в `SHA256SUMS`:
#raw("04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94").
До установки приложений проверили базовую загрузку, адреса и SSH, чтобы
отделить ошибки образа от ошибок служб:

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
Закрытый ключ оставили на PNET-хосте. В сертификате ожидалось одно
расширение `basicConstraints` со значением `CA:TRUE`, однако первый выпуск
содержал два (рисунок @fig-ca-before). Итоговая конфигурация выпуска
приведена в листинге @lst-ca-config.

#figure(raw(read("configs/ca-openssl.cnf"), lang: "ini", block: true), caption: [Параметры сертификата локального УЦ]) <lst-ca-config>

=== Проверка доверия в APT

Чтобы восстановить доступ APT к репозиторию, сначала проверили загрузку
системного списка УЦ. OpenSSL принимал сертификат, а GnuTLS возвращал
`-430` при загрузке PEM. Из-за повторного `basicConstraints` APT получал
ошибку `Duplicate extension in X.509 certificate` (@fig-ca-before).

#figure(image("img/ca-duplicate-extension.png", width: 100%), caption: [Повтор basicConstraints и отказ загрузки сертификатов в APT]) <fig-ca-before>

Сертификат перевыпустили с прежним ключом по сценарию @lst-ca-repair.
После замены в нём должно было остаться одно `basicConstraints`, а APT
должен был получить `InRelease` по HTTPS. Сертификаты GW и IM прошли
проверку подписи; APT загрузил `InRelease` с включённой проверкой
сертификата (рисунок @fig-ca-after).

#figure(image("img/ca-fixed.png", width: 100%), caption: [Один basicConstraints и успешная загрузка через APT]) <fig-ca-after>

#config-listing("tools/repair-ca.py", "python", [Диагностика, перевыпуск и проверка сертификата УЦ]) <lst-ca-repair>

== Каталог пользователей

Для XMPP и Keycloak настроили общий OpenLDAP на IM по сценарию
@lst-directory-config. Учётки Alice, Bob и Charlie находятся в `ou=people`
и входят в `employees`; служебная учётка `reader` нужна приложениям для
чтения каталога. Для базы `dc=lab,dc=local` предусмотрели LDAP только на
loopback и LDAPS на TCP 636 с сертификатом IM. Проверка на IM подтвердила
адреса сокетов и пути TLS-файлов (рисунок @fig-ldap-settings).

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

Для Keycloak, Openfire и Synapse создали отдельные базы PostgreSQL
(листинг @lst-postgres-config). У каждого приложения своя роль-владелец,
а подключение к БД нужно только на IM. После настройки запрос должен
был показать три базы в UTF8 с локалью C, три разных владельца и
`listen_addresses=localhost`. Имена, кодировка и адрес совпали (@fig-postgres).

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

С WORKSTATION проверили, применяются ли правила к реальным подключениям
(команды Nmap и `curl` в листинге @lst-external-ports). Порты 80 и 443
на GW должны были быть открыты, а 5222 на GW и 7881 на RTC — фильтроваться.
От HTTP ожидался редирект 308, от Matrix по HTTPS — ответ 200 с проверкой
сертификата. Nmap и `curl` подтвердили эти результаты
(листинг @lst-external-ports-result).

#config-listing("commands/check-external-ports.sh", "bash", [Проверка TCP-портов и HTTP-редиректа с рабочей станции]) <lst-external-ports>

#figure(
  raw(read("outputs/workstation-external-ports.txt").split("\n")
    .filter(line => not line.starts-with("/tmp/"))
    .join("\n").trim(), block: true, lang: "text"),
  caption: [Доступность TCP-портов, редирект и результат проверки сертификата],
) <lst-external-ports-result>

== Сервер XMPP Openfire

Для Openfire 5.1.2 выбрали LDAP для входа пользователей и PostgreSQL
для хранения состояния XMPP. Клиентский трафик должен идти по TLS:
шлюз соединяется с `xmpp.lab.local` на внутреннем TCP 5223, а панель
управления остаётся на loopback:9090. Настройки внесли сценарием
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

Чтобы удостовериться, что Keycloak возвращает пользователя только
на зарегистрированный адрес, отправили два запроса из листинга
@lst-identity-checks. Для `/_synapse/client/oidc/callback` ожидалась
форма входа с HTTP 200, для `/not-a-callback` — HTTP 400.
Keycloak вернул 200 и 400 соответственно, во втором случае с сообщением
`Invalid parameter: redirect_uri`. Чтобы исключить обход OIDC, Synapse
должен отклонять и `m.login.password`. Явный запрос этого типа вернул
ожидаемый HTTP 400 (@fig-identity-checks).

#figure(image("img/workstation-identity-boundaries.png", width: 100%), caption: [Отказ локального входа Synapse и проверка OIDC callback]) <fig-identity-checks>

#config-listing("commands/check-identity-boundaries.sh", "bash", [Проверка входа в Synapse и адреса возврата Keycloak]) <lst-identity-checks>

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

После закрытия TCP 7881 (@lst-rtc-firewall) текущий сеанс не прервался,
но этого недостаточно для проверки нового подключения. В профиле Charlie
снова открыли `https://rtc.lab.local/livekit/jwt/login`, прошли Keycloak
и нажали `Join Room`. По статистике WebRTC проверили выбранный
ICE-кандидат: ожидались UDP и три воспроизводимых видеопотока.
Charlie подключился к `sa7-demo` по UDP на `192.168.15.243:50246`;
все три потока воспроизводились (@fig-rtc-udp-rejoin,
листинг @lst-rtc-udp-rejoin). Для повторения проверки выбранного
маршрута в DevTools можно выполнить запрос из @lst-rtc-udp-query.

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

Чтобы отдельно проверить захват рабочего стола, в профиле Alice отключили
тестовые устройства Chrome, камеру и микрофон. В Meet выбрали
`Share screen`, затем `Window`, окно терминала и `Share`. В профиле Bob
открыли плитку Alice: в ней должен был воспроизводиться поток
`screen_share` с терминалом. Окно действительно появилось в конференции
на стороне Bob (@fig-screen-bob).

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

#config-listing("commands/check-livekit-token.py", "python", [Проверка токенов без вывода ключа и JWT]) <lst-rtc-token-validation>

=== Вход через livekit-cli

Сигнализацию через GW проверили отдельно от браузера с помощью
`lk` 2.20.2. Чтобы не менять состав основной конференции, сценарий
@lst-rtc-cli создаёт комнату `sa7-cli-check` с удалением через 5 секунд
после выхода последнего участника. Ожидалось, что `lk room join` подключит
`cli-check` через `wss://rtc.lab.local/livekit` и завершится с кодом 0.
Участник вошёл через GW:443, код выхода — 0 (@fig-rtc-cli).

#terminal-shot("img/rtc-cli-check.png", [Вход тестового участника через livekit-cli 2.20.2]) <fig-rtc-cli>

#config-listing("commands/check-livekit-cli.py", "python", [Создание тестовой комнаты и проверка входа CLI]) <lst-rtc-cli>

== Нативные клиенты XMPP

Чтобы проверить нативный XMPP через внешний порт GW, в Spark открыли
`Advanced`, указали `xmpp-tcp.lab.local:443`, отключили автообнаружение
и включили `Required` и `Direct TLS`. Проверку имени в сертификате
оставили включённой (@fig-spark-connection, @fig-spark-tls).
Alice вошла в Spark, а Bob — в профиль Gajim из листинга @lst-gajim-config.
В диалоге отправили по сообщению и проверили `Send a file` в Spark
и способы отправки Gajim. Ожидалось, что оба клиента будут онлайн,
обменяются текстом и при общем способе передачи получат файл на 57 байт.

#figure(image("img/spark-connection-settings.png", width: 100%), caption: [Маршрут подключения Spark через внешний порт 443]) <fig-spark-connection>
#figure(image("img/spark-tls-settings.png", width: 100%), caption: [Обязательный Direct TLS и проверка имени сертификата в Spark]) <fig-spark-tls>

Alice вошла в Spark 3.0.2, Bob — в Gajim 1.9.5. Оба клиента использовали
учётные записи OpenLDAP и подключились к GW по TCP 443. Alice отправила
сообщение из Spark; в Gajim видны полученный текст и ответ Bob
(@fig-gajim-chat). Ответ дошёл до Spark (@fig-xmpp-file-result). Для входа
в XMPP используется разрешённая вариантом альтернатива с паролем каталога.
Для #link("https://xmpp.org/extensions/xep-0493.html")[XEP-0493] клиент должен
иметь механизм SASL `OAUTHBEARER`. Его нет в списке механизмов
установленной библиотеки nbxmpp у Gajim 1.9.5 (@lst-gajim-sasl).
Поэтому браузерная сессия Keycloak используется в Element и LiveKit Meet,
а Spark и Gajim входят в тот же каталог по паролю через проверенный TLS.

#figure(image("img/gajim-chat.png", width: 100%), caption: [Сообщение из Spark и ответ в Gajim]) <fig-gajim-chat>
#figure(raw(read("outputs/workstation-gajim-sasl.txt"), lang: "python", block: true), caption: [Механизмы SASL установленной библиотеки Gajim]) <lst-gajim-sasl>

При отправке `sa7-xmpp.txt` (57 байт) из Spark в Gajim клиент Spark
показал «You were unable to send the file». Журнал Spark
`~/.Spark/logs/errors.log.0` содержит ответ `feature-not-implemented`
от ресурса Gajim в `FileTransferNegotiator.negotiateOutgoingTransfer`.
Передача остановилась на согласовании метода; рабочий чат сохранился
(@fig-xmpp-file-result).

#figure(image("img/workstation-xmpp-file-result.png", width: 100%), caption: [Ответ Bob и ошибка передачи файла в Spark]) <fig-xmpp-file-result>

В обратном направлении Gajim показал недоступными обе команды: `Upload File`
и `Send File Directly`. В этой конфигурации клиент не обнаружил доступный
сервер загрузки и не предложил прямую передачу ресурсу Spark
(@fig-gajim-file-unavailable).

#figure(image("img/workstation-gajim-file-unavailable.png", width: 100%), caption: [Недоступные способы передачи файла из Gajim в Spark]) <fig-gajim-file-unavailable>

#shell-listing("sudo python3 /tmp/sa7-configure-gajim.py", [Настройка профиля Gajim на WORKSTATION]) <lst-gajim-config>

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

Чтобы увидеть, что меняется после TLS, сначала сравнили два участка
рабочей схемы по сценарию @lst-transport-command. Запрос
`GET /_matrix/client/versions` не требовал аутентификации.
На GW команда обращалась к внутреннему HTTP-порту IM
8088; на WORKSTATION — к внешнему HTTPS-порту GW 443. Фильтр включает
локальный порт 45987, чтобы исключить трафик других клиентов. Оба запроса
вернули HTTP 200. На внутреннем участке захват показывает путь запроса и
ответ JSON. На внешнем участке читаются SNI и служебные поля TLS, но путь
запроса и JSON находятся внутри зашифрованных записей.
Съёмка сравнивает два участка действующей схемы. Для эксперимента внешний
порт без TLS не открывался.

#config-listing("commands/check-transport.sh", "bash", [Захват внутреннего HTTP и внешнего TLS]) <lst-transport-command>

#let trace(file) = {
  let rows = read(file).split("\n").filter(line => not line.starts-with("Running as") and not line.starts-with("/tmp/"))
  raw(rows.join("\n").replace(", Application Data, Application Data", ",\n   Application Data, Application Data"), lang: "text", block: true)
}

#figure(trace("outputs/gw-transport-http.txt"), caption: [Внутренний HTTP: GW, интерфейс ens4, отдельный запрос к IM]) <lst-http-trace>
#figure(trace("outputs/workstation-transport-tls.txt"), caption: [Внешний TLS: WORKSTATION, интерфейс ens3, отдельный запрос к GW]) <lst-tls-trace>

Затем повторили сравнение на одном маршруте по сценарию
@lst-same-route-command. При неизменных имени, порте, URI и сервере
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

#config-listing("commands/check-same-route-tls.sh", "bash", [Два последовательных захвата на одном маршруте]) <lst-same-route-command>

#figure(trace("outputs/gw-same-route-tls.txt"), caption: [Десять кадров HTTP и десять кадров TLS 1.3 на том же маршруте]) <lst-same-route-result>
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

#pagebreak(weak: true)
= Результаты проверок

#show figure.where(kind: table): set figure.caption(position: top)
#show figure.where(kind: table): set block(breakable: false)
#show table.cell: set par(justify: false, first-line-indent: 0pt)
#show table.cell: set text(size: 12pt)
#set table(
  align: left + top,
  inset: (x: 5pt, y: 5pt),
  stroke: (_, row) => (bottom: if row == 0 { 0.6pt } else { 0.3pt + gray }),
)

OpenLDAP вернул базу `dc=lab,dc=local` и записи Alice, Bob и Charlie.
Все трое появились в Keycloak; с зарегистрированным адресом возврата
открылась форма входа (HTTP 200; рисунки @fig-ldap-users,
@fig-ldap-boundaries, @fig-keycloak и @fig-identity-checks).

В Spark и Gajim вошли по паролю OpenLDAP и обменялись сообщениями
через TLS на порту 443 (рисунки @fig-gajim-chat и @fig-xmpp-file-result).
В Element Alice и Bob переписывались в зашифрованном чате, а SHA-256
скачанного файла совпала с исходной. Alice открыла Element из той же
сессии Keycloak, что и Meet, без повторного ввода пароля
(рисунки @fig-matrix-chat и @fig-matrix-alice, листинг @lst-matrix-file).

В комнате LiveKit подключились трое. Bob получил окно терминала Alice
и сообщение по каналу данных. После закрытия TCP 7881 Charlie
подключился заново по UDP; отдельная проверка `lk room join` завершилась
с кодом 0 (рисунки @fig-screen-bob, @fig-data-channel, @fig-rtc-udp-rejoin
и @fig-rtc-cli). Запрос с действующим JWT вернул HTTP 200
(рисунок @fig-rtc-token-validation).

На шлюзе HTTP вернул редирект 308, а HTTPS — 200 с проверкой
сертификата. В контрольном опыте оба ответа совпали, но после
включения TLS путь запроса исчез из открытого захвата
(листинги @lst-external-ports-result и @lst-same-route-result).

#figure(
  table(
    columns: (1.45fr, 1.05fr, 1.2fr, auto),
    table.header([*Сценарий*], [*Ожидалось*], [*Получено*], [*Подтверждение*]),
    [Вход с отсутствующей учётной записью LDAP], [Отказ во входе], [LDAP 49], [Рис.~@fig-ldap-boundaries],
    [Неверный адрес возврата в Keycloak], [Отказ до входа], [HTTP 400], [Рис.~@fig-identity-checks],
    [Вход в Synapse по паролю без OIDC], [Отказ во входе], [HTTP 400], [Рис.~@fig-identity-checks],
    [Прямое подключение к XMPP на TCP 5222], [Нет соединения], [`filtered`], [Лист.~@lst-external-ports-result],
    [Подключение к внутренним портам IM и RTC, включая TCP 7881], [Порты недоступны с WORKSTATION], [`filtered`], [Лист.~@lst-external-ports-result],
    [Запрос LiveKit без JWT или с просроченным JWT], [Отказ при проверке токена и входе], [HTTP 401 в обоих случаях], [Рис.~@fig-rtc-token-validation],
  ),
  caption: [Проверки отказа в доступе],
) <tab-results>

#pagebreak(weak: true)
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
    [Память службы, МиБ], [340], [94],
    [Строки настройки], [70], [52],
    [Проверенные клиенты], [2], [1],
    [Повторные вводы пароля после Meet], [1], [0],
    [Доставленные сообщения], [2 из 2], [2 из 2],
    [Успешные передачи файла (57 байт)], [0 из 2], [1 из 1],
  ),
  caption: [Сравнение Openfire и Synapse на узле IM],
) <tab-messengers>

#terminal-shot("img/im-messenger-memory.png", [Память служб Openfire и Synapse и общий расход IM]) <fig-im-messenger-memory>

Для Openfire считали строки XML, свойств и настроек JVM; для Synapse —
`homeserver.yaml`. В обоих случаях учтены пустые строки и комментарии.
Из клиентов проверили Spark и Gajim для Openfire и Element Web для Synapse.
При передаче файла Spark получил отказ, а в Gajim отправка была недоступна
(рисунки @fig-xmpp-file-result и @fig-gajim-file-unavailable). В Element
контрольная сумма SHA-256 скачанного файла совпала с исходной
(листинг @lst-matrix-file).
Время чистой установки сопоставить нельзя: установка
Synapse включала исправление окружения, а имеющийся таймер Openfire
относится к повторному запуску установки. RTT относится к общему LiveKit,
поэтому не используется как оценка задержки одного из мессенджеров.

= Заключение

В Element Alice и Bob обменялись сообщениями, а скачанный файл на 57 байт
совпал с исходным по SHA-256. Alice перешла из Meet в Element без повторного
ввода пароля. В Openfire оба текстовых сообщения между Spark и Gajim дошли,
но файл не удалось передать ни в одном направлении. Для входа в эти
XMPP-клиенты по-прежнему нужен пароль OpenLDAP.

Стенд рассчитан на один внутренний сегмент клиентов и локальный УЦ.
RTC проверен в комнате с тремя браузерными профилями на одной ВМ:
камера и микрофон имитировались, окно терминала передавалось с рабочего
стола. Клиентам нужен доступ к UDP 50000–60000: TURN не настроен,
а TCP 7881 закрыт. Работу через интернет и при отказе узлов не проверяли.

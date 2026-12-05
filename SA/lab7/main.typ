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

== Каталог пользователей

Для XMPP и Keycloak настроили общий OpenLDAP на IM по сценарию
@lst-directory-config. Учётки Alice, Bob и Charlie находятся в `ou=people`
и входят в `employees`; служебная учётка `reader` нужна приложениям для
чтения каталога. Для базы `dc=lab,dc=local` предусмотрели LDAP только на
loopback и LDAPS на TCP 636 с сертификатом IM. Проверка на IM подтвердила
адреса сокетов и пути TLS-файлов (рисунок @fig-ldap-settings).

#figure(image("img/im-ldap-settings.png", width: 100%), caption: [Параметры TLS OpenLDAP и слушающие адреса]) <fig-ldap-settings>

=== Поиск пользователей по LDAPS

Чтение каталога проверили по LDAPS, чтобы передавать учётные данные
только после проверки сертификата. Заключительная команда листинга
@lst-directory-config должна была найти три записи из `ou=people`;
в ответе получили три пары uid/mail и `result: 0 Success` (@fig-ldap-users).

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

== Ограничение сетевого доступа

Клиентам нужен доступ к GW и медиапортам RTC. Поэтому на трёх серверах
задали `DROP` для входящих и транзитных пакетов, а SSH разрешили только
с `192.168.15.128`. У клиента должны были остаться TCP 80 и 443 на GW
и UDP 50000–60000 на RTC. Прикладные порты IM и RTC доступны только со
шлюза; TCP 7881 закрыт для клиентской сети.

Файлы правил приведены в листингах @lst-gw-firewall, @lst-im-firewall
и @lst-rtc-firewall. Загруженные правила на всех трёх ВМ подтвердили
заданную политику (@fig-gw-fw, @fig-im-fw, @fig-rtc-fw).

#terminal-shot("img/gw-firewall.png", [Правила доступа на GW]) <fig-gw-fw>
#terminal-shot("img/im-firewall.png", [Доступ к приложениям IM только со шлюза]) <fig-im-fw>
#terminal-shot("img/rtc-firewall-final.png", [Итоговые правила RTC: UDP для медиатрафика, TCP к приложениям только от GW]) <fig-rtc-fw>

=== Проверка внешних портов

С WORKSTATION проверили, применяются ли правила к реальным подключениям
(команды Nmap и `curl` в листинге @lst-external-ports). Порты 80 и 443
на GW должны были быть открыты, а 5222 на GW и 7881 на RTC — фильтроваться.
От HTTP ожидался редирект 308, от Matrix по HTTPS — ответ 200 с проверкой
сертификата. Nmap и `curl` подтвердили эти результаты
(листинг @lst-external-ports-result).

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
управления остаётся на loopback:9090. Настройки внесли в XML
и свойства Openfire (@lst-openfire-config, @lst-openfire-properties);
параметры Java вынесены в @lst-openfire-jvm. На IM подтвердились домен,
LDAP-провайдер, обязательный TLS и слушающие порты (@fig-openfire-settings).

#figure(image("img/im-openfire-settings.png", width: 100%), caption: [LDAP-провайдер, домен и обязательный TLS в Openfire]) <fig-openfire-settings>
#figure(raw(read("configs/openfire-jvm.conf"), lang: "bash", block: true), caption: [Параметры Java для Openfire]) <lst-openfire-jvm>

== Федерация пользователей в Keycloak

В Keycloak 26.8.2 подключили OpenLDAP в режиме `READ_ONLY`, чтобы
каталог оставался источником учётных записей. Для Synapse и Meet
завели два confidential-клиента с разными адресами возврата
(@lst-keycloak-runtime, @lst-keycloak-config). В `realm lab` ожидались
три пользователя из `ou=people,dc=lab,dc=local` и оба клиента с выключенным
password grant. Проверка подтвердила параметры и синхронизацию Alice,
Bob и Charlie (@fig-keycloak). Access token действует 300 секунд.
Настройка LDAP-федерации соответствует #link("https://www.keycloak.org/docs/26.8.1/server_admin/")[руководству Keycloak].

#figure(image("img/im-keycloak.png", width: 100%), caption: [Realm lab, LDAP READ_ONLY, пользователи и OIDC-клиенты]) <fig-keycloak>

== Synapse и Element Web

Synapse 1.165.0 привязали к `127.0.0.1:8008`, чтобы клиент не мог обойти
nginx. Element Web 1.12.36 открывает `matrix.lab.local` и использует
сессию Keycloak вместо локального пароля. Настройки Synapse и маршруты
публикации приведены в @lst-synapse-config и @lst-im-http.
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

== Общий внешний TLS-порт

HTTPS и нативный XMPP опубликовали через один внешний порт TCP 443.
По SNI и ALPN nginx должен направлять HTTPS на 8443, а XMPP на 8444
и далее в Openfire с проверкой сертификата IM. Настройки stream,
HTTP и общие директивы приведены в @lst-nginx-mux, @lst-gw-http
и @lst-gw-common. Шлюз загрузил маршруты (@fig-nginx-mux);
через TCP 443 заработали HTTPS и чат Spark/Gajim
(@lst-external-ports-result, @fig-gajim-chat).

#figure(image("img/gw-nginx-mux.png", width: 100%), caption: [Маршрутизация TLS по SNI и ALPN на GW]) <fig-nginx-mux>

== Видеосвязь LiveKit

LiveKit Server 1.13.11 настроили на `192.168.15.243` (`ens4`), чтобы
клиент передавал UDP напрямую. С параметром `auto_create=false`
комнату создаёт авторизованный сервис выдачи JWT. Настройки SFU
и файлы служб приведены в @lst-livekit-config, @lst-jwt-service
и @lst-meet-service. После запуска ожидались три активные службы,
UDP 50000–60000 и предел шесть участников. На RTC все три службы
запустились с этими параметрами (@fig-livekit-settings).

#figure(image("img/rtc-livekit-settings.png", width: 100%), caption: [Параметры SFU и службы LiveKit, JWT и Meet]) <fig-livekit-settings>
#figure(raw(read("configs/sa7-jwt.service"), lang: "ini", block: true), caption: [Запуск сервиса OIDC и выдачи JWT]) <lst-jwt-service>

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
все три потока воспроизводились (@fig-rtc-udp-rejoin).

#figure(image("img/workstation-rtc-udp-rejoin.png", width: 100%), caption: [Новый вход Charlie в комнату при закрытом TCP 7881]) <fig-rtc-udp-rejoin>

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

=== Вход через livekit-cli

Сигнализацию через GW проверили отдельно от браузера с помощью
`lk` 2.20.2. Чтобы не менять состав основной конференции, сценарий
@lst-rtc-cli создаёт комнату `sa7-cli-check` с удалением через 5 секунд
после выхода последнего участника. Ожидалось, что `lk room join` подключит
`cli-check` через `wss://rtc.lab.local/livekit` и завершится с кодом 0.
Участник вошёл через GW:443, код выхода — 0 (@fig-rtc-cli).

#terminal-shot("img/rtc-cli-check.png", [Вход тестового участника через livekit-cli 2.20.2]) <fig-rtc-cli>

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
= Результаты проверок

#show figure.where(kind: table): set figure.caption(position: top)
#show figure.where(kind: table): set block(breakable: false)
#show table.cell: set par(justify: false, first-line-indent: 0pt)
#show table.cell: set text(size: 12pt)
#set table(
  align: left + top,
  inset: (x: 5pt, y: 4pt),
  fill: (_, row) => if row == 0 { rgb("#f2f2f2") },
  stroke: (_, row) => (bottom: if row == 0 { 0.7pt + gray } else { 0.35pt + luma(200) }),
)
#figure(
  table(
    columns: (1.1fr, 1.7fr, .8fr),
    table.header([*Требование*], [*Результат*], [*Материалы*]),
    [XMPP: Openfire, Spark и Gajim], [Доставка текста в обе стороны; пароль из LDAP. Файл не передан.], [Рис.~@fig-gajim-chat, @fig-gajim-file-unavailable],
    [Matrix: Synapse, PostgreSQL и Element], [Личный чат и файл с совпадающей SHA-256.], [Рис.~@fig-matrix-chat; лист.~@lst-matrix-file],
    [Учётные записи и SSO], [Трое из OpenLDAP в Keycloak. Meet → Element без повторного пароля.], [Рис.~@fig-keycloak, @fig-matrix-alice],
    [LiveKit: трое, захват окна и данные], [Три профиля в комнате; получены окно и сообщение data-канала.], [Рис.~@fig-rtc-udp-rejoin, @fig-screen-bob, @fig-data-channel],
    [GW: HTTPS и фильтрация], [HTTP → HTTPS, 5222 и 7881 недоступны клиенту, медиапоток по UDP.], [Лист.~@lst-external-ports-result, @lst-rtc-udp],
  ),
  caption: [Результаты по обязательным блокам варианта 1],
) <tab-variant>

#[
#show figure.where(kind: table): set block(breakable: true)
#figure(
  table(
    columns: (1.25fr, 1.15fr, 1.3fr, .65fr),
    table.header([*Сценарий*], [*Ожидалось*], [*Получено*], [*Материалы*]),
    [OpenLDAP: поиск по LDAPS], [Три записи], [Alice, Bob, Charlie], [Рис.~@fig-ldap-users],
    [OpenLDAP: Root DSE], [Опубликован контекст], [`dc=lab,dc=local`], [Рис.~@fig-ldap-boundaries],
    [OpenLDAP: неверный bind], [Отказ], [LDAP 49], [Рис.~@fig-ldap-boundaries],
    [Keycloak: синхронизация], [Три записи], [Три записи в realm lab], [Рис.~@fig-keycloak],
    [Keycloak: callback], [Форма входа], [HTTP 200], [Рис.~@fig-identity-checks],
    [Keycloak: неверный callback], [Отказ], [HTTP 400], [Рис.~@fig-identity-checks],
    [Openfire: внешний TLS], [Вход двух клиентов], [Spark и Gajim онлайн], [Рис.~@fig-gajim-chat],
    [Openfire: двусторонний чат], [Два сообщения], [Оба получены], [Рис.~@fig-xmpp-file-result],
    [Openfire: прямой TCP 5222], [Нет соединения], [`filtered`], [Лист.~@lst-external-ports-result],
    [Synapse: вход из Meet], [Без нового пароля], [Alice вошла в Element], [Рис.~@fig-matrix-alice],
    [Synapse: чат и файл], [Ответ и совпадение SHA-256], [Ответ получен, хэши равны], [Лист.~@lst-matrix-file],
    [Synapse: пароль без OIDC], [Отказ], [HTTP 400], [Рис.~@fig-identity-checks],
    [GW: HTTP → HTTPS], [Редирект], [HTTP 308], [Лист.~@lst-external-ports-result],
    [GW: HTTPS Matrix], [HTTP 200, доверенный УЦ], [HTTP 200, TLS verify 0], [Лист.~@lst-external-ports-result],
    [GW: внешний доступ к backend], [IM и RTC отфильтрованы], [`filtered`], [Лист.~@lst-external-ports-result],
    [Контрольный маршрут: HTTP → HTTPS], [Одинаковый ответ; URI скрыт после TLS], [200 / 200; хэши равны; URI виден в 1 / 0 трасс], [Лист.~@lst-same-route-result],
    [RTC: `lk room join`], [Подключение через GW], [Вход и код выхода 0], [Рис.~@fig-rtc-cli],
    [RTC: повторный вход Charlie], [Соединение по UDP], [UDP, три потока], [Рис.~@fig-rtc-udp-rejoin],
    [RTC: экран и канал данных], [Окно и строка у Bob], [Оба получены], [Рис.~@fig-screen-bob, @fig-data-channel],
    [RTC: JWT], [200 с действующим JWT, иначе 401], [Валидация: 200 / 401 / 401; WebSocket: 401 / 401], [Рис.~@fig-rtc-token-validation],
  ),
  caption: [Ожидаемые и фактические результаты проверок],
) <tab-results>
]

== Сравнение XMPP и Matrix

Память служб измерена одновременно на IM через `systemctl show`.
`free -m` показал 5925 МиБ всего и 1725 МиБ занятых на узле; значения
для служб не включают общие PostgreSQL, Keycloak и nginx
(@fig-im-messenger-memory).

#figure(
  table(
    columns: (1.2fr, 1fr, 1fr),
    table.header([*Критерий*], [*Openfire*], [*Synapse*]),
    [Память службы, МиБ], table.cell(align: right)[340], table.cell(align: right)[94],
    [Строки серверной настройки], [70: XML, свойства и JVM], [52: homeserver.yaml],
    [Интерактивные клиенты], [2: Spark, Gajim], [1: Element Web],
    [Ручной повтор пароля после Meet], [1 вход по LDAP], [0 при действующей сессии Keycloak],
    [Сообщения Alice ↔ Bob], [2 из 2 доставлены], [2 из 2 доставлены],
    [Передача файла 57 байт], [0 из 2 направлений; отказ или недоступная отправка], [1 из 1; SHA-256 совпала],
  ),
  caption: [Сравнение Openfire и Synapse на узле IM],
) <tab-messengers>

#terminal-shot("img/im-messenger-memory.png", [Память служб Openfire и Synapse и общий расход IM]) <fig-im-messenger-memory>

В подсчёт строк вошли сохранённые серверные листинги с пустыми строками
и комментариями. Время чистой установки сопоставить нельзя: установка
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

#pagebreak(weak: true)
= Приложение. Конфигурация nginx

В HTTP-блоках `Host` сохраняет имя виртуального хоста, `X-Forwarded-Proto`
передаёт схему HTTPS, `X-Request-ID` связывает записи прокси и приложений.
`Upgrade` и `Connection` пропускают переключение на WebSocket;
`proxy_read_timeout 3600s` задаёт предел простоя между чтениями от backend.
На IM nginx разделяет виртуальные хосты, которые GW передаёт на общий
внутренний порт 8088. Stream-конфигурация приведена в @lst-nginx-mux.

#show raw.where(block: true): set text(size: 9pt)
#figure(raw(read("configs/gw-nginx-stream.conf"), lang: "nginx", block: true), caption: [Разделение HTTPS и XMPP с проверкой TLS backend]) <lst-nginx-mux>
#figure(raw(read("configs/gw-nginx-common.conf"), lang: "nginx", block: true), caption: [Общие директивы nginx на GW]) <lst-gw-common>
#figure(raw(read("configs/gw-nginx-http.conf"), lang: "nginx", block: true), caption: [Внешние виртуальные хосты и маршруты nginx на GW]) <lst-gw-http>
#figure(raw(read("configs/im-nginx.conf"), lang: "nginx", block: true), caption: [Виртуальные хосты и внутренние маршруты nginx на IM]) <lst-im-http>

= Приложение. Сценарии и файлы настройки

В листингах пароль и закрытый ключ не приводятся. Например, на IM
параметры контейнера Keycloak хранятся в `/etc/sa7/keycloak.env` с правами `0600`.

#let config-listing(path, lang, caption) = figure(raw(read(path), lang: lang, block: true), caption: caption)
#config-listing("tools/create-topology.py", "python", [Создание топологии в пустой СА7]) <lst-topology-config>
#config-listing("tools/repair-ca.py", "python", [Диагностика, перевыпуск и проверка сертификата УЦ]) <lst-ca-repair>
#config-listing("commands/configure-directory.py", "python", [Настройка OpenLDAP и проверочный запрос каталога]) <lst-directory-config>
#config-listing("commands/configure-postgres.py", "python", [Отдельные роли и базы PostgreSQL]) <lst-postgres-config>
#config-listing("configs/gw-nftables.conf", "text", [Итоговые правила nftables GW]) <lst-gw-firewall>
#config-listing("configs/im-nftables.conf", "text", [Итоговые правила nftables IM]) <lst-im-firewall>
#config-listing("configs/rtc-nftables.conf", "text", [Итоговые правила nftables RTC]) <lst-rtc-firewall>
#config-listing("configs/openfire.xml", "xml", [Файл параметров Openfire с заменителями секретов]) <lst-openfire-config>
#config-listing("configs/openfire-properties.txt", "text", [Параметры Openfire из базы приложения]) <lst-openfire-properties>
#config-listing("configs/keycloak.env", "bash", [Публичные параметры контейнера Keycloak]) <lst-keycloak-runtime>
#config-listing("configs/keycloak-public.json", "json", [Параметры realm, LDAP и двух OIDC-клиентов]) <lst-keycloak-config>
#config-listing("configs/synapse-homeserver.yaml", "yaml", [Конфигурация Synapse, PostgreSQL и Keycloak]) <lst-synapse-config>
#config-listing("configs/livekit-public.yaml", "yaml", [Параметры LiveKit Server]) <lst-livekit-config>
#config-listing("configs/sa7-meet.service", "ini", [Служба веб-клиента Meet]) <lst-meet-service>
#config-listing("commands/configure-gajim.py", "python", [Профиль Gajim для соединения с GW:443]) <lst-gajim-config>
#config-listing("commands/check-external-ports.sh", "bash", [Проверка выбранных TCP-портов и редиректа с рабочей станции]) <lst-external-ports>
#config-listing("commands/check-identity-boundaries.sh", "bash", [Проверка типа входа Synapse и точного адреса возврата Keycloak]) <lst-identity-checks>
#config-listing("commands/check-livekit-token.py", "python", [Проверка токенов без вывода ключа и JWT]) <lst-rtc-token-validation>
#config-listing("commands/check-livekit-cli.py", "python", [Создание тестовой комнаты и проверка входа CLI]) <lst-rtc-cli>
#config-listing("commands/check-transport.sh", "bash", [Съёмка отдельных потоков внутреннего HTTP и внешнего TLS]) <lst-transport-command>
#config-listing("commands/check-same-route-tls.sh", "bash", [Полный сценарий двух последовательных захватов на одном маршруте]) <lst-same-route-command>

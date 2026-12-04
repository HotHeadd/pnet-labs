#import "@local/mephi-lab:0.1.0": lab-report, device-config, cli-output

#show: lab-report.with(
  lab-number: 7,
  topic: "Инфраструктура корпоративных коммуникаций: системы обмена сообщениями и видеоконференцсвязи",
  discipline: "Системное администрирование",
  student: ("Доценко В. А.", "Дзюба С. Д.", "Мартюшев В. А.", "Горячев М. А."),
  group: "Б23-505",
  teacher: "Басыня Е. А.",
)

= Цель работы

Получить практические навыки развёртывания серверов корпоративных сообщений
и видеоконференцсвязи, публикации через обратный прокси и интеграции с
централизованным каталогом и поставщиком идентификации.

= Задание

Вариант 1: Openfire и Synapse с единым входом. Развернуть независимые XMPP-
и Matrix-сервисы, OpenLDAP, Keycloak, PostgreSQL, LiveKit и клиент LiveKit Meet.
Проверить сообщения и файлы, конференцию трёх участников, демонстрацию экрана,
data-канал, единый вход, TLS и отказы доступа. Сопоставить XMPP и Matrix.

= Ход работы

#let work-step(goal, reason, listing, expected, actual) = block[
  *Цель:* #goal \
  *Обоснование:* #reason \
  *Листинг:* #listing \
  *Ожидаемый результат:* #expected \
  *Фактический результат:* #actual
]

== Схема и параметры стенда

#work-step(
  [Связать GW, IM, RTC и рабочую станцию.],
  [Три сегмента разделяют прикладные порты, сигнализацию и внешние медиапотоки.],
  [Создание узлов, сетей и связей — @lst-topology-config.],
  [Четыре ВМ и три сети; клиент обращается к GW за HTTPS, к RTC за медиа.],
  [Состав узлов и связи показаны на схеме @fig-topology; адреса интерфейсов — @fig-gw-platform, @fig-im-platform, @fig-rtc-platform, @fig-ws-platform.],
)

Предусмотрены внешний сегмент клиентов, DMZ и внутренняя сеть сервисов.
GW публикует сервисы через HTTPS; медиапакеты передаются от клиентов
непосредственно RTC. Управление гостями выполняется с хоста PNETLab по SSH.

Схема выбранного размещения показана на рисунке @fig-topology.

#figure(image("img/topology.svg", width: 100%), caption: [Сегменты и назначение узлов СА7]) <fig-topology>

Узлам выделено: GW 2 ГиБ, IM 6 ГиБ, RTC 4 ГиБ, WORKSTATION 3 ГиБ.

== Подготовка виртуальных машин

#work-step(
  [Проверить загрузку Ubuntu и адреса всех ВМ.],
  [Проверка cloud-init и SSH отделяет проблемы загрузки образа от ошибок приложений.],
  [На каждом госте: `hostname; cloud-init status; ip -br -4 addr; systemctl is-active ssh`.],
  [`status: done`, ожидаемый адрес каждого интерфейса и `active` для SSH.],
  [На четырёх гостях получены заданные адреса и нужные статусы (@fig-gw-platform, @fig-im-platform, @fig-rtc-platform, @fig-ws-platform).],
)

Для всех узлов выбран официальный cloud-образ Ubuntu Server 24.04 LTS.
Его SHA-256 сверена с SHA256SUMS: #raw("04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94").
Отдельные диски и параметры cloud-init не изменяют общие образы других лаб.
Сессия PNETLab 16 содержит GW, IM, RTC и WORKSTATION.

После загрузки на каждом госте проверены имя, завершение cloud-init,
адреса интерфейсов и SSH. Ожидаются status: done, заданные адреса и active.
Фактические результаты показаны на рисунках @fig-gw-platform,
@fig-im-platform, @fig-rtc-platform и @fig-ws-platform.

#figure(image("img/gw-platform.png", width: 100%), caption: [GW: завершение cloud-init, адреса трёх интерфейсов и работа SSH]) <fig-gw-platform>
#figure(image("img/im-platform.png", width: 100%), caption: [IM: внутренняя сеть и отдельный адрес управления]) <fig-im-platform>
#figure(image("img/rtc-platform.png", width: 100%), caption: [RTC: адреса DMZ и внешнего сегмента]) <fig-rtc-platform>
#figure(image("img/workstation-platform.png", width: 100%), caption: [WORKSTATION: адрес внешнего клиента и работа SSH]) <fig-ws-platform>

== Настройка корневого удостоверяющего центра

#work-step(
  [Выпустить локальный УЦ для TLS в лабораторном домене.],
  [УЦ позволяет проверять доверие и имена серверов с сертификатами для `lab.local`.],
  [Полная конфигурация выпуска УЦ — @lst-ca-config.],
  [Самоподписанный сертификат с `CA:TRUE` и одним `basicConstraints`.],
  [Первый сертификат содержал дублированное расширение, перевыпущенный — одно (@fig-ca-before, @fig-ca-after).],
)

Для шлюза и внутренних служб использован локальный УЦ SA7 Lab CA.
Расширения УЦ заданы отдельным файлом на PNET-хосте (листинг @lst-ca-config);
закрытый ключ хранится только на нём.

#figure(raw(read("configs/ca-openssl.cnf"), lang: "ini", block: true), caption: [Параметры сертификата локального УЦ]) <lst-ca-config>

=== Проверка доверия в APT

#work-step(
  [Восстановить проверку сертификатов APT.],
  [GnuTLS отвергал список УЦ из-за дублированного расширения, поэтому требовалось исправить сам сертификат.],
  [Диагностика, перевыпуск и проверка — @lst-ca-repair.],
  [Одно расширение `basicConstraints`; APT получает `InRelease` по HTTPS.],
  [Ошибка исчезла; загрузка завершилась без отключения проверки подписи сертификата (@fig-ca-after).],
)

При проверке хранилища сертификатов обнаружены два расширения
#raw("basicConstraints") в сертификате УЦ. OpenSSL принимал его, а GnuTLS
не загружал весь список доверенных сертификатов. Загрузка через APT
завершалась сообщением #raw("Duplicate extension in X.509 certificate"),
что показано на рисунке @fig-ca-before.

#figure(image("img/ca-duplicate-extension.png", width: 100%), caption: [Повтор basicConstraints и отказ загрузки сертификатов в APT]) <fig-ca-before>

Сертификат УЦ перевыпущен с прежним ключом и одним набором расширений.
Существующие сертификаты GW и IM прошли проверку подписи. На шлюзе
после обновления хранилища APT загрузил InRelease по HTTPS без отключения
проверки сертификата (рисунок @fig-ca-after).

#figure(image("img/ca-fixed.png", width: 100%), caption: [Один basicConstraints и успешная загрузка через APT]) <fig-ca-after>

== Каталог пользователей

#work-step(
  [Настроить OpenLDAP для общего каталога XMPP и Keycloak.],
  [Отдельные ветви пользователей, групп и служебных записей упрощают поиск и ограничивают назначение bind-учётки.],
  [Настройка LDAPS, структуры и тестовых записей — @lst-directory-config.],
  [Ветка `dc=lab,dc=local`; `ldap` на loopback, `ldaps` на 636.],
  [Директивы TLS и сокеты подтверждены на IM (@fig-ldap-settings).],
)

На IM создан каталог #raw("dc=lab,dc=local"). Пользователи Alice, Bob и
Charlie размещены в #raw("ou=people"), группа employees объединяет их
записи. Служебная запись reader предназначена для чтения каталога
приложениями. Для LDAP указан сертификат IM, подписанный локальным УЦ.

Обычный LDAP слушает только loopback, LDAPS принимает соединения на 636.
Пути сертификатов и слушающие адреса показаны на рисунке @fig-ldap-settings.

#figure(image("img/im-ldap-settings.png", width: 100%), caption: [Параметры TLS OpenLDAP и слушающие адреса]) <fig-ldap-settings>

=== Поиск пользователей по LDAPS

#work-step(
  [Проверить чтение каталога и отказ неверного bind.],
  [Шифрование и проверка сертификата обязательны для передачи учётных данных.],
  [Пользовательский поиск — заключительная команда @lst-directory-config; Root DSE и ошибочный bind — @lst-ldap-boundaries.],
  [Три записи, база `dc=lab,dc=local`, код 49 для отсутствующей учётной записи.],
  [Все три результата получены (@fig-ldap-users, @fig-ldap-boundaries).],
)

Проверка чтения каталога по защищённому соединению должна вернуть три
учётные записи из `ou=people`. Поиск с проверкой доверия вернул три пары
uid/mail и `result: 0 Success` (@fig-ldap-users).

#figure(image("img/im-ldap-users.png", width: 100%), caption: [Три пользователя каталога, полученные по LDAPS]) <fig-ldap-users>

Отдельно проверены публикация базы поиска и отказ в аутентификации.
Запрос Root DSE через LDAPS вернул `dc=lab,dc=local`. Bind для
несуществующего тестового пользователя завершился `Invalid credentials (49)`.
Проверка сертификата оставалась обязательной (@fig-ldap-boundaries).

#figure(raw(read("commands/check-ldap-boundaries.sh"), lang: "bash", block: true), caption: [Проверка Root DSE и отказа в LDAP bind]) <lst-ldap-boundaries>
#figure(image("img/im-ldap-boundaries.png", width: 100%), caption: [База поиска каталога и отказ в аутентификации]) <fig-ldap-boundaries>

== Базы данных приложений

#work-step(
  [Подготовить PostgreSQL для Openfire, Synapse и Keycloak.],
  [Отдельный владелец каждой базы ограничивает права приложения; сервер БД нужен только на IM.],
  [Создание и проверка трёх ролей и баз — @lst-postgres-config.],
  [Три базы UTF8, три владельца; `listen_addresses=localhost`.],
  [Имена баз и владельцев, кодировка и адрес совпали (@fig-postgres).],
)

Для Keycloak, Openfire и Synapse созданы отдельные базы и роли-владельцы.
Использованы UTF8 и локаль C. Пароли заданы из закрытого файла параметров
на IM. PostgreSQL принимает соединения только через loopback; базы, владельцы
и слушающий адрес показаны на рисунке @fig-postgres.

#figure(image("img/im-postgres.png", width: 100%), caption: [Базы приложений и доступ PostgreSQL только через localhost]) <fig-postgres>

== Ограничение сетевого доступа

#work-step(
  [Ограничить доступ к сервисам правилами nftables.],
  [Клиентам нужны только шлюз и медиапорты, прямой доступ к прикладным портам оставлен GW.],
  [Полные правила GW, IM и RTC — @lst-gw-firewall, @lst-im-firewall, @lst-rtc-firewall.],
  [Политика DROP, HTTPS на GW, UDP 50000–60000 на RTC; SSH только с PNET-хоста.],
  [Правила загружены на трёх ВМ (@fig-gw-fw, @fig-im-fw, @fig-rtc-fw).],
)

На трёх серверах задана политика DROP для входящих и транзитных пакетов.
SSH разрешён только с адреса PNET-хоста 192.168.15.128. На GW из клиентской
сети открыты 80 и 443; на IM прикладные порты разрешены только со шлюза.
На RTC для клиентов разрешён диапазон UDP 50000–60000. TCP 7881 для
клиентской сети закрыт; доступ к API, сервису токенов и Meet ограничен
адресом GW в DMZ.

Правила серверов показаны на рисунках @fig-gw-fw, @fig-im-fw и @fig-rtc-fw.

#figure(image("img/gw-firewall.png", width: 100%), caption: [Правила доступа на GW]) <fig-gw-fw>
#figure(image("img/im-firewall.png", width: 100%), caption: [Доступ к приложениям IM только со шлюза]) <fig-im-fw>
#figure(image("img/rtc-firewall-final.png", width: 100%), caption: [Итоговые правила RTC: UDP для медиатрафика, TCP к приложениям только от GW]) <fig-rtc-fw>

=== Проверка внешних портов

#work-step(
  [Проверить разрешённые и закрытые соединения с клиентской ВМ.],
  [TCP-подключение снаружи подтверждает фактическую фильтрацию отдельно от содержимого правил.],
  [Полная команда проверки Nmap и curl — @lst-external-ports.],
  [80 и 443 на GW открыты, 5222 и 7881 фильтруются; HTTP 308, HTTPS 200 с проверкой УЦ.],
  [Все перечисленные TCP-статусы и коды ответа получены (@lst-external-ports-result).],
)

С рабочей станции проверены выбранные TCP-порты всех трёх серверов
(@lst-external-ports). Nmap показал `open` для 80 и 443 на GW и
`filtered` для остальных проверенных портов, включая 5222 на GW и 7881
на RTC. HTTP вернул редирект 308 на HTTPS, а Matrix по HTTPS — HTTP 200
с успешной проверкой сертификата.

#figure(raw(read("commands/check-external-ports.sh"), block: true, lang: "bash"), caption: [Проверка выбранных TCP-портов и редиректа с рабочей станции]) <lst-external-ports>
#figure(
  raw(read("outputs/workstation-external-ports.txt").split("\n")
    .filter(line => not line.starts-with("Starting Nmap") and not line.starts-with("/tmp/"))
    .join("\n").trim(), block: true, lang: "text"),
  caption: [Доступность TCP-портов, редирект и результат проверки сертификата],
) <lst-external-ports-result>

== Сервер XMPP Openfire

#work-step(
  [Связать Openfire с LDAP и PostgreSQL и потребовать TLS.],
  [LDAP централизует пароли, PostgreSQL хранит состояние XMPP, а TLS закрывает клиентский обмен.],
  [Файл Openfire и свойства — @lst-openfire-config, @lst-openfire-properties; параметры JVM — @lst-openfire-jvm.],
  [Домен `xmpp.lab.local`, LDAP-провайдер и обязательный TLS; слушает внутренний 5223.],
  [На IM подтверждены домен, LDAP, TLS, порты и рабочая служба (@fig-openfire-settings).],
)

Openfire 5.1.2 использует PostgreSQL и LDAP-провайдер аутентификации.
Домен пользователей — #raw("xmpp.lab.local"). Для клиентского входа
обязателен TLS; LDAP доступен по LDAPS на том же IM. Панель управления
слушает loopback:9090, клиентские службы — внутренний адрес IM.
Применённые параметры и адреса показаны на рисунке @fig-openfire-settings.

#figure(image("img/im-openfire-settings.png", width: 100%), caption: [LDAP-провайдер, домен и обязательный TLS в Openfire]) <fig-openfire-settings>
#figure(raw(read("configs/openfire-jvm.conf"), lang: "bash", block: true), caption: [Параметры Java для Openfire]) <lst-openfire-jvm>

== Федерация пользователей в Keycloak

#work-step(
  [Подключить каталог и OIDC-клиентов в realm `lab`.],
  [READ_ONLY оставляет каталог источником данных, отдельные клиенты разделяют адреса возврата.],
  [Параметры контейнера и конфигурация realm — @lst-keycloak-runtime, @lst-keycloak-config.],
  [Три синхронизированных пользователя, два confidential-клиента, password grant выключен.],
  [Alice, Bob и Charlie синхронизированы; параметры федерации и клиенты видны на IM (@fig-keycloak).],
)

Keycloak 26.8.2 работает с отдельной базой PostgreSQL. В realm lab
добавлен LDAP-провайдер READ_ONLY с базой поиска ou=people,dc=lab,dc=local.
Синхронизация создала Alice, Bob и Charlie. Для Synapse и LiveKit Meet
созданы confidential-клиенты с отдельными callback URL. Password grant
отключён, время жизни access token — 300 секунд.
Параметры федерации и список пользователей показаны на рисунке @fig-keycloak.
Настройка LDAP-федерации соответствует #link("https://www.keycloak.org/docs/26.8.1/server_admin/")[руководству Keycloak].

#figure(image("img/im-keycloak.png", width: 100%), caption: [Realm lab, LDAP READ_ONLY, пользователи и OIDC-клиенты]) <fig-keycloak>

== Synapse и Element Web

#work-step(
  [Поднять Matrix API и веб-клиент с аутентификацией через Keycloak.],
  [Loopback для API не даёт клиенту обойти nginx, а OIDC использует существующую сессию Keycloak.],
  [Полный файл Synapse — @lst-synapse-config; публикация Element и API — @lst-im-http.],
  [Synapse 1.165.0 активен, API слушает `127.0.0.1:8008`; в списке входа есть Keycloak.],
  [Служба активна, адрес и провайдер подтверждены (@fig-synapse).],
)

Synapse 1.165.0 использует PostgreSQL и принимает HTTP только на
127.0.0.1:8008. Внешний доступ проходит через nginx и HTTPS.
Element Web 1.12.36 размещён на IM и подключён к matrix.lab.local.
Для входа настроен Keycloak, локальная проверка пароля отключена.
API входа возвращает провайдер SA7 Keycloak (рисунок @fig-synapse).
OIDC и back-channel logout настроены по #link("https://element-hq.github.io/synapse/v1.163/openid.html")[руководству Synapse].

#figure(image("img/im-synapse.png", width: 100%), caption: [Версия Synapse, loopback HTTP и доступные способы входа]) <fig-synapse>

=== Проверка адреса возврата OIDC

#work-step(
  [Проверить точное совпадение callback и отключение входа по паролю Matrix.],
  [Незарегистрированный путь не должен стать адресом возврата OIDC.],
  [Запросы к обоим API — @lst-identity-checks.],
  [Точный callback вернёт форму (200), неизвестный путь и локальный пароль — отказ (400).],
  [Получено 200 / 400 / 400 (@fig-identity-checks).],
)

При входе через Keycloak адрес возврата должен совпадать с адресом,
зарегистрированным у клиента `synapse`. Запрос с подставленным путём
`/not-a-callback` отклонён: Keycloak вернул HTTP 400 и
`Invalid parameter: redirect_uri`. При замене пути на
`/_synapse/client/oidc/callback` тот же запрос вернул HTTP 200 и форму
входа. Расширять допустимый список до `/*` не потребовалось. Отдельно
проверен локальный вход Synapse: API не предложил `m.login.password`,
а явный запрос этого типа вернул HTTP 400 (@fig-identity-checks).

#figure(raw(read("commands/check-identity-boundaries.sh"), lang: "bash", block: true), caption: [Проверка типа входа Synapse и точного адреса возврата Keycloak]) <lst-identity-checks>
#figure(image("img/workstation-identity-boundaries.png", width: 100%), caption: [Отказ локального входа Synapse и проверка OIDC callback]) <fig-identity-checks>

== Общий внешний TLS-порт

#work-step(
  [Опубликовать HTTPS и нативный XMPP через GW:443.],
  [SNI и ALPN позволяют оставить один внешний TLS-порт и направить потоки в разные обработчики.],
  [Stream-блок — @lst-nginx-mux; HTTP и общие правила — @lst-gw-http, @lst-gw-common.],
  [HTTPS попадёт на 8443, XMPP на 8444; backend Openfire проверяется по TLS.],
  [Маршруты загружены; HTTPS и чаты Spark/Gajim работают через порт 443 (@fig-nginx-mux, @lst-external-ports-result, @fig-gajim-chat).],
)

Внешний nginx принимает TLS на порту 443. Для HTTPS используется
локальный обработчик 8443, для нативного XMPP — 8444. Выбор зависит
от SNI и ALPN; имена xmpp.lab.local и xmpp-tcp.lab.local обслуживают
нативные соединения. Между GW и Openfire также установлен TLS с
проверкой сертификата IM. Первая часть настройки показана на рисунке
@fig-nginx-mux, полный stream-блок приведён в листинге @lst-nginx-mux.

#figure(image("img/gw-nginx-mux.png", width: 100%), caption: [Маршрутизация TLS по SNI и ALPN на GW]) <fig-nginx-mux>
#figure(raw(read("configs/gw-nginx-stream.conf"), lang: "nginx", block: true), caption: [Разделение HTTPS и XMPP с проверкой TLS backend]) <lst-nginx-mux>

== Видеосвязь LiveKit

#work-step(
  [Настроить SFU, токены и веб-клиент Meet.],
  [SFU принимает UDP напрямую, а отключённое автосоздание комнат передаёт контроль сервису выдачи токенов.],
  [Параметры SFU и службы — @lst-livekit-config, @lst-jwt-service, @lst-meet-service.],
  [Три службы активны; `auto_create=false`, UDP 50000–60000, предел шесть участников.],
  [SFU, JWT-сервис и Meet запущены с этими параметрами (@fig-livekit-settings).],
)

LiveKit Server 1.13.11 использует адрес 192.168.15.243 интерфейса ens4
для ICE и диапазон UDP 50000–60000. TCP 7881 указан в конфигурации SFU,
но отфильтрован для клиентов межсетевым экраном. Автоматическое создание
комнат выключено; комнаты создаёт авторизованный сервер выдачи токенов.
В одной комнате разрешено до шести участников. Параметры и работающие
службы показаны на рисунке @fig-livekit-settings.

#figure(image("img/rtc-livekit-settings.png", width: 100%), caption: [Параметры SFU и службы LiveKit, JWT и Meet]) <fig-livekit-settings>
#figure(raw(read("configs/sa7-jwt.service"), lang: "ini", block: true), caption: [Запуск сервиса OIDC и выдачи JWT]) <lst-jwt-service>

=== Вход и три участника

#work-step(
  [Войти в Meet тремя участниками и проверить переход Alice в Element.],
  [Независимые профили разделяют учётки; общий профиль Meet и Element для Alice сохраняет сессию Keycloak.],
  [В каждом профиле открыть `https://rtc.lab.local/livekit/jwt/login` → войти в Keycloak → `Join Room`. В профиле Alice открыть `https://matrix.lab.local/` → `Sign in` → `Continue with SA7 Keycloak` → `Continue`.],
  [Три участника в `sa7-demo`; вход в Element без нового запроса пароля.],
  [Все три участника видны, Element открылся под Alice (@fig-meet-three, @fig-matrix-alice).],
)

Alice выполнила вход в LiveKit Meet через Keycloak. Затем в том же
профиле браузера открыла Element: переход через SSO завершился без
повторного ввода пароля. Учётная запись Matrix создана как
#raw("@alice:matrix.lab.local") (рисунок @fig-matrix-alice).

#figure(image("img/workstation-matrix-alice.png", width: 100%), caption: [Element после входа Alice через действующую сессию Keycloak]) <fig-matrix-alice>

Для Bob и Charlie использованы отдельные профили Chrome и записи
каталога. В комнате sa7-demo присутствуют три участника
(рисунок @fig-meet-three). Для камеры и микрофона использованы
синтетические источники Chrome; захват рабочего стола проверен отдельно.

#figure(image("img/workstation-meet-three.png", width: 100%), caption: [Три участника LiveKit Meet с тестовыми видеопотоками]) <fig-meet-three>

=== Повторный вход при закрытом ICE/TCP

#work-step(
  [Проверить повторное подключение Charlie только по разрешённому медиамаршруту.],
  [Уже подключённый браузер мог бы сохранить прежний поток, поэтому Charlie входит заново.],
  [В профиле Charlie открыть `https://rtc.lab.local/livekit/jwt/login` → пройти Keycloak → `Join Room`. Снять `getStats()` выбранного ICE-соединения и проверить видеоплитки. Правила RTC — @lst-rtc-firewall.],
  [Участник подключится, медиакандидат использует UDP и три потока воспроизводятся.],
  [Charlie вошёл, выбран `192.168.15.243:50246/UDP`, три видеопотока работают (@fig-rtc-udp-rejoin).],
)

После закрытия внешнего TCP 7881 текущий сеанс продолжил работать.
Charlie повторно авторизовался и подключился к `sa7-demo`; в браузере
воспроизводятся три видеопотока, выбран
`192.168.15.243:50246/UDP` (@fig-rtc-udp-rejoin). Повторный вход проверяет,
что ранее установленное соединение не было условием успеха.

#figure(image("img/workstation-rtc-udp-rejoin.png", width: 100%), caption: [Новый вход Charlie в комнату при закрытом TCP 7881]) <fig-rtc-udp-rejoin>

=== Обмен данными

#work-step(
  [Отправить контрольную строку Alice через data-канал.],
  [Тема `sa7-proof` отличает сообщение проверки от сигнализации, а reliable сохраняет гарантию доставки транспорта.],
  [SDK-команды для приёма Bob и отправки Alice — @lst-data-command.],
  [Bob получит строку, тему и идентификатор `alice`.],
  [У Bob получены все три значения (@fig-data-channel).],
)

Alice отправила сообщение через надёжный data-канал с темой sa7-proof.
В браузере Bob получены исходная строка и идентификатор отправителя alice.
На рисунке @fig-data-channel показаны реальные данные обработчика
получения и участники соединения Bob. В фоне передаётся рабочий стол Alice.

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

#work-step(
  [Передать окно терминала из профиля Alice в профиль Bob.],
  [Выбор окна проверяет фактический захват рабочего стола отдельно от синтетической камеры.],
  [Alice: выключить Camera и Microphone → `Share screen` → `Window` → выбрать терминал → `Share`. Bob: открыть плитку экрана Alice.],
  [У Bob появляется воспроизводимый `screen_share` с окном Alice.],
  [В плитке Bob виден терминал Alice (@fig-screen-bob).],
)

На стороне Alice отключены синтетические устройства Chrome, камера
и микрофон выключены. Через системный диалог браузера выбран захват
окна терминала. В профиле Bob получен и воспроизводится screen_share
от alice; кадр терминала виден внутри конференции (рисунок @fig-screen-bob).

#figure(image("img/workstation-screen-on-bob.png", width: 100%), caption: [Bob получает настоящее окно терминала Alice через LiveKit]) <fig-screen-bob>

=== Проверка срока действия JWT

#work-step(
  [Проверить отказы SFU на невалидные токены.],
  [Валидация и сигнальный WebSocket проверяются отдельно, поскольку проверка токена ещё не означает вход в комнату.],
  [Запросы валидации и WebSocket Upgrade — @lst-rtc-token-validation.],
  [Валидация 200 / 401 / 401; обе попытки WebSocket без действующего токена — 401.],
  [Все пять кодов совпали (@fig-rtc-token-validation).],
)

Через внешний HTTPS-интерфейс SFU проверены три обращения к
`/livekit/rtc/validate`. Действующий подписанный JWT дал HTTP 200,
запрос без JWT и запрос с просроченным подписанным JWT дали HTTP 401
(@fig-rtc-token-validation). В обоих отрицательных сценариях также
проверен вход через сигнальный WebSocket `/livekit/rtc`: шлюз вернул
HTTP 401 и протокол не переключился.

#figure(image("img/rtc-token-validation.png", width: 100%), caption: [Коды ответа LiveKit для действующего, отсутствующего и просроченного JWT]) <fig-rtc-token-validation>
#figure(raw(read("commands/check-livekit-token.py"), lang: "python", block: true), caption: [Проверка токенов без вывода ключа и JWT]) <lst-rtc-token-validation>

=== Вход через livekit-cli

#work-step(
  [Проверить сигнальное подключение CLI независимо от браузера.],
  [Отдельная комната позволяет не менять состав основной конференции.],
  [Создание комнаты и подключение `lk room join` — @lst-rtc-cli.],
  [`lk` 2.20.2 войдёт через GW:443 и завершится с 0.],
  [Идентификатор `cli-check` подключился к `sa7-cli-check`; код 0 (@fig-rtc-cli).],
)

На RTC установлен `lk` 2.20.2 из официального архива с проверкой SHA-256.
Создана отдельная комната `sa7-cli-check` с удалением через 5 секунд
после выхода последнего участника. `lk room join` подключил участника
`cli-check` через `wss://rtc.lab.local/livekit` и штатно завершился с
кодом 0 (@fig-rtc-cli). Этот тест проверяет сигнализацию шлюза отдельно
от браузерного входа через Keycloak и передачи медиа.

#figure(image("img/rtc-cli-check.png", width: 100%), caption: [Вход тестового участника через livekit-cli 2.20.2]) <fig-rtc-cli>
#figure(raw(read("commands/check-livekit-cli.py"), lang: "python", block: true), caption: [Создание тестовой комнаты и проверка входа CLI]) <lst-rtc-cli>

== Нативные клиенты XMPP

#work-step(
  [Проверить вход по LDAP, сообщения и передачу файла в Spark и Gajim.],
  [Direct TLS на 443 использует внешний вход GW; Gajim не имеет механизма для XEP-0493.],
  [В Spark: Advanced → `xmpp-tcp.lab.local`, 443, Required, Direct TLS → вход Alice. Gajim: профиль Bob из @lst-gajim-config. Открыть диалог Alice ↔ Bob → отправить по сообщению → `Send a file` в Spark и `Send File` в Gajim.],
  [Оба клиента онлайн, текст в обе стороны; при совместимом способе передастся файл 57 байт.],
  [Текст доставлен. Spark получил `feature-not-implemented`; у Gajim оба способа отправки недоступны (@fig-xmpp-file-result, @fig-gajim-file-unavailable).],
)

Для Spark задан узел xmpp-tcp.lab.local и порт 443. Автоматический поиск
узла отключён; включены Required и Direct TLS. Проверка имени сертификата
сохранена. Параметры показаны на рисунках @fig-spark-connection
и @fig-spark-tls.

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

#work-step(
  [Проверить шифрованный личный чат Alice и Bob.],
  [Разные профили браузера дают две независимые сессии, а приглашение связывает их в одном чате.],
  [Alice: `Start chat` → `@bob:matrix.lab.local` → `Go` → `Continue` → отправить сообщение. Bob: открыть приглашение → `Start chatting` → ответить.],
  [В личном чате два сообщения и индикатор шифрования.],
  [Оба сообщения видны в Element, шифрование включено (@fig-matrix-chat).],
)

В Element Alice открыла личный чат с `@bob:matrix.lab.local`. Bob принял
приглашение, прочитал сообщение и ответил. На стороне Alice виден ответ
Bob и статус шифрования личного чата (@fig-matrix-chat).

#figure(image("img/workstation-matrix-chat.png", width: 100%), caption: [Сообщения Alice и Bob в личном чате Element]) <fig-matrix-chat>

=== Передача файла в Element

#work-step(
  [Сравнить скачанный файл с отправленным.],
  [Совпадающий размер не гарантирует совпадения содержимого, поэтому проверяется SHA-256.],
  [Alice: `Attachment` → `sa7-xmpp.txt` → `Upload`. Bob: `Download`. На WORKSTATION: `sha256sum /home/labadmin/Downloads/sa7-xmpp.txt /home/labadmin/sa7-files/source/sa7-xmpp.txt`.],
  [Файл 57 байт скачан, SHA-256 совпадает.],
  [Chrome показал завершённую загрузку, оба хэша равны (@fig-matrix-file, @lst-matrix-file).],
)

Alice прикрепила файл `sa7-xmpp.txt` размером 57 байт; Bob скачал его
из того же чата (@fig-matrix-file). `sha256sum` вернул одинаковые
хэши исходного и полученного файлов (@lst-matrix-file).

#figure(image("img/workstation-matrix-file.png", width: 100%), caption: [Вложение Alice скачано в браузерном профиле Bob]) <fig-matrix-file>
#figure(raw(read("outputs/matrix-file.sha256").replace("  /home/", "\n  /home/"), block: true, lang: "text"), caption: [SHA-256 скачанного и исходного файлов]) <lst-matrix-file>

== Наблюдение HTTP, TLS и медиатрафика

#work-step(
  [Сравнить один маршрут в режимах HTTP и TLS.],
  [При неизменных порте, URL-пути и backend можно связать различие в трассах с включением TLS.],
  [Контрольный маршрут — @lst-same-route-command; сравнение внутренних и внешних сегментов рабочей схемы — @lst-transport-command.],
  [Оба запроса вернут 200 и одинаковый JSON; URI читается только без TLS, после TLS видны зашифрованные записи.],
  [Одинаковые ответы, один видимый URI в HTTP и ноль в HTTPS, TLS 1.3 (@lst-same-route-result, @fig-same-route).],
)

Один и тот же запрос `GET /_matrix/client/versions` выполнен без
аутентификации. На GW команда обращалась к внутреннему HTTP-порту IM
8088; на WORKSTATION — к внешнему HTTPS-порту GW 443. Фильтр включает
локальный порт 45987, чтобы исключить трафик других клиентов. Оба запроса
вернули HTTP 200. На внутреннем участке захват показывает путь запроса и
ответ JSON. На внешнем участке читаются SNI и служебные поля TLS, но путь
запроса и JSON находятся внутри зашифрованных записей.
Съёмка сравнивает два участка действующей схемы. Для эксперимента внешний
порт без TLS не открывался.

#figure(raw(read("commands/check-transport.sh"), lang: "bash", block: true), caption: [Съёмка отдельных потоков внутреннего HTTP и внешнего TLS]) <lst-transport-command>
#let trace(file) = {
  let rows = read(file).split("\n").filter(line => not line.starts-with("Running as") and not line.starts-with("/tmp/"))
  raw(rows.join("\n").replace(", Application Data, Application Data", ",\n   Application Data, Application Data"), lang: "text", block: true)
}

#figure(trace("outputs/gw-transport-http.txt"), caption: [Внутренний HTTP: GW, интерфейс ens4, отдельный запрос к IM]) <lst-http-trace>
#figure(trace("outputs/workstation-transport-tls.txt"), caption: [Внешний TLS: WORKSTATION, интерфейс ens3, отдельный запрос к GW]) <lst-tls-trace>

В контрольном эксперименте на GW временный nginx слушал только
`127.0.0.1:18443`. В обоих запусках сохранены имя
`matrix-control.lab.local`, путь `/_matrix/client/versions` и сервер
`10.70.20.20:8088`. Первый запуск принимал HTTP, второй — TLS 1.3.
В обоих случаях использовались один интерфейс `lo` и один фильтр;
в каждой трассе показаны первые десять кадров. Для HTTPS `curl`
проверял отдельный сертификат, переданный через `--cacert`.

Оба ответа — HTTP 200 и побайтово одинаковый JSON. В открытом захвате
`tshark` декодировал `GET /_matrix/client/versions` и ответ JSON.
После включения TLS этот же фильтр HTTP не нашёл ни одного запроса,
зато в захвате есть `Client Hello`, `Server Hello` и `Application Data`.
Подтверждена конфиденциальность пути и ответа на входном участке
контрольного маршрута. После опыта порт 18443 больше не слушал.

#figure(raw(read("commands/check-same-route-tls.sh"), lang: "bash", block: true), caption: [Полный сценарий двух последовательных захватов на одном маршруте]) <lst-same-route-command>
#figure(trace("outputs/gw-same-route-tls.txt"), caption: [Десять кадров HTTP и десять кадров TLS 1.3 на том же маршруте]) <lst-same-route-result>
#figure(image("img/gw-same-route-tls.png", width: 100%), caption: [GW: видимость URI до и после TLS и совпадение SHA-256 тел ответа]) <fig-same-route>

=== Проверка медиатранспорта

#work-step(
  [Проверить путь медиа и его шифрование.],
  [Наличие UDP не доказывает шифрование; отдельно нужны параметры DTLS и SRTP из WebRTC.],
  [Захват и получение `getStats()` — @lst-media-command.],
  [Десять пакетов клиент ↔ RTC, выбран UDP, `dtlsState=connected` и назван шифр SRTP.],
  [Выполнены все условия, разовый RTT 2 мс (@lst-rtc-udp, @lst-media-stats).],
)

Во время трёхсторонней конференции на `ens3` рабочей станции получено
10 пакетов по фильтру `host 192.168.15.243 and udp portrange 50000-60000`.
UDP в захвате подтверждает путь до RTC. Использование шифрования
подтверждено отдельно статистикой WebRTC профиля Bob: `dtlsState=connected`,
`SRTP_AES128_CM_HMAC_SHA1_80`; выбранный адрес SFU `192.168.15.243:51200/UDP`,
RTT в этом замере — 2 мс. Это разовая величина, без усреднения по звонку.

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

= Результаты проверок

#figure(
  table(
    columns: (1fr, 1.65fr, 1fr),
    table.header([Требование варианта 1], [Результат], [Подтверждение]),
    [XMPP: Openfire, Spark и Gajim], [Доставка текста в обе стороны; пароль из LDAP. Файл не передан.], [@fig-gajim-chat, @fig-gajim-file-unavailable],
    [Matrix: Synapse, PostgreSQL и Element], [Личный чат и файл с совпадающей SHA-256.], [@fig-matrix-chat, @lst-matrix-file],
    [Учётные записи и SSO], [Трое из OpenLDAP в Keycloak. Meet → Element без повторного пароля.], [@fig-keycloak, @fig-matrix-alice],
    [LiveKit: трое, захват окна и данные], [Три профиля в комнате; получены окно и сообщение data-канала.], [@fig-rtc-udp-rejoin, @fig-screen-bob, @fig-data-channel],
    [GW: HTTPS и фильтрация], [HTTP → HTTPS, 5222 и 7881 недоступны клиенту, медиапоток по UDP.], [@lst-external-ports-result, @lst-rtc-udp],
  ),
  caption: [Результаты по обязательным блокам варианта 1],
) <tab-variant>

#figure(
  table(
    columns: (1.2fr, 1fr, 1.2fr, .8fr),
    table.header([Сценарий], [Ожидалось], [Получено], [Подтверждение]),
    [OpenLDAP: поиск по LDAPS], [Три записи], [Alice, Bob, Charlie], [@fig-ldap-users],
    [OpenLDAP: Root DSE], [Опубликован контекст], [`dc=lab,dc=local`], [@fig-ldap-boundaries],
    [OpenLDAP: неверный bind], [Отказ], [LDAP 49], [@fig-ldap-boundaries],
    [Keycloak: синхронизация], [Три записи], [Три записи в realm lab], [@fig-keycloak],
    [Keycloak: callback], [Форма входа], [HTTP 200], [@fig-identity-checks],
    [Keycloak: неверный callback], [Отказ], [HTTP 400], [@fig-identity-checks],
    [Openfire: внешний TLS], [Вход двух клиентов], [Spark и Gajim онлайн], [@fig-gajim-chat],
    [Openfire: двусторонний чат], [Два сообщения], [Оба получены], [@fig-xmpp-file-result],
    [Openfire: прямой TCP 5222], [Нет соединения], [filtered], [@lst-external-ports-result],
    [Synapse: вход из Meet], [Без нового пароля], [Alice вошла в Element], [@fig-matrix-alice],
    [Synapse: чат и файл], [Ответ и совпадение SHA-256], [Ответ получен, хэши равны], [@lst-matrix-file],
    [Synapse: пароль без OIDC], [Отказ], [HTTP 400], [@fig-identity-checks],
    [GW: HTTP → HTTPS], [Редирект], [HTTP 308], [@lst-external-ports-result],
    [GW: HTTPS Matrix], [HTTP 200, доверенный УЦ], [HTTP 200, TLS verify 0], [@lst-external-ports-result],
    [GW: внешний доступ к backend], [Прикладные порты IM и RTC отфильтрованы], [filtered], [@lst-external-ports-result],
    [Контрольный маршрут: HTTP → HTTPS], [Одинаковый ответ; URI скрыт после TLS], [200 / 200; SHA-256 совпала; видимый URI 1 / 0], [@lst-same-route-result],
    [RTC: `lk room join`], [Подключение через GW], [Вход и выход 0], [@fig-rtc-cli],
    [RTC: повторный вход Charlie], [Соединение по UDP], [Три потока], [@fig-rtc-udp-rejoin],
    [RTC: экран и data-канал], [Окно и строка у Bob], [Получены оба], [@fig-screen-bob, @fig-data-channel],
    [RTC: JWT], [200 с валидным, 401 без JWT и по истечении], [Валидация: 200 / 401 / 401; WebSocket: 401 / 401], [@fig-rtc-token-validation],
  ),
  caption: [Ожидаемые и фактические результаты проверок],
) <tab-results>

== Сравнение XMPP и Matrix

Память служб измерена одновременно на IM через `systemctl show`.
`free -m` показал 5925 МиБ всего и 1725 МиБ занятых на узле; значения
для служб не включают общие PostgreSQL, Keycloak и nginx
(@fig-im-messenger-memory).

#figure(image("img/im-messenger-memory.png", width: 100%), caption: [Память служб Openfire и Synapse и общий расход IM]) <fig-im-messenger-memory>

#pagebreak(weak: true)
#figure(
  table(
    columns: (1.2fr, 1fr, 1fr),
    table.header([Критерий], [Openfire], [Synapse]),
    [Память службы, МиБ], [340], [94],
    [Строки серверной настройки], [70: XML, свойства и JVM], [52: homeserver.yaml],
    [Интерактивные клиенты], [2: Spark, Gajim], [1: Element Web],
    [Ручной повтор пароля после Meet], [1 вход по LDAP], [0 при действующей сессии Keycloak],
    [Сообщения Alice ↔ Bob], [2 из 2 доставлены], [2 из 2 доставлены],
    [Передача файла 57 байт], [0 из 2 направлений; отказ или недоступная отправка], [1 из 1; SHA-256 совпала],
  ),
  caption: [Сравнение двух контуров на одном узле IM],
) <tab-messengers>

В подсчёт строк вошли сохранённые серверные листинги с пустыми строками
и комментариями. Время чистой установки сопоставить нельзя: установка
Synapse включала исправление окружения, а имеющийся таймер Openfire
относится к повторному запуску установки. RTT относится к общему LiveKit,
поэтому не используется как оценка задержки одного из мессенджеров.

= Заключение

Для небольшой команды, которой нужны браузерный чат, обмен файлами и
переход в конференцию под одной учётной записью, на этом стенде подходит
Synapse с Element: файл дошёл без изменений, а вход из Meet прошёл без
повторного пароля. Openfire обеспечивает текстовый обмен между двумя
настольными клиентами, но выбранная связка Spark и Gajim не согласовала
способ передачи файла и использует отдельный вход по паролю каталога.

Стенд рассчитан на один внутренний сегмент клиентов и локальный УЦ.
RTC проверен в комнате с тремя браузерными профилями на одной ВМ:
камера и микрофон имитировались, окно терминала передавалось с рабочего
стола. Для клиентов, которым сеть блокирует UDP, в этой конфигурации нет
TURN и нет доступного ICE/TCP. Проверка не оценивает работу через интернет
или при отказе IM, GW либо RTC.

= Приложение. Конфигурация nginx

В HTTP-блоках `Host` сохраняет имя виртуального хоста, `X-Forwarded-Proto`
передаёт схему HTTPS, `X-Request-ID` связывает записи прокси и приложений.
`Upgrade` и `Connection` пропускают переключение на WebSocket;
`proxy_read_timeout 3600s` задаёт предел простоя между чтениями от backend.
На IM nginx разделяет виртуальные хосты, которые GW передаёт на общий
внутренний порт 8088. Stream-конфигурация приведена в @lst-nginx-mux.

#show raw.where(block: true): set text(size: 9pt)
#figure(raw(read("configs/gw-nginx-common.conf"), lang: "nginx", block: true), caption: [Общие директивы nginx на GW]) <lst-gw-common>
#figure(raw(read("configs/gw-nginx-http.conf"), lang: "nginx", block: true), caption: [Внешние виртуальные хосты и маршруты nginx на GW]) <lst-gw-http>
#figure(raw(read("configs/im-nginx.conf"), lang: "nginx", block: true), caption: [Виртуальные хосты и внутренние маршруты nginx на IM]) <lst-im-http>

= Приложение. Команды установки и файлы настройки

В листингах параметров пароль и закрытый ключ не приводятся. Сценарии
читают секреты из закрытых файлов на соответствующем узле.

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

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

== Схема и параметры стенда

Предусмотрены внешний сегмент клиентов, DMZ и внутренняя сеть сервисов.
GW публикует сервисы через HTTPS; медиапакеты передаются от клиентов
непосредственно RTC. Управление гостями выполняется с хоста PNETLab по SSH.

Схема выбранного размещения показана на рисунке @fig-topology.

#figure(image("img/topology.svg", width: 100%), caption: [Сегменты и назначение узлов СА7]) <fig-topology>

Узлам выделено: GW 2 ГиБ, IM 6 ГиБ, RTC 4 ГиБ, WORKSTATION 3 ГиБ.

== Подготовка виртуальных машин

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

Для шлюза и внутренних служб использован локальный УЦ SA7 Lab CA.
Расширения УЦ заданы отдельным файлом на PNET-хосте (листинг @lst-ca-config);
закрытый ключ хранится только на нём.

#figure(raw(read("configs/ca-openssl.cnf"), lang: "ini", block: true), caption: [Параметры сертификата локального УЦ]) <lst-ca-config>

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

На IM создан каталог #raw("dc=lab,dc=local"). Пользователи Alice, Bob и
Charlie размещены в #raw("ou=people"), группа employees объединяет их
записи. Служебная запись reader предназначена для чтения каталога
приложениями. Для LDAP указан сертификат IM, подписанный локальным УЦ.

Обычный LDAP слушает только loopback, LDAPS принимает соединения на 636.
Пути сертификатов и слушающие адреса показаны на рисунке @fig-ldap-settings.
Поиск по LDAPS с проверкой доверия вернул три записи uid/mail
(рисунок @fig-ldap-users).

#figure(image("img/im-ldap-settings.png", width: 100%), caption: [Параметры TLS OpenLDAP и слушающие адреса]) <fig-ldap-settings>
#figure(image("img/im-ldap-users.png", width: 100%), caption: [Три пользователя каталога, полученные по LDAPS]) <fig-ldap-users>

== Базы данных приложений

Для Keycloak, Openfire и Synapse созданы отдельные базы и роли-владельцы.
Использованы UTF8 и локаль C. Пароли заданы из закрытого файла параметров
на IM. PostgreSQL принимает соединения только через loopback; базы, владельцы
и слушающий адрес показаны на рисунке @fig-postgres.

#figure(image("img/im-postgres.png", width: 100%), caption: [Базы приложений и доступ PostgreSQL только через localhost]) <fig-postgres>

== Ограничение сетевого доступа

На трёх серверах задана политика DROP для входящих и транзитных пакетов.
SSH разрешён только с адреса PNET-хоста 192.168.15.128. На GW из клиентской
сети открыты 80 и 443; на IM прикладные порты разрешены только со шлюза.
На RTC для клиентов разрешены ICE/TCP 7881 и UDP 50000–60000, а доступ
к API, сервису токенов и Meet ограничен адресом GW в DMZ.

Правила серверов показаны на рисунках @fig-gw-fw, @fig-im-fw и @fig-rtc-fw.

#figure(image("img/gw-firewall.png", width: 100%), caption: [Правила доступа на GW]) <fig-gw-fw>
#figure(image("img/im-firewall.png", width: 100%), caption: [Доступ к приложениям IM только со шлюза]) <fig-im-fw>
#figure(image("img/rtc-firewall.png", width: 100%), caption: [Медиапорты RTC и ограничение доступа к backend]) <fig-rtc-fw>

== Сервер XMPP Openfire

Openfire 5.1.2 использует PostgreSQL и LDAP-провайдер аутентификации.
Домен пользователей — #raw("xmpp.lab.local"). Для клиентского входа
обязателен TLS; LDAP доступен по LDAPS на том же IM. Панель управления
слушает loopback:9090, клиентские службы — внутренний адрес IM.
Применённые параметры и адреса показаны на рисунке @fig-openfire-settings.

#figure(image("img/im-openfire-settings.png", width: 100%), caption: [LDAP-провайдер, домен и обязательный TLS в Openfire]) <fig-openfire-settings>
#figure(raw(read("configs/openfire-jvm.conf"), lang: "bash", block: true), caption: [Параметры Java для Openfire]) <lst-openfire-jvm>

== Федерация пользователей в Keycloak

Keycloak 26.8.2 работает с отдельной базой PostgreSQL. В realm lab
добавлен LDAP-провайдер READ_ONLY с базой поиска ou=people,dc=lab,dc=local.
Синхронизация создала Alice, Bob и Charlie. Для Synapse и LiveKit Meet
созданы confidential-клиенты с отдельными callback URL. Password grant
отключён, время жизни access token — 300 секунд.
Параметры федерации и список пользователей показаны на рисунке @fig-keycloak.
Настройка LDAP-федерации соответствует #link("https://www.keycloak.org/docs/26.8.1/server_admin/")[руководству Keycloak].

#figure(image("img/im-keycloak.png", width: 100%), caption: [Realm lab, LDAP READ_ONLY, пользователи и OIDC-клиенты]) <fig-keycloak>

== Synapse и Element Web

Synapse 1.165.0 использует PostgreSQL и принимает HTTP только на
127.0.0.1:8008. Внешний доступ проходит через nginx и HTTPS.
Element Web 1.12.36 размещён на IM и подключён к matrix.lab.local.
Для входа настроен Keycloak, локальная проверка пароля отключена.
API входа возвращает провайдер SA7 Keycloak (рисунок @fig-synapse).
OIDC и back-channel logout настроены по #link("https://element-hq.github.io/synapse/v1.163/openid.html")[руководству Synapse].

#figure(image("img/im-synapse.png", width: 100%), caption: [Версия Synapse, loopback HTTP и доступные способы входа]) <fig-synapse>

== Общий внешний TLS-порт

Внешний nginx принимает TLS на порту 443. Для HTTPS используется
локальный обработчик 8443, для нативного XMPP — 8444. Выбор зависит
от SNI и ALPN; имена xmpp.lab.local и xmpp-tcp.lab.local обслуживают
нативные соединения. Между GW и Openfire также установлен TLS с
проверкой сертификата IM. Первая часть настройки показана на рисунке
@fig-nginx-mux, полный stream-блок приведён в листинге @lst-nginx-mux.

#figure(image("img/gw-nginx-mux.png", width: 100%), caption: [Маршрутизация TLS по SNI и ALPN на GW]) <fig-nginx-mux>
#figure(raw(read("configs/gw-nginx-stream.conf"), lang: "nginx", block: true), caption: [Разделение HTTPS и XMPP с проверкой TLS backend]) <lst-nginx-mux>

== Видеосвязь LiveKit

LiveKit Server 1.13.11 использует адрес 192.168.15.243 интерфейса ens4
для ICE, TCP 7881 и диапазон UDP 50000–60000. Автоматическое создание
комнат выключено; комнаты создаёт авторизованный сервер выдачи токенов.
В одной комнате разрешено до шести участников. Параметры и работающие
службы показаны на рисунке @fig-livekit-settings.

#figure(image("img/rtc-livekit-settings.png", width: 100%), caption: [Параметры SFU и службы LiveKit, JWT и Meet]) <fig-livekit-settings>
#figure(raw(read("configs/sa7-jwt.service"), lang: "ini", block: true), caption: [Запуск сервиса OIDC и выдачи JWT]) <lst-jwt-service>

=== Вход и три участника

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

=== Обмен данными

Alice отправила сообщение через надёжный data-канал с темой sa7-proof.
В браузере Bob получены исходная строка и идентификатор отправителя alice.
На рисунке @fig-data-channel показаны реальные данные обработчика
получения и участники соединения Bob. В фоне передаётся рабочий стол Alice.

#figure(image("img/workstation-data-channel.png", width: 100%), caption: [Получение данных Alice на стороне Bob и захват рабочего стола]) <fig-data-channel>

== Нативные клиенты XMPP

Для Spark задан узел xmpp-tcp.lab.local и порт 443. Автоматический поиск
узла отключён; включены Required и Direct TLS. Проверка имени сертификата
сохранена. Параметры показаны на рисунках @fig-spark-connection
и @fig-spark-tls.

#figure(image("img/spark-connection-settings.png", width: 100%), caption: [Маршрут подключения Spark через внешний порт 443]) <fig-spark-connection>
#figure(image("img/spark-tls-settings.png", width: 100%), caption: [Обязательный Direct TLS и проверка имени сертификата в Spark]) <fig-spark-tls>

=== Передача окна рабочего стола

На стороне Alice отключены синтетические устройства Chrome, камера
и микрофон выключены. Через системный диалог браузера выбран захват
окна терминала. В профиле Bob получен и воспроизводится screen_share
от alice; кадр терминала виден внутри конференции (рисунок @fig-screen-bob).

#figure(image("img/workstation-screen-on-bob.png", width: 100%), caption: [Bob получает настоящее окно терминала Alice через LiveKit]) <fig-screen-bob>

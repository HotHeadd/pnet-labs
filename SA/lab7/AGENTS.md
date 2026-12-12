# СА, лабораторная работа №7

## 2026-12-12 — проверка OIDC

- Из раздела 4.9.1 убран листинг запуска проверки. Результаты остались
  на рис. 16. В отчёте 73 страницы и 57 листингов, под № 7 теперь
  запрос статистики ICE на с. 25.

## 2026-12-12 — сокращение до 73 страниц

- Основной текст остался 14 пт, листинги 11 пт. Межстрочный интервал
  уменьшен только в листингах. Убраны проверка APT, повторный вывод
  сканирования TCP и отдельная строка запуска Synapse. Для четырёх
  сценариев оставлены команды запуска. Ссылка на репозиторий в заключении.
- Проверены 26 шагов журнала, 58 листингов, 35 рисунков и 5 таблиц.
  ВКС — с. 24–29, чаты и вложения — с. 31–35, сводные таблицы — с. 68–71.

## 2026-12-12 — оформление отчёта и подписи листингов

- По просьбе пользователя убраны раздел «Источники», числовые отсылки
  к нему и листинги Python. Сценарии стенда сохранены. Ограничение
  Gajim для входа по XEP-0493 описано в тексте раздела 4.12.
- Восстановлены параметры общего шаблона для текста и листингов.
  Проверены 60 пронумерованных подписей под листингами, 36 рисунков
  и 5 таблиц. В этой сборке 89 страниц. Прежняя копия с пометками
  использует отдельную нумерацию.

## 2026-12-12 — сокращение отчёта

- PDF сокращён со 101 до 62 страниц. Сохранены 27 шагов журнала,
  35 скриншотов, полные конфигурации сервисов, семь исследований §5,
  разбор ошибки OIDC и парный перехват из десяти кадров на каждый режим.
- В журнале оставлены команды запуска вместо повторной печати сценариев.
  Полные сценарии и исходные выводы лежат в `commands/`, `tools/` и
  `outputs/`. В листингах TLS и нагрузки оставлены строки с параметрами
  и результатами. PDF пересобран, содержание и ключевые страницы проверены.

## 2026-12-12 — завершение отчёта и XMPP HTTP Upload

- По журналу systemd на IM успешный установочный запуск Openfire занял
  46 с, Synapse — 78 с. Это время установки серверного ПО на подготовленной
  ВМ. В сравнении отчёта выделены 4 шага XMPP и 5 шагов Matrix, добавлены
  полные тексты сценариев настройки и числовые границы замера.
- Через существующие GW и IM опубликован Openfire HTTP File Upload
  1.5.0 (XEP-0363) с ограничением 10 МиБ. Слот объявляется на
  `https://xmpp-upload.lab.local/httpfileupload/`; имя добавлено в
  `/etc/hosts` четырёх ВМ и SAN сертификата GW. УЦ и закрытый ключ GW
  сохранились. Именование сохраняет исходную маршрутизацию нативного
  XMPP и позволяет HTTP-клиентам без ALPN попасть на HTTPS.
  Проверка с WORKSTATION: XMPP disco и слот получены, PUT 201,
  GET 200, байты совпали. URL слотов в листинги не выводились.
  Bob отправил из Gajim 33 байта Alice, Spark сохранил ссылку в истории.
  GET по полученной ссылке дал 200, SHA-256 совпала. Скриншот отправителя
  и результаты проверки включены в отчёт.
- На GW, IM и RTC просмотрены выборки до 500 записей из шести журналов.
  В 1142 строках не найдено совпадений по заданным шаблонам паролей,
  токенов, параметров OIDC callback и email. Проверка агрегирует
  счётчики и не выводит тексты записей. Секретное значение
  `xmpp.muc.masterkey` скрыто в текущем экспорте Openfire и PDF.
- На момент проверки у PNET-хоста 3,5 ГиБ доступной памяти, 779 МиБ
  занятого swap. Для IM и RTC до табл. 5 нужно суммарно ещё 6 ГиБ.
  Выделение памяти не менялось. Применённые изменения не потребовали
  перезапуска ВМ или перемещения TAP.

## 2026-12-12 — повторная сверка живого стенда

- Методичка из `D:/mephi/courses7/SA/7` совпадает с экземпляром в `preamble/`
  по SHA-256. Через SSH на PNETLab прочитана `/SA labs/SA7.unl`. Все четыре
  QEMU сессии 16 работают, namespace `sa7-audit` доступен. Вход через API
  под настроенным MCP-аккаунтом не подтвердился, поэтому сверка проведена
  через SSH. ВМ, топология и настройки служб не менялись.
- GW: nginx и nftables активны. IM: slapd, PostgreSQL, Openfire, Synapse,
  nginx и nftables активны, контейнер Keycloak 26.8.2 работает. Openfire
  слушает 5222/5223/5269/5280 на `10.70.20.20`, Synapse 8008 и PostgreSQL
  5432 — на loopback. RTC: LiveKit, JWT, Meet и nftables активны.
- С WORKSTATION: HTTP Matrix → 308, HTTPS Matrix, версии API, Matrix
  discovery и OIDC discovery → 200 с проверкой доверия, RTC `/` → 302,
  выдача JWT без сессии → 401, панель Openfire → 404. Прямые TCP-порты
  IM 5222/5280/8008 и RTC 7880/8080 недоступны. Браузерные сеансы,
  нагрузочные и изменяющие стенд эксперименты не повторялись.
- При сверке отчёта остаются несогласованная передача файла Spark ↔ Gajim,
  RAM IM/RTC ниже табл. 5 и отсутствие сопоставимых замеров времени
  установки и числа шагов. В §5 нагрузка измерена на локальном SFU,
  а сквозная корреляция построена по записям access log и webhook;
  проверка состава журналов ограничена выборкой.

## 2026-12-10 — проверки на стенде после аудита

- По запросу запущены четыре ВМ существующей сессии 16. На `pnet0`
  подтверждено наложение адресов с СА8: ответ от 192.168.15.243
  пришёл с MAC ВМ `/18/13`. Для СА7 создан временный изолированный
  мост `sa7-audit-br`; переносились только внешние TAP `vunl30_2`,
  `vunl31_1`, `vunl32_1`, `vunl33_0`. Через namespace `sa7-audit`
  PNET-хост использует 192.168.15.128. Конфигурация `.unl` не менялась,
  после перезапуска узлов изоляцию нужно обеспечить заново. Другие
  сессии не перенастраивались. `tools/run.py` проверяет hostname перед
  запуском команды; для namespace используется отдельный SSH host-key alias.
- На GW и IM применены и проверены новые конфиги nginx. Панель Openfire
  ранее возвращала 200 на `/login.jsp`, теперь 404 и на `/`, и на
  `/login.jsp`. BOSH вернул stream features; Direct TLS на 443 — TLS 1.3
  с проверкой имени и stream features. Matrix discovery возвращает JSON;
  редирект RTC указывает на внешний HTTPS без порта 8443. Скриншот
  `img/workstation-proxy-trust.png`.
- Внешняя TCP/UDP-проверка, сертификат рабочей схемы и контроль с
  недоверенным сертификатом записаны в `outputs/`. UDP `open|filtered`
  не следует трактовать как доказательство открытого сокета. Подтверждён
  HTTP 101, проверены `exp`/`nbf`/`iss`/`sub`/grants, неверная подпись,
  отсутствие roomJoin и токен другой комнаты для ListParticipants.
  В опыте с UDP временное правило отбросило 927 пакетов, ICE остался
  `checking`; после удаления правила новый вход дал `connected` по UDP.
- Logout Keycloak закрыл сессию (401); старый JWT ещё валидировался
  в пределах строки `exp` и минутного допуска LiveKit, затем получил
  401. Изменён счётчик `backchannel_logout`: теперь он различает
  запросы на удаление и фактически удалённых участников. Для уже
  подключённой Alice подтверждены один запрос и одно удаление,
  возврат Meet на `/call` и закрытая сессия HTTP 401.
- На временном loopback LiveKit 1.13.11 выполнены прогоны `lk` 2.20.2
  на 2/4/6 участниках, один источник VP8 low без simulcast, остальное —
  подписчики. Записаны CPU, RSS, сетевой трафик, битрейт, потери, RTT
  и jitter (интервалы гистограмм), `outputs/rtc-load-audit.txt`.
  Рабочий SFU не перенастраивался для нагрузки.
- Получено событие `LOGIN_ERROR` с `invalid_redirect_uri`. В Keycloak
  прежний шаблон access log с `%U` на деле выводил строку запроса;
  в новом шаблоне URL отсутствует. Контейнер пересоздан со старой БД,
  резервный прежний контейнер остановлен (`restart=no`). Подтверждены
  вход, передача request_id между Keycloak/nginx и выдачей JWT/webhook,
  синхронизация времени четырёх ВМ. В образце из 8 новых access-записей
  не было признаков query string, токенов или паролей.
- Остаются ограничения: IM 6 ГиБ и RTC 4 ГиБ против 8 ГиБ по табл. 5,
  фактическое время чистой установки двух контуров не измерено,
  Spark ↔ Gajim передаёт текст, но проверенные способы обмена файлом
  не согласовались. Нагрузочный опыт относится к loopback SFU, а не
  к шести браузерам через действующий GW.

## 2026-12-10 — аудит по методичке, вариант 1

- По сохранённым материалам подтверждены двусторонние XMPP и Matrix,
  целостность вложения Matrix, Meet → Element без повторного пароля,
  конференция из трёх профилей, экран, data-канал, `lk room join`,
  отрицательные проверки 5222 и входа без JWT или с просроченным JWT.
  Способ входа Spark/Gajim по OpenLDAP — допустимая альтернатива
  варианта 1; совместимая передача файла между ними не подтверждена.
- В `main.typ` добавлены техническое задание, теория и источники,
  версии, сведения о маршрутах, таблицы соответствия и проверок.
  Контрольный захват `gw-same-route-tls.txt` даёт 10 кадров на режим,
  одинаковые тела ответа и URI только в открытом HTTP.
- Для полного выполнения §5 на стенде ещё нужны: внешняя UDP-проверка
  вместе с сохранённой TCP-проверкой; параметры сертификата публичного
  хоста и контрольный отказ для недоверенного сертификата; HTTP 101,
  отключение и восстановление UDP с повторным вызовом и ICE-статистикой;
  claims минимального JWT и отказы по комнате, правам и подписи; logout
  Keycloak и проверка ранее выданного JWT; нагрузочные замеры на 2/4/6
  участниках; сквозная корреляция Keycloak → nginx → JWT → LiveKit
  с временными метками, проверкой синхронизации и состава журналов.
  Текущие записи JWT связывают выдачу и подключение, но не весь путь;
  `log_format sa7` не содержит поля времени, а приложение пишет `identity`.
- Для строгой проверки §3.7/6 нужен полный разбор ошибки из перечня:
  имеющаяся проверка неверного OIDC callback показывает HTTP 400 и
  повтор с корректным URI — 200, но не содержит события `LOGIN_ERROR`.
  Разбор повторного `basicConstraints` имеется, но этой ошибки нет
  в перечне §3.7. Для полноценного сравнения также не хватает
  сопоставимого времени установки и числа шагов двух контуров.
- `configs/im-nginx.conf` и `commands/configure-im-web.py` публикуют
  панель Openfire через `/` на `xmpp.lab.local`, несмотря на bind
  `127.0.0.1:9090`. Проверить фактический маршрут и ограничить панель,
  сохранив BOSH и Direct TLS. Отдельно проверить ресурсы: IM 6 ГиБ и
  RTC 4 ГиБ вместо 8 ГиБ по табл. 5, нагрузка свыше трёх не измерялась.
- PNETLab вернул `/SA labs/SA7.unl`, сессию 16, 0 запущенных узлов.
  Живые проверки не проводились; ВМ не запускались.

## 2026-12-05 — сокращение листингов настройки

- В шагах с сохранёнными путями запуска оставлены команды для
  соответствующих ВМ вместо полного текста вспомогательных сценариев.
  Сами сценарии сохранены в `commands/`; конфигурации, результаты и
  скриншоты в отчёте сохранены.
- PDF собран: 62 страницы, 26 шагов. Раздел «Конфигурации» на с. 43,
  результаты проверок на с. 60.

## 2026-12-05 — структура журнала и конфигураций

- Полные сценарии перенесены в соответствующие шаги журнала. Итоговые
  настройки помещены в отдельный раздел «Конфигурации» перед результатами.
- `element-config.json`, `synapse-log.yaml` и `livekit.service` сверены
  со сценариями, которые их формируют. PDF собран: 81 страница, 26 шагов,
  раздел конфигураций начинается на с. 62.

## 2026-12-05 — сокращённая версия отчёта

- Все 26 шагов изложены связными абзацами. Длинные сценарии перенесены
  в приложения целиком; состав рисунков и листингов сохранён.
- В собранном PDF 60 страниц, приложения начинаются на с. 41.

## 2026-12-05 — вычитка отчёта

- В `main.typ` уточнены цель и заключение варианта 1, восстановлены метки
  времени Nmap и добавлена строка запуска Synapse из сохранённого журнала.
- Три таблицы перевёрстаны; в длинной таблице шапка повторяется на второй
  странице. В собранном PDF 76 страниц, приложения начинаются на с. 60,
  в журнале сохранены все 26 шагов. Вёрстка таблиц проверена на с. 56–58.

## 2026-12-04 — проверка §3.5 и трасса одного маршрута

- Все 26 шагов в `main.typ` содержат цель, обоснование, листинг
  команды/конфигурации или последовательность действий в интерфейсе,
  ожидаемый и фактический результаты. Проверены ссылки и наличие
  26 блоков результатов в собранном 78-страничном PDF.
- На GW `check-same-route-tls.sh` дважды поднял временный nginx на
  `127.0.0.1:18443` с одним именем, путём `/_matrix/client/versions`
  и backend IM:8088. В первом проходе HTTP, во втором
  TLS 1.3 с проверкой отдельного тестового сертификата. Снято по десять
  кадров на `lo`: 200/200, тела побайтово совпали, читаемый URI 1/0.
  Обе трассы в `outputs/gw-same-route-tls.txt`, снимок `img/gw-same-route-tls.png`.
  По завершении 18443 не слушал, штатный nginx активен и `nginx -t` успешен.

## 2026-12-04 — CLI, обратная передача XMPP и подготовка к защите

- Официальный `lk` 2.20.2 установлен на RTC; SHA-256 архива пересчитана
  на Mac, PNET-хосте и госте. `lk room join` вошёл через GW:443 в
  отдельную краткоживущую комнату `sa7-cli-check`, код выхода 0.
  Проверка CLI не измеряла медианагрузку; data-канал проверен отдельно
  через браузеры. `outputs/rtc-cli-check.txt`, `img/rtc-cli-check.png`.
- В Gajim для подключённого Spark недоступны `Upload File` и
  `Send File Directly`; обратный перенос не начался.
  В механизмах SASL установленного nbxmpp у Gajim отсутствует
  `OAUTHBEARER`, необходимый для XEP-0493. LDAP-альтернатива обоснована
  в отчёте. Текстовый обмен сохранился.
- OpenLDAP с проверкой доверия вернул Root DSE `dc=lab,dc=local`;
  bind отсутствующего тестового пользователя отклонён с кодом 49.
- Проверены параметры автозапуска серверных служб и `unless-stopped`
  у Keycloak; ВМ не перезагружались. `stand/README.md` описывает запуск
  в существующей сессии и сценарии защиты. `SA7.zip` содержит только
  топологию, настроенные диски остаются в pod 16.

## 2026-12-04 — повторный вход по UDP и сверка результатов

- Charlie после закрытия TCP 7881 заново вошёл через Keycloak и подключился
  к `sa7-demo`. Воспроизводятся три видеопотока; выбран ICE-адрес
  `192.168.15.243:50246/UDP`, DTLS connected. Снимок и JSON сохранены.
- Spark получил от ресурса Gajim `feature-not-implemented` при согласовании
  передачи файла. В `outputs/workstation-xmpp-file-error.txt` сохранены
  строка отказа и метод переговоров; идентификатор ресурса заменён меткой.
- Keycloak с точным callback Synapse вернул форму входа (HTTP 200);
  с незарегистрированным путём — `Invalid parameter: redirect_uri` (400).
  Прямой вход с `m.login.password` в Synapse также вернул 400. Проверки
  не требовали изменять настройки клиента Keycloak.
- Помимо валидации JWT проверен сигнальный WebSocket `/livekit/rtc`:
  отсутствие токена и просроченный JWT дали 401 без переключения протокола.
- В отчёт добавлены измерения памяти, таблица проверок, сравнение XMPP
  и Matrix, полный листинг nginx и заключение. В стенде работали прежние
  четыре ВМ сессии 16. БКС7 не менялась.

## 2026-12-04 — чаты, проверка JWT и итоговый доступ к RTC

- Alice и Bob обменялись сообщениями в Element Web в шифрованном личном
  чате. Bob скачал `sa7-xmpp.txt` (57 байт); SHA-256 исходника и скачанного
  файла совпадают. Снимки `workstation-matrix-chat.png` и
  `workstation-matrix-file.png`, хэши в `outputs/matrix-file.sha256`.
- В Spark подтверждён ответ Bob из Gajim. Попытка отправить тот же файл
  из Spark в Gajim дала «You were unable to send the file»; причина не
  установлена. Скриншот `workstation-xmpp-file-result.png`.
- LiveKit `/rtc/validate`: действующий подписанный JWT — 200, без JWT
  и с просроченным JWT — 401. Проверялся запрос валидации, а не новый
  участник через WebSocket. Токены и ключи в вывод не попали.
- Снято по 10 кадров для отдельного запроса Matrix `/versions` на
  внутреннем HTTP и внешнем TLS 1.3, а также 10 UDP-кадров при конференции.
  Статистика WebRTC Bob показала DTLS, SRTP, UDP к `.243:51200`, RTT 2 мс
  в одном наблюдении. Не выдавать за измерение средней задержки.
- Из внешнего сегмента RTC 7881/TCP закрыт, UDP 50000–60000 оставлен.
  Изменены конфиг и снимок RTC. Nmap с WORKSTATION подтвердил 7881/tcp
  и 5222/tcp filtered. GW80 вернул 308, Matrix HTTPS — 200/TLS verify 0.
  Уже подключённый Bob после изменения по-прежнему видит Alice, Charlie
  и три воспроизводимых видеопотока. Новое подключение после изменения
  отдельно не проверялось; эксперимент с TCP fallback не проводился.
- Для завершения отчёта ещё нужны сверка с требованиями §3.5–3.8,
  сравнение XMPP/Matrix и непройденные сценарии. БКС7 не менялась.


## 2026-12-04 — настоящий screen_share и нативный XMPP чат

Spark3.0.2 черезUI: hostxmpp-tcp.lab.local port443 discoveryoff, Required+
UseDirectTLS, hostnameverificationНЕотключена. CAужеестьвсистемномJava17
cacertsaliasdebian:sa7-ca.pem. loginAliceпоLDAPуспешен, GUIOnlineиBobвEmployees;
GajimBobOnline. ОбаnativeпроцессадержатTCP443кGW, outputs/workstation-native-connections.txt.
Скриншотыspark-connection-settings/spark-tls-settingsвключенывmain.typ.
ВSparkчатBobотправлено Hello Bob! XMPP over TLS 443 from Spark.
GajimполучилнепрочитанноеAliceсэтимпревью. СейчасвыбранаAliceвGajim;
проверитьснимок /tmp/sa7-gajim-chat-selected.png, ответитьизGajimи
проверитьнаSpark. Файлынеотправлялись, Matrixчатещёнепроверен.
SparkпарольсохранёнчерезUI, ~/.Spark неэкспортироватьцеликом. login-spark.py
вводитпарольчерезstdinxdotoolтольковпредварительнопроверенноеполе.

AliceLiveKitбезfakeflagsпереподключиласьсаудио/видеовыключенными.
НастоящийgetDisplayMediachooser: сначалаEntireScreen(подтверждёнвUI),
затемWindow→реальноеокноxterm. Boblocalidentitybob, remotetrackalice
source screen_share subscribedtrue,3videoэлементаplayingtrue. Истинный
терминал с hostname/результатом dataReceived виденввидеопотокеBob.
img/workstation-screen-on-bob.png иworkstation-data-channel.png проверены,
включенывmain.typ; outputs/rtc-real-screen-received.json /rtc-data-channel.json.
ScreenShareсейчасактивеннаAlice, передаёттолькоxtermокно, noprivatesecrets.
Bob/Charliecamera/micсинтетические, Aliceкамера/микрофонoff.
Не путать первоначальныйфейковыйзелёныйscreen с настоящейпоследнейпроверкой.

KeycloakSSO→ElementAliceпроверенпосленажатияContinue, главныйUIWelcomeAlice,
профильматрица@alice:matrix.lab.local. Повторныйпарольневводился.
Снимокworkstation-matrix-alice.png правильныйпоследний, безcallbackURLquery;
NotNowдляrecoverybackupвыбран, ключнесоздавался. НовыйvenvSynapsepipcheck
No broken requirements found, dpkgVlibpython3.12-stdlibчистый.

GWдобавленPROXYprotocolмеждуfront443иinner8443/8444, real_ip_header
proxy_protocol,set_real_ip_from127.0.0.1. ЛогсвежегозапросаWSимеетIP.244,
request_id, $uri безquery. NativeGajimстараясвязьнеобрывалась, новыйSpark
тожеуспешноподключился. КонфигиGWвconfigsобновлены. Meetpublicassets
/images/icons/background-images/favicon/manifestмаршрутизированычерез
/callнаRTC, убранаошибкаотсутствующегологотипаиз-заupstreambasePath.

Отчётсобран/визуальноосмотренна23страницахбезпереполнения; послеэтого
добавленыреальныетестыMeet/Element/data/screen/Sparkнастроек, PDFснова
собратьпозже. Полнаяструктура25шагов/всехконфигов/негативов/экспериментов
ещёНЕготова. ПравилаRTCпокаоткрывают7881TCPдляпроверкиfallback; общийраздел
вариантовтребуетснаружитолькоGW443иUDP, носпецифическийвариант1также
явнотребует80redirect. Финально80какредиректварианта1, TCP7881закрыть
послепроверкиfallbackиописатьUDP-onlyитог; покаещёнеменялось.


## 2026-12-04 — три участника ВКС, data-канал, восстановленный Synapse

Meet три реальных headful Chrome профиля alice9222/bob9223/charlie9224:
в room sa7-demo на Alice stateconnected, remoteuidsbob,charlie. Реальные
videoэлементыиграют:local1280x720, remotes320x180. img/workstation-meet-three.png
проверен:3подписанныхтайла. Камера/микрофонсинтетические, не приписыватьреальную
камеру. SDKdataканал: Alice.publishData reliabletopic sa7-proof, Bobполучил
строку SA7 data-channel: Alice to Bob and Charlie сfromalice. Результатпока
тольковtooloutput, нужносохранитьвoutputs/реальномUIснимке. WebRTCstats
показали nominatedUDPpairWS.244→RTC.243:54940, RTT0.487s, inboundjitter
0.029–0.129s, packetsLost0. Этооднонаблюдение, несериянагрузки.

ПерваяShareScreenсфлагомfake-device даласинтетическийзелёныйэкран:
НЕ считатьреальнойдемонстрациейрабочегостола. ScreenShareпотомостановлен.
AliceChrome штатно черезсвойunitперезапущен БЕЗобоихfakeflags, Bob/Charlie
неостановлены. Aliceнадопереподключитьсdisabledcamera/mic и реальным
getDisplayMediachooser, показатьполучателюдействительныйрабочийстол.
WSразрешение1440x900, Chromeокно1280x900; нативныепопапымогутзакрыватьсодержимое.
PasswordManagerEnabledfalse/BrowserSignin0policiesприменены, NSSCAimport
исправилERR_CERT_AUTHORITY_INVALID. Не делатьснимокcallbackURLдоудаления
одноразовыхпараметровпереходомвElement. Активныетокены/паролиневыводить.

Synapseстарыйsystemsitevenv породилTLSконфликтservice_identity24.1/get_extension
сpyOpenSSL26.5. ЗатемTwisted26.10/zopeимелTypeErrorInterfaceClass|None.
Создан новый ИЗОЛИРОВАННЫЙ /opt/synapse/venv (старый /opt/synapse/venv-system
покаоставлен), matrix1.165 +Twisted25.5 +service_identity26.1 +pyOpenSSL26.5.1
+psycopg2-binary2.9.11. Приимпортеобнаруженbadmarshalвсистемномast.pyc.
Исходникast.pyпроходилdpkgverify; повреждённыйpycсохранён
/root/sa7-diagnostics/ast.bad.pyc, удалёнтолькоэтотcache. Такжеdpkgverify
показывализменениеpydoc_data/topics.py; libpython3.12-stdlibштатнопереустановлен
изAPTтого жеверсии. Послеrepairdpkg-Vчистый, Pythonимпорты+TwistedHTTPS
KeycloakdiscoveryHTTP200, SynapseactiveиSSOAPIработает. Причинапорчиpyc
неустановлена; этиэмуляторныеинцидентыневключатьвотчётбезсогласия.
Freeze /tmp/sa7-synapse-requirements.lockнаIM; configunitвпубличныхconfigs.

ВAliceChromeоткрытMatrixвторойвкладкойчерезтотжеKeycloakcookie, нажатSSO,
безповторноговводапароляпоказанContinueaccountAlice /@alice:matrix.lab.local.
СейчаснажатContinue, проверитьElementпослеперехода. tools/browser.py
--match выбираетвкладку, --new-tab, --click-text отправляетtrustedCDPclick,
--front выводитвперёд, --inspect невыводитURLquery/значенияinputs.

Gajim1.9.5 sourceустановлен успешно, unitinstall-clientsactive/exited0.
configure-gajim.pyнастроилBobprofile (sa7-bob), xmpp-tcp.lab.local443DIRECTTLS,
закрытыйпарольвпользовательскойDB, keyringfalse. Директории .local/.local/share
исправленынаlabadmin (созданныеранееinstall-dparentsбылиroot). sa7-gajim
запущен, проверитьегоjournal/GUI/TLS/LDAPвход, неприписыватьуспехпоconfig.
Sparkinstalled3.0.2, покаегоprofileнезадан.


## 2026-12-04 — Openfire, федерация Keycloak, Synapse и RTC runtime

Openfire5.1.2 запущен, schema38 PostgreSQL. PKCS12 создан Python cryptography
и проверен keytool. openssl CLI на IM SIGSEGV139 после операций PKCS12 и даже
после удачного s_client; причина не установлена. Для TLS проверок использовать
Python ssl/curl, инцидент не включать в отчёт без согласия. im-openfire.png
содержит исходный вывод с segfault; в отчёте только im-openfire-settings.png.
На WS Python ssl к GW443/xmpp.lab.local получил TLS1.3, CA verified и настоящие
stream features Openfire. HTTPS matrix/sso/xmpp200, GW5222 закрыт. Это ещё
не подтверждает вход/чат нативных Spark/Gajim.

Keycloak runtime ExtraHosts дополнены для всех publicFQDN→GW20.10, собственный
контейнер штатно пересоздан; PGданные сохранены. configure-keycloak.py
создал realm lab, LDAPREAD_ONLY, синхронизацию3пользователей (failed0),
clients synapse и livekit-meet с разными callback и backchannelURL.
DirectAccessGrantsfalse. Публичный whitelist configs/keycloak-public.json.
Скриншот im-keycloak.png читаемый, безсекретов. Не утверждать браузерныйSSO,
он ещё не проверен. Новые конфиги IM экспортированы export-im-public.py;
подставлены [server-only secret], включая производные HMAC Synapse.

Synapse1.165.0 nativevenv systemsite дляPG. Дистрибутивный pyOpenSSL23.2
несовместим с новым cryptography51; обновлён pyOpenSSL26.5.1 в venv, системные
пакеты не тронуты. Службаactive, внешний HTTPSloginAPI возвращаетSSO,
локальный passwordgrantотключён. im-synapse.png и конфиги в main.typ.
IMnginx8088 толькоinternal, Element1.12.36, proxyKeycloak8080/OF9090+5280.
GWnginx443 multiplexSNI/ALPN: HTTP→8443, nativeXMPP→8444 сTLStermination+
verified backendTLS5223. Publicxmpp безALPN работает, HTTPALPNработает.

RTC LiveKit1.13.11 active, node_ip192.168.15.243, interfacesincludesens4,
roomauto_createfalse, limit6. install-meet сначала не собрался из-за GitLFS
pointer вместоJPEG; install-meet.sh дополнен загрузкой2upstreamLFSсSHAизpointer.
Повторная сборка success; sa7-meet запущен/настроен, проверитьHTTP.
Node22.23.5SHAизофициальногоSHASUMS, pnpm10.18.2, Meetcommit489508e.
JWT customFlaskAuthlib/Gunicornactive, анонимныйsession401. jwt-app.py:
SQLiteсессииcookieopaque/secure/httponly/lax; OIDCcallback, JWT120s scopedroom,
имя толькоизSSO; webhooksignature, backchannelverifyиRemoveParticipant.
Нужны реальныеpositive/negative/SSO/logout/mediaпроверки. Authlibдепрекейшн
benign. API signatures LiveKitAPI/TokenVerifier/WebhookReceiver verified.

WORKSTATION XFCE/lightdmработает, Chrome158.0.8127.107 иSpark3.0.2 installed.
ChromealiceCDP127.0.0.1:9222. ПерваянавигацияERR_CERT_AUTHORITY_INVALID:
системныйCA недостаточен, start-browser.sh теперь импортируетCAвNSS пользователя,
свой unit sa7-start-browser перезапускается; проверитьзавершение/страницу.
Параметры fakecamera/mic явноучебны; реальныйscreenshareещёнепроверен.
Gajim1.9.5 не публикуетсянаPyPI, sourceURLhttps://gajim.org/downloads/1.9/gajim-1.9.5.tar.gz.
Macкэшготов; guestcurlзависпосле23KB, unitостановлен. Доставляется через
PNETкэш/manifest и deliver-artifacts.py; затем pipinstallлокальногоtar.
Нужно сначала проверить что доставка закончилась, не перетирать частичный
файл бегущимcurl. tools/browser.py staging /tmp/sa7-browser.py наWS, работает
среальнымheadfulChrome; --inspect не печатаетquery/пароли, --login берётсекрет
изprivateJSONтольковгосте. Не выводитьtokens/secret/completeSSOcallbackURL.

Новые скриншоты Openfire/Keycloak/Synapse включены в main.typ, после них PDF
ещё не собран. GW/IMweb/RTC/JWT настройки нуждаются в скриншотах. Старые
лабы и БКС7 не тронуты, SA7 остаётся session16/all4running.


## 2026-12-04 — runtime Keycloak поднят, Openfire PKCS12 ещё не создан

sa7-configure-keycloak-runtime завершился success: Keycloak26.8.2
на http127.0.0.1:8080, discoverymaster200, issuerhttps://sso.lab.local/realms/master.
Контейнер sa7-keycloak, hostnetwork, memory2GiB, cpus2, JVMXms256/Xmx768MiB.
/etc/sa7/keycloak.env mode600root; HTTPaccesslog пишет %m/%U/status/request_id,
без querystring. Строка request_id=sa7-runtime-check реально получена.
Realm lab и LDAPprovider пока НЕ созданы. Для backchannellogout понадобится
добавить DockerExtraHosts для rtc/matrix/sso FQDN на GW20.10 (сейчас только
directory.sa7.test20.20). Нативный /etc/hosts IM Docker не наследует.
Данные Keycloak в nativePostgreSQL, не в контейнере; изменение ExtraHosts
потребует штатного пересоздания только собственного контейнера.

Openfire зависимости исправлены apt-get --fix-broken install без force и
без удалений; пакеты openfire5.1.2/default-jre-headless/OpenJDK21 installed.
/etc/default/openfire и unit появились послеpostinst. Применённый источник
пакета предполагает OPENFIRE_OPTS для JVM; его можно задать в /etc/default.
configure-openfire.py написан, но первая попытка остановилась на openssl
pkcs12-export: returncode нужно проверить, stderr пустой. До импорта SQL
и запуска сервера не дошло; сервер остановлен. Последняя диагностика
выводит OPENSSL_EXIT и размер identity.p12, без ключей/паролей.
Не считать Openfire настроенным и не утверждать успешный TLS5223.

В configure-openfire.py предусмотрены LDAPreadonlyproviders, PostgreSQL,
схема38, удаление только встроенного defaultadmin при первом импорте,
пользователь Alice как administrator, sharedrosteremployees, TLSrequired
и порты5222/5223/5269/5280. PKCS12 в conf/security; C2S и S2S prefixes
разные. Пароли в privateJSON/служебнойБД и privateXML, вGitнепечатать.
Исходный SimpleSSLSocketFactory v5.1.2 содержит пустой checkServerTrusted;
не приписывать Openfire проверку CAцепочки LDAPS, это только источник-код
аудит, негативная проверка подмены на стенде ещё не делалась.

Отчёт собран:17страниц; последний render /tmp/sa7-report-check/overview.png
нужно просмотреть после добавлений PostgreSQL/firewall. Скриншоты LDAPиPG
проверены, firewallGW просмотрен; IM/RTC также снимались полностью.


## 2026-12-04 — PostgreSQL, фильтрация и доставка артефактов

Созданы keycloak/synapse/openfire: каждая база со своей LOGIN-ролью, UTF8,
LC_COLLATE/LC_CTYPE C. PostgreSQL слушает127.0.0.1:5432, SHOWlisten_addresses=localhost.
Результаты outputs/im-postgres-setup.txt и img/im-postgres.png; LDAP settings/users
сняты после успешной настройки и добавлены в main.typ.

configure-firewall.py применён на GW/IM/RTC. Отдельная inet sa7, input/forward
DROP, outputACCEPT, SSH22 только192.168.15.128. GW80/443 для клиентов и IM/RTC;
IMbackend5222/5223/5269/5280/8088 толькоGW20.10. RTC3000/7880/8080 толькоGW10.10,
7881/TCP и50000–60000UDP для192.168.15.0/24. ТаблицыDocker не очищались.
Все новые SSH-подключения с PNET-хоста работают. configs/*-nftables.conf —
точные файлы гостей; три firewallPNG сняты и включены в отчёт.

sa7-deliver-artifacts на PNET-хосте успешно завершён: все6публичных файлов
доставлены в /home/labadmin/sa7-cache нужных гостей, SHA256 сверены до/после.
Manifestconfigs/artifacts.json. Keycloak image загружен в Docker IM, контейнер
сервис ещё не создан. Три OCIхэша уточнены: index7e66..., amd64manifest75b5...,
config4938...; tar/config/всеdiff_ids проверены по официальному Quay API.

OpenfireDEB распакован, но dpkg сначала не настроил его: headlessJava17
не удовлетворил зависимости default-jre-headless>=17 | java-runtime>=17.
apt-get -s -f install БЕЗ явного списка пакетов разрешил зависимости:12новых
пакетов,0удалений, включая штатный default-jre-headless/OpenJDK21.
install-im.sh теперь выбирает default-jre-headless, install-openfire.sh
включает нормальное исправление зависимостей без force. Его повторный запуск
как sa7-install-openfire отправлен, завершение проверить по
/var/log/sa7-install-openfire.log и unit. Не запускать второй APT параллельно.
/etc/default/openfire до postinst отсутствовал. SQLсхема уже распакована в
/usr/share/openfire/resources/database/openfire_postgresql.sql.

Для настройки Openfire проверен исходный код v5.1.2 (кэш openfire-source):
SOCKET_C2S использует prefix xmpp.socket.ssl.client., S2S — xmpp.socket.ssl.;
для каждого нужны свои storeType/keypass/keystore/trustpass/truststore.
HTTPbindplainпоумолчанию7070, задать5280; secure0 отключает HTTPSbackend.
Важная граница: LdapManager приSSLиспользуетSimpleSSLSocketFactory,
DummyTrustManager.checkServerTrusted пустой. Не утверждать, что Openfire
проверяет цепочкуУЦ LDAPS; каталог на том жеIM. Это вывод по исходному коду,
подмена LDAP-сертификата на стенде ещё не проверялась. Код приложения не менялся.

main.typ после последних добавлений LDAP/PostgreSQL/firewall ещё собрать
и проверить глазами. Openfire/SSO/Matrix/LiveKit пока не считать настроенными.


## 2026-12-04 — базовые пакеты установлены, OpenLDAP настроен

Все четыре sa7-install-* завершились Active=active/SubState=exited,
ExecMainStatus0. Это только базовые пакеты, не готовность мессенджеров/ВКС.
configure-directory.py выполнен успешно: dc=lab,dc=local, ou people/groups/services,
Alice/Bob/Charlie inetOrgPerson, employees groupOfNames, bind reader.
LDAPS-поиск вернул три uid/mail и result0. Пароли только root private.
При настройке -y passwordfile оказался чувствителен к завершающему LF:
ldap-admin.pw теперь записывается без перевода строки. RootDN/RootPW
задаются через SASL EXTERNAL/ldapi; hashes и пароли не печатались.
TLS-файлы /etc/ldap/sa7, каталог755, ключ root:openldap640. Служба
настроена на ldap127.0.0.1, ldaps и ldapi. Текущие снимки LDAP ещё снять
после успешной настройки; старый первый снимок settings был до неё и не сохранялся.

Скачаны/проверены публичные артефакты на Mac в
/Users/martv/Library/Caches/pnet-sa7/: Openfire5.1.2 deb (SHA354e14e...),
LiveKit1.13.11 (SHA1e9ee9...), Element1.12.36 (SHA505a513...). Они переданы
в /root/sa7-cache на хосте. До установки в гости обязательно проверить
SHA на хосте и после доставки. LiveKit Meet кэширован gitcheckout
489508e43b4a8fb6bce1137b48cd029e20d940b8 в livekit-meet там же.
Docker-кэш Mac содержит официальный Keycloak26.8.2 amd64; RepoDigest7e66a96...
совпал с сохранённой проверенной записью SA6. Docker .Id сейчас отражает
manifest. Уточнение по официальному Quay API:7e66a96... — OCI index,
75b5c435... — amd64 manifest (в старой записи SA6 он назван id),
4938c322... — действительный config digest. Docker save265109504байт
проверен: config4938... и SHA каждого распакованного слоя совпали с
rootfs.diff_ids. Это публичный образ; контейнеры пока не запускались.

main.pdf собран и визуально проверен:11страниц, без обрезанного текста.
Полные framebuffer сохранены; вёрстку с пустыми нижними областями можно
уплотнить в финальном проходе. Отчёт пока подтверждает платформы и CA,
LDAP ещё добавить по настоящим снимкам.


## 2026-12-04 — СА7 запущена, восстановлено доверие APT

Get_lab подтвердил прежние session16, nodes30–33 и связи; все четыре ВМ
запущены. Имена ОС sa7-gw/sa7-im/sa7-rtc/sa7-workstation; адреса сохранились,
cloud-init done. Предыдущие install-* прервались на TLS, целевые пакеты
не были установлены. Не считать службы сообщений/SSO/ВКС готовыми.

Причина найдена и исправлена: корневой сертификат SA7 Lab CA содержал
два basicConstraints. OpenSSL принимал его, GnuTLS возвращал trust count0
и при явном PEM -430 / Duplicate extension in X.509 certificate.
prepare-secrets.py изменён на отдельный ca-openssl.cnf без смешивания
стандартного v3_ca и -addext. repair-ca.py выполнен на PNET-хосте:
CA перевыпущен с тем же приватным ключом, serial и subject; GW/IM leaf
прошли openssl verify. CA заменён во всех четырёх гостях, update-ca-certificates
--fresh выполнен; копии /opt/sa7/tls/ca.crt у GW/IM тоже обновлены.
Старый CA только /root/sa7-private/pki/ca-before-repair.crt, не импортировать.
После исправления GnuTLS automatic/explicit count122, apt-helper реально
скачал официальный InRelease по HTTPS. TLS verification не отключалась.

Старые 4 failed unit sa7-install-{gw,im,rtc,workstation} перезапущены
через systemctl restart --no-block после исправления CA; все activating/start.
Читают /tmp/sa7-install-*.sh, логи /var/log/sa7-install-*.log. Сначала
проверить завершение и installed-статусы, не запускать дубли APT.
В install-* добавлен DPkg::Lock::Timeout180. Нынешние APT update уже
получают InRelease/Packages без ошибки сертификата.

console-access.sh применён ко всем четырём: служебный autologin labadmin
на tty1. Через VNC helper набраны реальные команды; setfont Uni2-TerminusBold24x12
использован для читаемости. img/*-platform.png и ca-duplicate-extension.png/
ca-fixed.png — реальные framebuffer, без редактирования пикселей.
main.typ заменил прежние текстовые platform-листинги снимками и содержит
разбор ошибки CA. PDF собирался; после добавления листинга CA снова собрать
и визуально проверить. LDAP configure-directory.py ещё НЕ выполнялся.


## 2026-12-04 — старые сессии закрыты, продолжение СА7

Архивация завершена. Проверенные самостоятельные образы опубликованы
для всех 16 узлов БКС4/5/6 и СА6. Сессии9/10/13/15 закрыты, проверочные
копии тоже закрыты и их временные UNL удалены. Остались только БКС7
(session14) и СА7 (16), обе на этот момент без запущенных ВМ.
БКС7 не перенастраивалась и не закрывалась. Манифесты и запуск:
/root/pnet-archives/2026-12-04/README.md на PNET-хосте; локальный указатель
/Users/martv/Documents/pnet-backups/2026-12-04/README.md.
БКС3 имеет неполный runtime-архив: полный HQ-GW и набор восстановления
(51 файл сверены SHA256), остальные четыре ВМ требуют развёртывания заново.
Старые промежуточные записи ниже не считать текущим статусом архивации.

Выгрузки БКС4/5/6 и СА6 — в stand/ соответствующих веток в
/Users/martv/Documents/code/pnet-worktrees/{bks-4,bks-5,bks-6,sa-6}.
В SA/lab7 чужие ZIP не добавлялись; коммитов/staging нет.

Для СА7 подготовлены capture.py (реальный QEMU framebuffer) и
console-access.sh (labadmin на tty1, не трогает занятую консоль).
Они пока не применены. В configure-directory.py исправлены права
/etc/ldap/sa7 после mkdir с umask077; сам сценарий тоже ещё не запускался.
Следующий шаг: проверить get_lab session16, запустить её ВМ, прочитать
состояния пакетов и старые журналы install-*. Не повторять APT вслепую.


## 2026-12-04 — архивация старых лаб перед продолжением СА7

Пользователь поручил сохранить старые стенды на PNET-хосте и закрыть их
сессии. Краткое разрешение удалить БКС1–3/очистить БКС4 затем отменено:
итог — архивировать все старые лабы, БКС7 пока оставить без изменений,
после этого проверить и продолжить СА7. Сессию БКС3 (8) успели закрыть
в период разрешённого удаления; её tmp/8 уже отсутствует. Сохранены
исходная топология, исходные образы/seed и полный проверенный образ HQ-GW;
остальные runtime-диски БКС3 не считать сохранёнными.

Архивы и инвентаризация: /root/pnet-archives/2026-12-04 на PNET-хосте.
После первых сжатых дисков сохранение ускорено до самостоятельных QCOW2
без сжатия. БКС4: unit pnet-bks4-size-fast-20261204; БКС5/6 и СА6:
pnet-remaining-fast-20261204 (уже завершён, 9 дисков). Старые units
без -fast остановлены намеренно; повторно их не запускать.
Это фоновая операция; перед повтором читать manifests и progress.log.
Сессии 11/12 БКС5 при повторном опросе и их tmp-каталоги уже отсутствовали;
их не выдавать за сохранённые полные runtime-снимки. Основная настроенная
сессия БКС5 — 10, что подтверждено журналом лабы.
Ни одну из оставшихся сессий не закрывать до завершения и проверки копий.
После каждого сохранённого диска выполняются qemu-img check,
compare с исходным диском и SHA256. Проверить права конечных директорий
образов перед публикацией (worker запускается с umask077).

БКС5/6 и СА6 опубликованы в самостоятельные образы; старые сессии10/13/15
закрыты. Проверочные копии БКС5/6 дали HTTP200 через Suricata и баннеры
FTP/SSH; копия СА6 — NFS/LDAP/Tryton/Xpra и HTTP200/TLSverify0 для трёх
веб-сервисов после прогрева. Копии штатно выключены и их сессии закрыты.
БКС4: проверены Kerio/LAN/DMZ — HTTP200/31байт; две последние ВМ ещё
архивируются, перед продолжением читать progress.log, не повторять копии.
Рабочие каталоги веток bks-4/bks-5/bks-6/sa-6 заново созданы в
/Users/martv/Documents/code/pnet-worktrees/. Выгрузки лежат в их stand/,
в SA/lab7 выгрузок старых лаб нет. Коммитов и staging нет.

По первому свежему опросу СА7 сохраняется в сессии16, все узлы остановлены
после перезапуска PNET-хоста. Пока не запускалась в этой итерации. Текущие
установки/службы ещё не проверены; продолжить после завершения архивации.

## 2026-12-04 — требования к скриншотам и тексту

Пользователь потребовал реальные скриншоты для каждой настройки и
конфигурации. Снимать по ходу работы, включать в отчёт с пояснениями;
листинги и файлы сами по себе скриншоты не заменяют. Не показывать секреты.
В тексте отчёта не указывать даты выполнения лабы и не оставлять шаблонные
обороты, самоописания ассистента и служебные заметки черновика.
Общие правила добавлены в корневой AGENTS.md. Из main.typ удалены
обещания будущих дополнений и заметка о незавершённой установке.
Это правка оформления, а не подтверждение готовности служб.
Для уже выполненных настроек адресации и подготовки ВМ ещё нужны реальные
скриншоты: в текущем main.typ есть текстовые выводы, но нет снимков этих проверок.
Перед продолжением проверить живую сессию 16 и состояние установщиков;
не запускать повторные установки на основании старого статуса.

## 2026-11-28 — начало развёртывания варианта 1

Пользователь разрешил приступить к СА7. Предыдущие лабы выключены и сохранены.
План: Ubuntu Server 24.04; GW 2 ГиБ/2 vCPU, IM 6 ГиБ/4 vCPU,
RTC 4 ГиБ/4 vCPU, отдельная WORKSTATION 3 ГиБ/2 vCPU для браузера и
Spark/Gajim. Суммарно 15 ГиБ. Выделения IM/RTC уменьшены относительно
таблицы методички; достаточность подтвердить на фактических проверках.

- EXTERNAL pnet0: 192.168.15.241–244 для GW/IM/RTC/WORKSTATION.
  SSH управления к серверам разрешать только с PNET-хоста .128.
- DMZ: 10.70.10.10 GW и 10.70.10.30 RTC.
- INTERNAL: 10.70.20.10 GW и 10.70.20.20 IM.
- Публичные имена: xmpp.lab.local, matrix.lab.local, rtc.lab.local,
  sso.lab.local. Внешним клиентам они соответствуют адресу GW .241.
- Для нативных Spark/Gajim при закрытом внешнем 5222 предусмотрен отдельный
  TLS-маршрут xmpp-tcp.lab.local:443 через nginx stream; сертификат с SAN
  для этого имени. Проверить совместимость клиентов и отразить в схеме.
- ВКС проверять внутри внешнего сегмента с WORKSTATION, не требуя маршрутов
  на Mac; три профиля браузера и синтетические тестовые медиапотоки явно
  обозначать как учебную нагрузку. Проверка реального экрана — отдельно.

Начата загрузка официального noble-server-cloudimg-amd64.img. SHA256 из
официального SHA256SUMS: 04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94.
На PNET-хосте загрузка unit sa7-cloud-image, файл /root/sa7-cache/.
Подготовлены tools/prepare-hosts.py и create-topology.py, пока не выполнены.
До проверки SHA256 не создавать базовый образ из скачанного файла.
Начат main.typ и скопирована методичка в preamble/. Службы ещё не настроены.

## 2026-11-27 — выбран вариант 1

Пользователь подтвердил вариант 1: «Базовая пара: Openfire и Synapse с единым входом».
Дальнейшую подготовку стенда и отчёта вести по этому варианту.

Методичка: `/Users/martv/Library/CloudStorage/Dropbox/obsvault/mephi/s7/basynya/sa/Лабораторная работа №7 (СА).pdf`,
вариант 1 на страницах 25–26; общие требования и исследования также обязательны.

Основной состав:

- XMPP: Openfire, клиенты Spark и Gajim.
- Matrix: Synapse с PostgreSQL, клиент Element Web.
- ВКС: LiveKit Server, сервис выдачи JWT и LiveKit Meet; три участника,
  демонстрация экрана и обмен данными по data-каналу.
- Идентификация: OpenLDAP и Keycloak; OIDC для Synapse и Openfire.
- Веб-шлюз: nginx, отдельные виртуальные хосты, TLS и перенаправление HTTP на HTTPS.

Методичка допускает вход в Openfire по паролю из каталога без OIDC,
если клиент не поддерживает XEP-0493; применение этой альтернативы
нужно обосновать в отчёте. Выбор альтернативы пока не зафиксирован.

В рамках этой записи зафиксирован только вариант. Развёртывание СА №7
не начиналось; состав ВМ, ресурсы, адреса и версии ПО ещё не утверждены.
Перед работой проверить актуальные ресурсы и сессии PNETLab.

## 2026-11-27 — повторная проверка готовности стенда

- PNETLab доступен через MCP и root SSH. На хосте 4 vCPU, около 20 ГБ RAM;
  `free -h`: available 9.0 GiB, swap used 0; свободно 131 ГБ на `/`.
  Load average: 0.72/0.50/0.42.
- Работают СА6 (4 QEMU), БКС6 (2 QEMU) и БКС7 (2 QEMU).
  СА6 выделено суммарно 9728 МиБ RAM, БКС6 и БКС7 — по 1536 МиБ.
- Сессии СА7 нет; поиск `*sa7*` среди файлов лаб на хосте также пуст.
  Образ Ubuntu 24.04 отсутствует; есть Ubuntu 22.04 и Debian 13.
- Таблица 5 методички задаёт gw/im/rtc с RAM 2/8/8 ГБ и дисками 20/40/40 ГБ.
  Сейчас памяти для одновременного запуска этой конфигурации недостаточно.
  Перед развёртыванием нужно освободить RAM или проверить уменьшенные
  выделения на учебной нагрузке. Размещение компонентов на двух ВМ разрешено.
- Отдельно предстоит подготовить Ubuntu 24.04, доступ браузера к HTTPS и
  медиапортам SFU, доверие к УЦ и реальные проверки конференции.
  Доступность самого PNET-хоста не подтверждает доступ браузера к SFU.
- Проверка была только на чтение. Узлы и сессии не останавливались;
  топология, гостевые ОС и настройки хоста не менялись.

## 2026-11-28 — сохранение и выключение предыдущих лаб

По просьбе пользователя выгрузки и записи о сохранении размещены в stand/
и AGENTS.md соответствующих лаб в рабочих каталогах веток sa-6, bks-6, bks-7:
`/Users/martv/Documents/code/pnet-worktrees/<ветка>/`. Коммитов и staging нет.
В SA/lab7 выгрузок чужих лаб нет. Отдельные резервные копии и общий указатель:
`/Users/martv/Documents/pnet-backups/2026-11-28/README.md`.

Все восемь ВМ СА6, БКС6 и БКС7 штатно выключены; сессии 15/13/14 и диски
сохранены. После временного обрыва связи подтверждена загрузка METASPLOITABLE2
с исправленным /boot, затем он снова штатно выключен. MCP показывает 0 узлов
во всех трёх сессиях, процессов QEMU нет. Все восемь qcow2 прошли qemu-img check
без исправлений и ошибок. Последний free -h: available около 18 GiB,
swap used0. Перед созданием СА7 снова проверить актуальные ресурсы.
Дополнительные холодные копии дисков не сделаны; destroy/wipe и публикация
образов не выполнялись.

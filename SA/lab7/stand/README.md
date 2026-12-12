# Стенд СА7, вариант 1

`SA7.zip` — выгрузка топологии PNETLab. Настроенные Ubuntu-диски находятся
в общей сессии СА7 (pod 16); ZIP не содержит базы, конфигурации внутри ВМ
и локальные сертификаты. Для повторной защиты открыть существующую сессию
через **Running Labs → Join**. Импорт ZIP создаёт отдельную топологию
и не восстановит состояние этих дисков.

## Внешний сегмент при одновременной работе СА8

У СА7 и СА8 пересекаются адреса на `pnet0`. Для текущих проверок четыре
внешних TAP-интерфейса сессии 16 подключены к отдельному временно́му мосту
`sa7-audit-br`; DMZ и INTERNAL не переносились. Из рабочего места в сессии
все сервисы доступны по прежним именам. Для SSH через PNET-хост использовать
`SA7_SSH_NETNS=sa7-audit` с `tools/run.py` и `tools/browser-control.py`.
У моста нет выхода во внешнюю сеть. Перезапуск ВМ через PNETLab вернёт их
внешние интерфейсы на `pnet0`: перед ним нужно устранить конфликт адресов
либо снова изолировать внешние интерфейсы СА7.

## Если ВМ остановлены

1. В существующей сессии запустить GW и IM, затем RTC и WORKSTATION.
2. На GW проверить `systemctl is-active nginx nftables`. На IM — `slapd`,
   `postgresql@16-main`, `openfire`, `synapse`, `nginx`, `nftables`;
   в Docker проверить `sa7-keycloak`. На RTC проверить `livekit`, `sa7-jwt`,
   `sa7-meet`, `nftables`. Эти службы настроены на запуск при загрузке.
3. В графическом сеансе WORKSTATION открыть Spark (Alice), Gajim (Bob)
   и `https://matrix.lab.local/`. Для ВКС открыть
   `https://rtc.lab.local/livekit/jwt/login` в трёх раздельных профилях Chrome.
   С учётными записями Alice, Bob и Charlie войти в `sa7-demo`.

## Проверки для защиты

| Сценарий | Результат |
|---|---|
| Spark ↔ Gajim через `xmpp-tcp.lab.local:443` | Текст доставляется в обе стороны |
| XMPP HTTP Upload с WORKSTATION | Gajim отправил файл в Spark; скачано 33 байта с совпадением SHA-256 |
| Meet → Element в одном профиле | Действующая сессия Keycloak не требует повторного пароля |
| Alice ↔ Bob в Element | Два сообщения, файл 57 байт; исходная и полученная SHA-256 равны |
| LiveKit: три участника, захват одного окна, data-канал | Получатель видит окно и получает проверочную строку |
| `check-livekit-token.py` на RTC | `200` для действующего JWT; `401` без JWT и по истечении срока |
| `check-livekit-cli.py` на RTC | `lk` 2.20.2 входит через GW в краткоживущую `sa7-cli-check` |
| `check-external-ports.sh` на WORKSTATION | GW:80 перенаправляет на HTTPS, TCP 5222 и TCP 7881 фильтруются |
| `check-proxy-routes.sh` на WORKSTATION | Панель Openfire закрыта через GW, BOSH и Direct TLS работают; Matrix discovery и редирект RTC отвечают |
| `check-livekit-load.py` на RTC | На временном loopback SFU получены замеры для 2, 4 и 6 участников |

Сценарии лежат в `../commands/`, подтверждения — в `../img/` и `../outputs/`.
Команды с доступом к сервисным параметрам выполняются внутри
настроенной ВМ; пароли и закрытые ключи из её файлов не экспортируются.

Для повторной установки HTTP Upload скачать официальный
[httpfileupload.jar 1.5.0](https://www.igniterealtime.org/projects/openfire/plugins/1.5.0/httpfileupload.jar),
передать его на IM как `/tmp/sa7-httpfileupload-1.5.0.jar` и выполнить
`commands/install-xmpp-upload.sh` от root. Скрипт проверяет SHA-256.
Имя `xmpp-upload.lab.local` разрешается в GW и входит в SAN его
сертификата УЦ СА7. Итоговые конфигурации GW и IM содержат маршрут
`/httpfileupload/`. Проверка выполняется сценарием
`commands/check-xmpp-upload.py` от root на WORKSTATION.

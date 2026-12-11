# БКС, лабораторная работа №8

Мониторинг безопасности, корреляция событий и реагирование на инциденты (SIEM Wazuh + Suricata + FIM + Active Response).

**Вариант 9 (зафиксирован 2026-12-09): N=3, T=75 с, W=120 с.**
Доп. проверка варианта — офлайн: в копию выгрузки с полной тройкой добавить копию C
(новый `id`, другой `agent.id`, то же время и путь); алгоритм должен выбрать только исходное C.

Условие — `preamble/Лабораторная работа №8 (БКС).pdf` (29 стр.; теория SOC/SIEM/XDR, стенд и этапы — стр. 12–24,
варианты — табл. 5 стр. 25–26, требования к отчёту — стр. 27). Преподаватель — Басыня Е. А.
Правила работы — корневой `AGENTS.md` (qemu только через `pnet-helper.py`, credы не выводить и т. д.).

## Связь с другими лабами

- **ЛР5** (`../lab5`): методичка ЛР8 §3.1 требует «безопасный контрольный запрос, соответствующий
  действующему правилу Suricata из ЛР5». Правила ЛР5 — `../lab5/configs/local.rules` (SID 1000501
  `/downloads/*.exe`, 1000502 ICMP-порог, 1000503 `/wp-admin|/phpmyadmin`); Suricata 8.0.8 из OISF PPA.
  Контрольный запрос для проверки доставки Suricata → `http://10.81.0.20/wp-admin/` (IDS-mode alert, безопасен).
- **ЛР2**: опыт с qemu-узлами Ubuntu 22.04 через helper (cloud-init вход `ubuntu`, telnet-консоль, `push`).

## Стенд (план по методичке §2.1, рис. 2, табл. 2)

Лаба `/BKS labs/BKS8.unl`, 4 узла `linux-ubuntu-server-22.04` (qemu через `pnet-helper.py add-qemu`):

| Узел | Ресурсы | Адреса | NIC → сети |
|---|---|---|---|
| SOC | 4 vCPU / 8 ГБ RAM (диск ~50 ГБ по методичке) | 10.80.0.10/24 | MGMT (+ временный DL для установки) |
| WEB | 2 vCPU / 4 ГБ | 10.80.0.20/24, 10.81.0.20/24 | MGMT, NET-B (+DL) |
| IDS | 2 vCPU / 2 ГБ | 10.80.0.40/24 (только mgmt) | NET-A (без IP), NET-B (без IP), MGMT (+DL) |
| CLIENT | 1 vCPU / 1 ГБ | 10.81.0.30/24 | NET-A |

- Сети unl: **NET-A** (CLIENT+IDS e0), **NET-B** (IDS e1+WEB e1), **MGMT** (SOC, WEB e0, IDS e2),
  **DL** — временная с облаком pnet0 для доставки пакетов (Wazuh ~1+ ГБ, Suricata, apt), после установки отсоединить.
- IDS: прозрачный Linux-мост (br0 = порты A и B, без IP), `net.ipv4.ip_forward=0` на IDS **и** WEB,
  захват Suricata на порту со стороны CLIENT (promisc, GRO/LRO off).
- NTP/UTC: chrony — WEB и IDS → SOC; CLIENT → WEB (10.81.0.20 через мост); SOC — от облака, пока жив DL
  (fallback RTC). `timedatectl` всех узлов — в отчёт.
- «Снимки ВМ» из методички → baseline `download_lab` в `stand/` (в PNETLab снапшотов гостя нет).

## Состав ПО

- SOC: Wazuh 4.14.x all-in-one (`wazuh-install.sh -a`; manager+indexer+dashboard; `vm.max_map_count`),
  jq. Версии — в отчёт; архив установщика и креды — **вне репозитория**.
- WEB: nginx (log_format soc8 → /var/log/nginx/soc8.log; ресурсы /var/www/html/soc8/{start,check};
  /opt/soc8/policy.conf), rsyslog, iptables, wazuh-agent (web-lab).
- IDS: Suricata 8.x OISF PPA + правила ЛР5 (`../lab5/configs/local.rules`), wazuh-agent (ids-lab,
  localfile eve.json json).
- SOC (manager): `local_decoder.xml` soc8-http (srcip,url); `local_rules.xml`: 100813 (/soc8/start),
  100810 (/soc8/check), **100811 level=12 frequency=3 timeframe=75** if_matched_sid 100810 + same_srcip
  + srcip 10.81.0.30, 100812 (logger soc8-op). Active Response на 100811: firewall-drop, location local,
  timeout 60, white_list SOC+админ-станция (CLIENT не в списке).

## План выполнения

0. [x] Скелет `BKS/lab8` (`new-lab.sh`), методичка в `preamble/`, этот файл.
1. [ ] Preflight: `.pnet-account` (vlad_pc), `sessions`; SSH root@100.100.57.19 — `df -h /` (нужно ~60+ ГБ),
       свободная RAM (гостям 15 ГБ: 8+4+2+1); облако pnet0.
2. [ ] Топология BKS8.unl: сети A/B/MGMT/DL, 4 qemu-узла (helper), старт, netplan-адресация, hostname,
       вход `ubuntu` (cloud-init), baseline `download_lab` → `stand/`.
3. [ ] Мост IDS + изоляция: br0 без IP, ip_forward=0 (IDS, WEB), promisc/GRO-LRO off; проверки
       `bridge link`, `ip -br a`, CLIENT→WEB ping через мост с сохранением src; chrony/UTC.
4. [ ] Установка через DL: Wazuh 4.14 на SOC (включая vm.max_map_count), nginx/rsyslog/iptables на WEB,
       Suricata 8 на IDS + правила ЛР5; отсоединить DL; доступ к панели — SSH-туннель через хост
       (`ssh -L 8443:10.80.0.10:443 root@100.100.57.19`).
5. [ ] Агенты web-lab (WEB) и ids-lab (IDS) на 10.80.0.10; порты 1514/1515 из MGMT; `agent_control -l` —
       оба Active; ID агентов записать.
6. [ ] Источники: WEB (soc8.log syslog + syscheck /opt/soc8 realtime, исходное сканирование, logger→100812);
       IDS (eve.json json). Декодер и правила на SOC; `wazuh-analysisd -t`; `wazuh-logtest` — 100811 на
       3-й строке (frequency=3); restart менеджера.
7. [ ] Этап 1 — доставка: Suricata (curl /wp-admin/ с CLIENT → eve.json alert 1000503 ↔ панель ids-lab);
       nginx (`curl /soc8/start` ↔ 100813, data.srcip/data.url); logger ↔ 100812. AR до этапа 4 отключён
       (секция не добавляется до этапа 4).
8. [ ] Этап 2 — 4 опыта табл. 3 при N=3/T=75: (а) 2 запроса <75 c → без 100811; (б) 2 с CLIENT + 1 с WEB
       → same_srcip; (в) 2 запроса, пауза 80 c, ещё 1 → вне окна; (г) 3 запроса <75 c → 100811.
       HTTP-коды, число строк nginx, границы времени; между сериями > T.
9. [ ] Этап 3 — тройка A,B,C (A → серия B → `revision=1 >> policy.conf` → C); `commands/correlate.py`
       по табл. 4 (UTC, agent+srcip, 0≤tB−tA≤75, 0≤tC−tB≤120), вывод id экземпляров; отриц. контроли:
       копия без A; на стенде C через 125 c (tC−tB=125>120 → исключена). Доп. опыт варианта 9 — офлайн
       копия с дубликатом C (новый id, другой agent.id) → выбирается исходное C.
10. [ ] Этап 4 — AR: `iptables -S` до; white_list; секция active-response; серия → блокировка;
       проверки НОВЫМИ соединениями: CLIENT fail / WEB local 200 / через 60 c снятие / CLIENT снова 200;
       `active-responses.log`; аварийный план — отключить секцию, снять только добавленное правило.
11. [ ] Этап 5 — интерпретация: две хронологии (корреляция, блокировка), задержка реакции
       t(AR)−t(100811), длительность ≈60 c; три утверждения (обращение CLIENT — подтверждено,
       изменение файла — подтверждено, причинная связь — НЕ доказана: realtime-FIM без whodata не знает
       инициатора); NAT-риски, white_list.
12. [ ] Отчёт `main.typ` (вариант 9, N=3 T=75 W=120): топология+адресация, состав моста, версии, агенты,
       NTP; источники+декодер с сопоставлением запись↔оповещение; правила+logtest; 5 опытов (ожид./факт.);
       тройка+отриц. контроли+доп. опыт; блокировка и расчёты; вывод. Без контрольных вопросов и §3.6.
       `typst compile` + визуальная проверка. Конфиги узлов руками → `configs/` (qemu export_config гостевые
       файлы не отдаёт). `download_lab` → `stand/`.

§3.6 (исследование окна W) и контрольные вопросы — **не выполняются** (решение пользователя 2026-12-09).

### Как делаем лабы (правило пользователя, 2026-12-09)

Доказательства для отчёта — **снимки экрана реального терминала**: видно, как вводится команда и её
полный результат. Шаг за шагом, снимок сразу кладётся в `img/` отчёта. Листинги в отчёте — только
конфиг-файлы. Запрещено в снимках: пайпы `| grep`, `| cut`, `cat >`, дампы в файлы и прочая шелуха,
которая выдаёт автоматизацию (только крайний случай — большой вывод, тогда `| head`). Текстовые
`outputs/` — не вместо снимков, а лишь как черновой материал. Если собранный снимок «грязный» —
переделать честно в терминале.

## Журнал

### 2026-12-09

- План составлен, вариант 9 зафиксирован (N=3, T=75, W=120). Скелет лабы создан `./new-lab.sh BKS/lab8`
  (typst init на Mac работает), методичка скопирована в `preamble/`.
- **Preflight:** аккаунт vlad_pc (сессии BKS7/SA7 пустые), хост: диск 81 ГБ свободно, RAM 19 ГБ; pnet0 =
  192.168.15.0/24 (шлюз .2, NAT). MCP pnetlab подключён в OpenCode (opencode.json), plus `tools/pnet-helper.py`.
- **Стенд создан** `/BKS labs/BKS8.unl` (сессия 17, pod 7): сети NET-A(1), NET-B(2), MGMT(3), DL(4, pnet0);
  узлы qemu `linux-ubuntu-server-22.04` (все telnet-консоли): SOC=1 (2 NIC: MGMT+DL, 8192 МБ, 4 CPU,
  диск оверлея расширен до 50 ГБ qemu-img resize + growpart cloud-init), WEB=2 (3 NIC: MGMT+NET-B+DL,
  4096 МБ, 2 CPU), IDS=3 (4 NIC: NET-A+NET-B+MGMT+DL, 2048 МБ, 2 CPU), CLIENT=4 (1 NIC: NET-A, 1024 МБ, 1 CPU).
  Вход ubuntu/student123 (user-data базового образа; hostname по умолчанию hq-fw).
- **Адресация:** SOC ens3=10.80.0.10/24, ens4(DL)=192.168.15.136; WEB ens3=10.80.0.20, ens4=10.81.0.20,
  ens5(DL)=192.168.15.137; IDS ens5=10.80.0.40, ens6(DL)=192.168.15.138; CLIENT ens3=10.81.0.30.
  Netplan 60-*.yaml, cloud-init network disabled. UTC везде.
- **Мост IDS:** br0 (ens3+ens4) без IP, stp off; `bridge link` — оба порта forwarding; ip_forward=0
  на IDS и WEB (файл 99-no-forward.conf); ethtool GRO/LRO/TSO off на ens3 + юнит offload-off.service
  (RemainAfterExit=yes). Прозрачность: tcpdump на WEB ens4 видел `10.81.0.30 > 10.81.0.20 ICMP echo request`
  и ответ (файл /tmp/cap.txt, «4 packets captured») — адреса сохраняются. Ping CLIENT→WEB 2/2.
- **Suricata 8.0.8 (OISF PPA jammy 1:8.0.8-0ubuntu2)** на IDS: `/etc/suricata/bks8.rules` (3 правила ЛР5),
  `bks8.yaml` (HOME_NET **"[10.81.0.20]"** — важно: в ЛР8 клиент и сервер в одной подсети; с HOME_NET
  10.81.0.0/24 правило не срабатывало, т.к. CLIENT попадал в $EXTERNAL_NET=!HOME_NET; af-packet блок
  ens3 promisc: true), юнит `bks8-suricata.service` (--af-packet=ens3 -k none, -l /var/log/suricata).
  Контрольный запрос CLIENT→/wp-admin/ дал alert SID 1000503 в eve.json (in_iface=ens3, src 10.81.0.30,
  dst 10.81.0.20, 404 от nginx — событие есть). ens3 promiscuity=3, flags 0x1303 (PROMISC).
- **NTP:** SOC chrony 4.2 (allow 10.80.0.0/24, local orphan; сам синхронизирован с интернет-пула через DL),
  WEB и IDS chrony → server 10.80.0.10 (пулы отключены), CLIENT systemd-timesyncd → 10.81.0.20
  (NTPSynchronized=yes). Все узлы UTC.
- **WEB §2.3:** /var/www/html/soc8/{start,check}, /opt/soc8/policy.conf (revision=0), nginx+rsyslog enabled;
  /etc/nginx/conf.d/soc8.conf: log_format soc8 'SOC8 peer=$remote_addr uri=$uri'; access_log
  /var/log/nginx/soc8.log soc8; nginx -t ok, reload ok.
- **Wazuh 4.14.11** (`wazuh-install.sh -a`, vm.max_map_count=262144 через 99-wazuh-mapcount.conf):
  установка идёт в фоне (/tmp/wazuh-install.log), агент registrazia — через SSH-команды эквивалентно
  «Deploy new agent» (WAZUH_MANAGER=10.80.0.10). Креды установщика — на SOC в wazuh-install-files/,
  в отчёт не включать.
- **SSH-доступ для настройки:** с Mac `ssh -J root@100.100.57.19 ubuntu@192.168.15.136/.137/.138`
  (ключ добавлен на SOC/WEB/IDS через консоль). CLIENT без DL — только консоль (curl предустановлен).
- **Консоли через MCP:** вывод медленно отрисовывается — команды давать в том же вызове read_console
  (type+read одним туннелем), длинные выводы — через файлы на ВМ; send_console отдельным вызовом
  часто «теряет» вывод на экране.
- Baseline `download_lab` → `stand/pnetlab_export-20261209-163641.zip` (до установок ПО).

### 2026-12-09 (вечер) — этапы 1–4 выполнены

- **Wazuh 4.14.11 установлен** (log `/tmp/wazuh-install.log`, креды в wazuh-install-files/ на SOC, vm.max_map_count=262144).
  Агенты: **001 web-lab** (WEB), **002 ids-lab** (IDS), оба Active (`agent_control -l`). В ossec.conf WEB: localfile
  soc8.log (syslog) + syscheck `<directories realtime="yes" check_all="yes">/opt/soc8</directories>`; системные события
  агент читает из **journald** (дефолт localfile journald). IDS: localfile /var/log/suricata/eve.json (json).
  Исходное сканирование FIM закончилось 16:43:24 UTC.
- **Suricata:** HOME_NET=`[10.81.0.20]` (важно: в ЛР8 клиент и сервер в одной подсети — с /24 правило
  не срабатывало); af-packet ens3 promisc. Контрольный запрос CLIENT→/wp-admin/ → alert SID 1000503 в
  fast.log/eve.json → Wazuh rule **86601** (groups ids,suricata) на ids-lab (17:18:06 UTC).
- **Декодер+правила** на SOC (`local_decoder.xml`, `local_rules.xml` — копии в configs/), analysisd -t ok.
  wazuh-logtest: 100811 на 3-й строке, /soc8/start → 100813 (`outputs/soc-logtest.txt`).
- **Этап 1:** 100813 (17:10:18, srcip 10.81.0.30, url /soc8/start), 100812 (17:11:01, logger journald),
  suricata 86601 — все в alerts.json. Кадры: stage1-*.png.
- **Этап 2 (17:19–17:28 UTC):** опыт 1 — 2×100810 (17:19:03), без 100811; опыт 2 — 2×100810 (CLIENT
  17:21:31) + 100810 с 10.81.0.20 (WEB, 17:21:41), без 100811 (same_srcip); опыт 3 — 2×100810 (17:24:01),
  третий на 90-й с (17:25:31) — вне окна, без 100811; опыт 4 — 3×100810 (17:27:59.455–458) →
  **100811 17:27:59.458** id 1796837279.2666634. Все ожидания совпали.
- **Этап 3:** тройка A id 1796837383.2672382 (100813, 17:29:43.498) → B id 1796837391.2674411 (100811,
  17:29:51.507, tB−tA=8.009 c) → C id 1796837420.2676049 (FIM modified /opt/soc8/policy.conf, 17:30:20.009,
  tC−tB=28.502 c; md5 9464b8…→32bf31…, sha256 aed680…→6b2d11…). Отриц. контроль 1 (без A) — «тройка не
  найдена»; контроль 2 (C через 125 с, 17:34:55) — исключена; доп. опыт варианта 9 — дубль C (id
  9990000001.0000001, agent.id 777) игнорируется, выбран исходный C (`outputs/stage3-*.txt`,
  `commands/correlate.py`).
- **Этап 4:** white_list дополнен (10.80.0.10, 10.80.0.40, 192.168.15.0/24; дефолт 127.x оставлен),
  `<active-response>` firewall-drop location=local rules_id=100811 timeout=60 (в конце ossec.conf SOC,
  бэкап ossec.conf.bak-ar). Цикл: 100811 18:10:05.962 → firewall-drop add 18:10:06 → iptables
  INPUT/FORWARD DROP для 10.81.0.30 (`outputs/stage4-iptables-during.txt`) → CLIENT curl timeout
  (28) 18:10:44 (консоль CLIENT — SSH до CLIENT при блокировке рвётся: возвратный трафик 10.81.0.30
  попадает под INPUT DROP на WEB — учитывать!) → WEB local curl 200 (внутри окна 18:14:24 на цикле
  18:14:04–18:15:05) → delete 18:11:06 / 18:15:05 (=60 с) → CLIENT 200 (18:12:25).
  Задержка реакции < 1 с (alert 18:14:04.067 → AR Started 18:14:04). Журнал — `outputs/stage4-active-responses.txt`.
- **Инструментальные заметки:** sudo ВИСНЕТ в pty-сессиях ВМ (работает только неинтерактивный ssh и
  реальная консоль узла); длинные/тихие команды в pty — опция idle; CLIENT доступен по цепочке
  `ssh -J root@100.100.57.19,ubuntu@192.168.15.137 ubuntu@10.81.0.30` (ключ root@host добавлен в WEB,
  ключ ubuntu@web — в CLIENT; у CLIENT свой ключ от Mac в authorized_keys). Веб-консоли узлов рендерятся
  с задержкой/очисткой — для снимков использовать term.py (pyte), для sudo-команд — консоль MCP.
- **Канал DL:** использовался для установки пакетов и доступа к панели (192.168.15.136:443, туннель
  `ssh -L 8443:192.168.15.136:443 root@100.100.57.19`). **Отсоединён 2026-12-09 ~19:02 UTC**: узлы
  остановлены, сеть DL удалена (networks/delete id 4), netplan очищен (SOC 60-soc.yaml без ens4,
  WEB без ens5, IDS без ens6), sshpass удалён с WEB, узлы запущены заново. Проверка после отсоединения:
  CLIENT curl /soc8/start → 200 (19:02:54 UTC), время CLIENT UTC синхронизировано (timesyncd → WEB).
  Топология лабы теперь точно по п. 2.1 методички: 4 узла, 3 сети (NET-A, NET-B, MGMT).
  SSH-доступ к узлам (root@host → 192.168.15.x) после отсоединения DL **не работает** — только консоли
  PNETLab (telnet-прокси через MCP) и для SOC-консоли sudo работает в самой консоли узла.
- Требовалось от пользователя: скриншоты панели и топологии — **сделаны автоматически** 2026-12-09
  (headless Chromium через туннель к панели: panel-*.png; схема — img/topology.svg отрисована по
  данным get_lab). Панель: интервал Last 24 hours включает все эксперименты.

### 2026-12-10 — сверка отчёта с методичкой и артефактами

- По сохранённым оповещениям в опыте на порог третьему запросу соответствует 100811, а двум
  первым — 100810. Пауза опыта 3 составила около 90 с вместо 80 с; в контроле FIM метки
  B и C разошлись на 157,788 с вместо 125 с. Оба опыта подтвердили исключение за пределами окна.
- Реакция: `add` и `delete` для первого цикла в 18:10:05 и 18:11:06 UTC; для второго — в
  18:14:04 и 18:15:05. В каждом журнал даёт 61 с при тайм-ауте 60 с. CLIENT проверен в первом
  цикле, локальный WEB — во втором. Метки оповещения и `add` совпадают до секунды; точное
  время установки DROP и погрешность часов не измерены.
- `agent_control -l` показывает Active и `IP: any`; фактические адреса TCP-соединений
  и ограничение портов нужно подтвердить отдельно. На сохранённом снимке у br0 есть IPv6
  link-local, хотя IPv4 отсутствует. `soc-chrony.png` показывает справку `less`, а не `chronyc`.
- В отчёт включены только пригодные кадры панели и прямые снимки консоли. Терминальные
  реконструкции и искажённые кадры оставлены среди старых артефактов, без ссылок в отчёте.
  Какие проверки нужно повторить на стенде, перечислено в `main.typ`; стенд при сверке не менялся.

### 2026-12-10 — повторные проверки на стенде

- Сессия 17, pod 7: четыре узла работают; выгрузка повторно сверена, связи NET-A, NET-B и
  MGMT без изменений. Рисунок 1 перерисован по живой топологии.
- На IDS сохранён `61-ids-bridge.yaml`: после `netplan apply` у br0 нет IPv4 и IPv6 link-local.
  ens3/ens4 в forwarding, ens5 — в MGMT. Захват на ens3 показывает обе стороны ICMP,
  promiscuity 3 и GRO/LRO/TSO off подтверждены. Все узлы UTC, SOC использует локальный
  chrony stratum 8, WEB/IDS синхронизируются с SOC, CLIENT с WEB.
- На SOC добавлен постоянный `bks8-wazuh-ingress.service`: 1514/1515 разрешены с ens3 из
  10.80.0.0/24. Проверка из MGMT успешна, с loopback соединения истекают по тайм-ауту,
  счётчик DROP растёт. `ss` и `agent_control` подтвердили два активных подключения из MGMT.
- Повтор с паузой 80 с: три 100810, 100811 нет; между второй и третьей метками менеджера
  80,100 с. Запоздалое изменение policy.conf запланировано на B + 125 с; метки разошлись
  на 125,073 с, `correlate.py` не нашёл тройки. Настройка Active Response после работы
  возвращена, оба агента подключились.
- EVE и 86601 сверены по `flow_id` 1276859498292408, SID 1000503, ens3 и паре адресов;
  nginx и journald сопоставлены с 100813 и 100812. Новые выгрузки событий и кадры —
  `outputs/review-stage*.jsonl` и `img/review-*.png`.
- Полный цикл Active Response переснят: 100811 `1796882707.337506` в 06:05:07.219 UTC;
  CLIENT — тайм-аут в 06:05:22, WEB — DROP виден в 06:05:31 и локальный HTTP 200 в 06:05:32.
  `delete` в 06:06:08, фильтр исходный в 06:06:12, CLIENT снова HTTP 200 в 06:06:16.
  В финале Active Response включён, оба агента Active, временный доступ с хоста удалён.

### 2026-12-12 — ревью варианта 9

- Через Join подтверждён доступ `micha_pc` к `/BKS labs/BKS8.unl`, сессия 17, pod 7.
  SOC, WEB, IDS и CLIENT запущены, сети NET-A, NET-B и MGMT и ресурсы узлов соответствуют схеме.
  MCP отклонил выполнение команд внутри ВМ, поэтому актуальное состояние служб и фильтров
  по этому ревью не подтверждено.
- `correlate.py` повторно проверен на пяти сохранённых выгрузках: исходная тройка и она же
  после добавления дубля C, пустой результат без A и в обеих сериях с запоздалым C.
  `main.typ` успешно собран во временный PDF. Снимки ВМ до исходных опытов отсутствуют
  по материалам предыдущей сверки. Конфигурация стенда и текст отчёта не изменялись.

### 2026-12-12 — закрытие замечаний ревью

- Через MCP проверены живые ВМ: на SOC активны Manager, Indexer, Dashboard, Filebeat и
  фильтр портов. `agent_control` показывает `001` и `002` Active, `ss` — соединения с
  10.80.0.20 и 10.80.0.40. С обоих узлов доступны TCP/1514 и TCP/1515; фильтр SOC
  ограничивает оба порта сетью MGMT. При проверке с loopback оба соединения истекли по
  тайм-ауту, счётчик DROP вырос с 3 до 7. WEB и IDS обслуживают свои источники, у WEB
  только исходные политики iptables. CLIENT получил HTTP 200 в 23:22:53 UTC 11 декабря.
- Запрос к Dashboard из консоли IDS получил HTTP 302 и шёл с 10.80.0.40. Вход в панель
  по SSH-туннелю с выходом через IDS получил HTTP 200 на запрос аутентификации. Адрес 10.80.0.40
  уже входит в `white_list`. Упоминание подсети DL оставлено для первоначального доступа.
- Из Wazuh Indexer получены идентификаторы документов и поля точных экземпляров Suricata
  и FIM (`outputs/review-indexed-events.jsonl`); они связаны с рисунками в `main.typ`.
  В отчёт также добавлены ссылки на записи A/B/C, `add` и `delete` в исходных выгрузках.
- В Discover сняты карточки Suricata и FIM (`img/confirm-index-*.png`), ими заменены сводки
  в отчёте. Временный адрес на мосту MGMT удалён при закрытии туннеля, сессия 17 оставлена рабочей.

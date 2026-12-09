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

## Журнал

### 2026-12-09

- План составлен, вариант 9 зафиксирован (N=3, T=75, W=120). Скелет лабы создан `./new-lab.sh BKS/lab8`
  (typst init на Mac работает), методичка скопирована в `preamble/`. Preflight — в следующей записи.

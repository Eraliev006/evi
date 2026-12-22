# DEPLOY-1: Self-hosted Deployment

Статус: planned. Deployment не начат. План не подтверждает production readiness.
Цель: воспроизводимый запуск Server, Auth, PostgreSQL и Ollama на Linux с HTTPS и подключением SwiftUI. Реализация задач — отдельная работа пользователя. Версии и команды проверять по официальной документации перед реализацией.

| Порядок / задача | Зависимости | Acceptance criteria |
|---|---|---|
| 01 Inventory и границы | — | Записаны Linux/CPU/RAM/disk, GPU/VRAM и drivers, архитектура, свободные ресурсы, домены/DNS, доступные порты и backup destination; выбраны private/public exposure, модель Ollama и бюджет ресурсов; секреты не записаны; SSH-доступ проверяет пользователь |
| 02 Deployment design | 01 | Согласованы topology, домены Auth/API, trust boundary, внутренние URL, persistent volumes, UID и права; PostgreSQL/Ollama не публикуются; определён доступ Swagger/models |
| 03 Docker images | 02 | Воспроизводимые multi-stage images Server/Auth с lockfile, без dev secrets и локальных stores; non-root process; production entrypoint/build и shutdown проверены локально |
| 04 Compose и PostgreSQL | 03 | Compose config валиден с placeholders; healthchecks, private network, volumes, restart/resource policy; отдельные DB users/права и базы согласованы; restart сохраняет данные |
| 05 Миграции и recovery | 04 | Обе цепочки миграций проходят на пустых DB и повторно безопасны; migration job выполняется до приложения; backup/restore проверен в изолированной DB; rollback приложения совместим со schema либо описан restore |
| 06 Ollama | 04 | Выбран GPU/CPU runtime, модель загружается в volume; приватный endpoint доступен Server; memory/context/timeouts/parallelism ограничены; restart сохраняет модель; smoke generation проходит |
| 07 Auth и security gate | 05 | SMTP delivery/login/logout/expiry и ownership проверены; OTP/request/body/concurrency limits и trusted proxy согласованы и проверены; логи редактируют токены/коды; secrets вне Git/images; Swagger/models policy выполнена; DB/Ollama закрыты firewall |
| 08 HTTPS ingress | 02,07 | DNS и reverse proxy настроены; валидный TLS и renewal проверены; HTTP redirect; только согласованные порты доступны; timeout/size limits подходят generation; внутренний Auth URL не идёт через public ingress |
| 09 SwiftUI connection | 06,08 | iPhone и macOS работают с HTTPS Auth/API без отключения TLS validation; login/relaunch/send/retry/logout/401 и недоступность Auth проверены; смена endpoint очищает session; отсутствие history restoration явно отражено |
| 10 Operations | 05,06,08 | Health/readiness, disk alerts и redacted logs проверены; backup schedule/retention и restore drill задокументированы; update/rollback/runbook с image versions готовы |
| 11 Release rehearsal | 09,10 | На staging или изолированном окружении пройдены clean install, migration, restart, restore и client smoke; результаты/ограничения записаны; пользователь отдельно разрешает production rollout |

Первая задача: DEPLOY-1.01 — собрать inventory без изменений на сервере. Результат: таблица параметров и список неизвестных, затем согласование topology. Для эпика рекомендуется новая сессия.

# TaskSpace

- [Паспорт проекта](PROJECT.md)
- [Требования безопасности](security-requirements.md)
- [Модель угроз](threat-model.md)
- [Проектные решения безопасности](security-design.md)
- [Вклад участников](CONTRIBUTIONS.md)
- [Использование генеративного ИИ](AI_USAGE.md)

API: вход, сессии, просмотр и создание задач своей команды, сдача, возврат и принятие результата, SQLite и интеграционные тесты. Минимальный React-клиент входит в M2: вход, список задач, история, сдача и решение; безопасный вывод текста и обработка 409 проверяются DOM-тестами.

Для запуска нужен .NET SDK 10. Из корня репозитория:

```bash
dotnet restore
dotnet build
dotnet test
dotnet run --project src/TaskSpace.Api
```

API запускается на `http://127.0.0.1:5080`. Проверка: `curl http://127.0.0.1:5080/health` возвращает `{"status":"ok"}`. Учебные аккаунты и примеры запросов — в [инструкции запуска](PROJECT.md#10-локальный-запуск). Запросы для HTTP-клиента IDE — в [TaskSpace.http](TaskSpace.http).

## Проверки M2

```bash
dotnet test --logger "trx;LogFileName=m2.trx"
bash scripts/smoke.sh
```

Каждый тест создаёт отдельную чистую SQLite-базу и удаляет её после выполнения. Smoke сам запускает настоящий HTTP-сервер, создаёт задачу, сдачу и решение, останавливает процесс и запускает его с той же базой. Отдельный сервер и удаление рабочей базы не нужны. Требуется .NET SDK 10; первый запуск скачивает NuGet-пакеты.

[Условия, запросы и результаты](docs/M2_CHECKS.md). TRX сохраняется в `tests/TaskSpace.Api.Tests/TestResults/`. Ненулевой код завершения означает ошибку проверки.

Сдача: `POST /api/tasks/{id}/submissions` с `{"text":"Результат","expectedVersion":1}` под сессией исполнителя. Решение: `POST /api/tasks/{id}/decisions` с `{"submissionId":1,"kind":"Returned","remark":"Доработать","expectedVersion":2}` под сессией автора. Для принятия используется `kind: "Accepted"`. После `409` нужно перечитать `GET /api/tasks/{id}` и заново выбрать действие; автоматически повторять старое решение нельзя.

В ограниченном окружении macOS при зависании запуска используйте `DOTNET_USE_POLLING_FILE_WATCHER=1 dotnet test`; smoke задаёт эту переменную сам.

## React-клиент

Нужен Node.js 22.22+ или 24.15+ (проверено на 24.19): этого требуют jsdom и его зависимости для тестов; на 22.14 тесты проходят, но npm выводит предупреждения EBADENGINE. В отдельных терминалах из корня репозитория:

```bash
dotnet run --project src/TaskSpace.Api
npm --prefix web ci
npm --prefix web run dev
```

Откройте `http://localhost:5173`. API по умолчанию — `http://127.0.0.1:5080`; другой адрес можно задать через `VITE_API_URL`. Адрес клиента должен совпадать с `Cors:AllowedOrigin` сервера. Учебные аккаунты: alice/bob для команды A, dave/erin для B; пароль `Study123!`. Alice принимает или возвращает, Bob сдаёт. Создание задач доступно через API.

```bash
npm --prefix web test
npm --prefix web run build
```

Токен хранится только в состоянии React и передаётся через bearer; после перезагрузки страницы требуется вход. Выход очищает локальное состояние, но не отзывает серверную сессию: endpoint отзыва пока отсутствует. Текст отображается через JSX. При `409` клиент перечитывает задачу и предлагает ручное повторение; решение автоматически не повторяется. [Проверки React](docs/M2_WEB_CHECKS.md).

## Проверки M3

```bash
dotnet test --filter "FullyQualifiedName~WorkflowTransitionTests"
bash scripts/m3-counterexample.sh   # при запущенном API
```

Таблица переходов, условное обновление по версии, контрпример R1/R2, конкурентные решения и откат при сбое вставки истории: [M3_CHECKS](docs/M3_CHECKS.md).

## S07: контроль доступа

[Правило, механизм и результаты](CONTRIBUTIONS.md#s07--контроль-доступа-m1):
изоляция команд и истории, проверка ролей и сохранение данных после отказа.

```bash
dotnet test --filter FullyQualifiedName~AccessControlEvidenceTests --logger 'console;verbosity=detailed'
```

## S08: сборка и стенд

Нужны Docker с Linux-контейнерами и Compose. Из корня проекта:

```bash
docker compose up --build --wait
curl http://127.0.0.1:5080/health
```

Ответ — `{"status":"ok"}`. Для остановки: `docker compose down`.
База остаётся в томе `taskspace-data`; команда `docker compose down --volumes` удаляет её.
React запускается отдельно, как описано выше.

Если нужно поменять порт или адрес клиента, скопируйте `.env.example` в `.env`,
измените `APP_PORT` или `WEB_ORIGIN` и повторите команду запуска.
После смены порта API задайте клиенту соответствующий `VITE_API_URL`.
`.env` не попадает в Git и образ.

[GitHub Actions](.github/workflows/ci.yml) собирает API и React и запускает тесты.
В артефакте `test-results` сохраняются отчёты тестов и `commit.txt` с проверенным коммитом.
[Результаты S08](CONTRIBUTIONS.md#s08--сборка-тесты-и-стенд).
[S09: результаты SAST и проверки секретов](docs/S09_SECURITY_SCAN.md).
[Результаты S11: зависимости и контейнерный образ](docs/S11_DEPENDENCY_SCAN.md).

## S12 — динамическая проверка

[Пассивный DAST TaskSpace](docs/S12_DAST.md) описывает стенд, два прохода ZAP и повторную проверку. [Реестр находок и решений](docs/FINDINGS_REGISTER.md) связывает результаты S09, S11 и S12.

## S13 — подготовка решения о выпуске

[Черновик решения и критерий допуска](docs/RELEASE_DECISION.md) · [Индекс свидетельств и воспроизведение](docs/EVIDENCE_INDEX.md) · [Единый реестр](docs/FINDINGS_REGISTER.md#триаж-s13).

## ЕК3 — защита выпуска

[Текущее решение и условия G-01–G-04](docs/RELEASE_DECISION.md) · [Команды воспроизведения и контрпример для защиты](docs/EVIDENCE_INDEX.md) · [Риски и владельцы](docs/FINDINGS_REGISTER.md) · [Личный вклад](CONTRIBUTIONS.md) · [Использование ИИ](AI_USAGE.md).

Версию сдачи определяет полный SHA, переданный преподавателю. Для этого SHA проверить артефакты сборки и тестов, CodeQL и проверки образа. Передать URL и SHA за 48 часов до защиты. Для проверенного кандидата `ebf5f6d` G-03 выполнено. По G-02 открыт разбор применимости находки ASP.NET Core. Текущий итог — отказ от выпуска. [Архивы прогона и результаты](docs/EVIDENCE_INDEX.md).

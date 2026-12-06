# S13 — индекс свидетельств TaskSpace

Снимок — `576570f9060589c400d3e5e7ddc528b2b952bb4f`. [Решение и критерий](RELEASE_DECISION.md) · [Реестр](FINDINGS_REGISTER.md). Ссылки на Actions ведут к запускам события push для этого коммита. Артефакты CI требуют входа в GitHub и имеют срок хранения; контрольные суммы и итоговые наблюдения приведены в [локальной сводке](evidence/s13/ci-summary.md).

## Защитные свойства

| ID и условие | Цепочка | Результат и граница |
| --- | --- | --- |
| E-01 → G-01 | T-01–T-03 → SR-01–04/09 → D-01/D-02 → [серверная сессия](../src/TaskSpace.Api/Services/SessionAuthenticationHandler.cs), [граница команды](../src/TaskSpace.Api/Services/TeamAccessService.cs) → [AuthenticationTests](../tests/TaskSpace.Api.Tests/AuthenticationTests.cs) и [AccessControlEvidenceTests](../tests/TaskSpace.Api.Tests/AccessControlEvidenceTests.cs). | [CI, test-results](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816848#artifacts), 113/113. Сессия требуется, чужой объект и его история недоступны, отказы не меняют данные. |
| E-02 → G-01 | T-04–T-06 → SR-05–08/10 → D-03/D-04 → [переходы](../src/TaskSpace.Api/Services/TaskWorkflow.cs), [транзакция](../src/TaskSpace.Api/Services/WorkflowService.cs) → [WorkflowTransitionTests](../tests/TaskSpace.Api.Tests/WorkflowTransitionTests.cs). T-07 → SR-11 → D-05 → [DOM-проверки React](M2_WEB_CHECKS.md). | [CI, test-results](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816848#artifacts), 113/113 API и 6/6 React. Проверены роли, старые версии, конкуренция, откат и безопасный вывод текста. DOM-тест использует HTTP-фикстуру. |
| E-03 → G-01, G-02, ограничение G-03 | T-02 → SR-03 → D-02; S12-01 → [отключение Server](../src/TaskSpace.Api/Program.cs) → DAST на снимке. | [Прямые запросы и метаданные](evidence/s13/dast/run-info.json), [анонимный проход](evidence/s13/dast/anonymous.json), [аутентифицированный проход](evidence/s13/dast/authenticated.json). Своя задача 401/200, чужая 404, `Server` отсутствует, `nosniff` присутствует. 0 сигналов в обоих проходах. Объект проверки — локальная DLL, а не amd64-образ. |

## Автоматизированные проверки

| ID и условие | Источник и объект | Итог |
| --- | --- | --- |
| E-04 → G-02 | S09-01 → [CodeQL C#, артефакт SARIF](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816807#artifacts), API на снимке. | 0 результатов и 0 уведомлений уровня error. Ограничения Semgrep S09 остаются историческими. |
| E-05 → G-02 | S09-02 / F-13-01 → Gitleaks 8.30.1, история до снимка, [проверка совпадений](evidence/s13/ci-summary.md#поиск-секретов). | Из 2 сигналов оба подтверждены как контрольные суммы файлов. |
| E-06 → G-02 | S11-01/02 → Trivy SCA по NuGet/npm lock-файлам с dev-зависимостями и Syft SBOM образа. [Отчёты CI](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816780#artifacts). | SCA — 0 сигналов, SBOM — 3765 компонентов образа API. React собирается отдельно. |
| E-07 → G-02, G-03 | S11-03 / F-13-02 → [Trivy и run-info](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816780#artifacts), Linux amd64 и Image ID из решения. | 58 Medium и 5 Low, 0 High/Critical. Сборка и сканирование подтверждены. Результат HTTP-проверки именно этого образа отсутствует. |

## Воспроизведение

1. В отдельной рабочей копии открыть указанную версию, сверить `git rev-parse HEAD` и `git status --short`. Для сборки нужны .NET SDK по `global.json`, Node по [workflow](../.github/workflows/ci.yml) и чистые тестовые данные проекта.
2. Выполнить `dotnet restore TaskSpace.slnx --locked-mode`, `dotnet build TaskSpace.slnx -c Release --no-restore` и `dotnet test TaskSpace.slnx -c Release --no-build --logger "trx;LogFileName=s13.trx"`. Ожидается 113 прошедших тестов. Выполнить `npm --prefix web ci`, `npm --prefix web test`, `npm --prefix web run build`; ожидаются 6 тестов и успешная сборка.
3. Для прямого DAST использовать [инструкцию S12](S12_DAST.md#как-повторить) на Windows с Java и ZAP 2.17.1. Скрипт создаёт временную SQLite, пишет три JSON в указанный каталог и не выводит токен в отчёт.
4. Для проверки G-03 нужен Docker Linux/amd64. В отдельном Compose-проекте запустить API на тестовом томе по [README](../README.md#s08-сборка-и-стенд). Сверить ID запущенного образа командой `docker inspect --format '{{.Image}}' <container>`. Проверить `/health` и [учебные HTTP-запросы](../TaskSpace.http). Если нужный образ пришлось пересобрать, выполнить `bash scripts/s11-scan.sh` на Linux/amd64, сверить `run-info.txt` и через временный override Compose указать для сервиса `api` образ `taskspace:s11-scan`. Запустить с `--no-build --wait` и сверить ID контейнера с отчётом Trivy и SBOM.

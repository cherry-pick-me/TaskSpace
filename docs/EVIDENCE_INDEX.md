# ЕК3 — индекс свидетельств TaskSpace

**Кандидат f876b1919d05f0483da886facd9340618f4cf629.** [Архив проверки нового образа](evidence/ek3/f876b19/s11-security-reports.zip), SHA-256 `c4acd6e5fc4d25a06586ace08027761b0f2532f9dfc794f50eaedd059a284e59`. Предоставленные командой запуски: [48631322167](https://github.com/cherry-pick-me/TaskSpace/actions/runs/48631322167), [48631320940](https://github.com/cherry-pick-me/TaskSpace/actions/runs/48631320940), [48631321003](https://github.com/cherry-pick-me/TaskSpace/actions/runs/48631321003).

| Свойство | Что открыть и сверить |
| --- | --- |
| Исправление рантайма и операционной системы | В image.cdx.json оба рантайма версии 10.0.16, всего 3765 компонентов. В image-review.json отсутствуют все 29 прежних исправимых записей. Сопоставление image-scan.json двух кандидатов по пакету и CVE даёт 29 исчезнувших пар, 45 сохранившихся и 0 новых. |
| Проверка именно поставляемого образа | В run-info.txt и compose-runtime.txt указан SHA кандидата. Image ID совпадает с Metadata.ImageID в image-scan.json. Конфигурация и отдельный том сохранены, фактические ответы 200/401/200. |
| Доступ на обновлённом HTTP-стеке | dast-http.txt: здоровье 200, задача без токена 401, своя задача 200, чужая 404. Пассивный ZAP 2.17.1, dast-alerts.json пуст. |
| Секреты и зависимости | gitleaks-history.json содержит три известных совпадения. Повторный запуск ek3-review-hashes.py на этом файле подтвердил все три хеша. В source-sca.json 0 уязвимостей. |
| Автотесты и CodeQL | Локальные test-results.zip и codeql-csharp-sarif.zip относятся к предыдущей подборке. Команда `git diff ebf5f6d f876b19 -- src web tests global.json TaskSpace.slnx .github/workflows/ci.yml .github/workflows/codeql.yml` даёт пустой diff. Для этих объектов использованы прежние результаты ниже. Они не подтверждают повтор полного набора внутри нового контейнера. |

## Предыдущий кандидат ebf5f6d

Проверенный кандидат — `ebf5f6d7a77d20716b34fdcefbbf175db57d4f1a`. Архивы ниже сохранены в репозитории в исходном виде. Ссылки команды на запуски от 10 декабря: [48626506366](https://github.com/cherry-pick-me/TaskSpace/actions/runs/48626506366), [48626506368](https://github.com/cherry-pick-me/TaskSpace/actions/runs/48626506368), [48626506476](https://github.com/cherry-pick-me/TaskSpace/actions/runs/48626506476).

| Свидетельство | Файл и проверенный результат |
| --- | --- |
| E-01, E-02 · [тесты](evidence/ek3/test-results.zip) | `commit.txt` содержит SHA кандидата. В `taskspace.trx` прошли 113/113, в `web.xml` — 6/6. В отдельном `r1-r2.trx` прошёл тест устаревшего решения R1 после повторной сдачи R2. |
| E-03 · [пассивный DAST](evidence/s13/dast/run-info.json) | Результат перенесён с `576570f`: git diff между версиями пуст для src, web, tests, Dockerfile и compose.yaml. DAST проверял непосредственно запущенный API. Граница контейнера отдельно проверена в E-07. |
| E-04 · [CodeQL](evidence/ek3/codeql-csharp-sarif.zip) | В `csharp.sarif` анализ завершился успешно, 0 результатов и 0 уведомлений об ошибках. Внутри SARIF отсутствует поле versionControlProvenance. Привязка опирается на комплект запуска, предоставленный командой. |
| E-05, E-06 · [поиск секретов, SCA и SBOM](evidence/ek3/s11-security-reports.zip) | Все три записи Gitleaks сверены по коммиту, файлу, строке и SHA-256 соответствующего authenticated.json (S12 до/после и S13). В source-sca.json 0 уязвимостей, в image.cdx.json 3765 компонентов. |
| E-07 · [сканирование и запуск](evidence/ek3/s11-security-reports.zip) | run-info.txt, image-scan.json и compose-runtime.txt указывают один Image ID. В отчёте Trivy 6 High, 63 Medium, 5 Low и 0 Critical. Конфигурация Compose сохранена в compose-config.yaml. Протокол содержит UID 1654, отдельный том, loopback, ответы 200/401/200 и completed=yes. |

## Исторический индекс S13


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

## ЕК3 — проверка кандидата и показ на защите

Из чистого checkout сдаваемого SHA на Linux/amd64 с Docker Compose, curl и jq выполнить:

```bash
bash scripts/s11-scan.sh
bash scripts/ek3-compose.sh
```

Эти же шаги запускает [workflow проверки образа](../.github/workflows/s11-security.yml). В артефакте `s11-security-reports` сопоставить `run-info.txt`, `image-scan.json` и `compose-runtime.txt`. Должны совпасть Image ID и версия исходников с проверяемым снимком. В протоколе запуска ожидаются loopback, отдельный том, ненулевой UID, ответы 200/401/200 и завершающее `completed=yes`. Рядом сохраняется фактическая конфигурация Compose. Наличие скрипта само по себе оставляет G-03 открытым. Результат поиска секретов в истории — `gitleaks-history.json` из того же запуска.

**Контрпример для E-02.** Когда автор возвращает первую сдачу и получает вторую, статус снова InReview. Успешный штатный цикл совместим с ошибочной реализацией, которая проверяет один статус. В адресном тесте старая вкладка отправляет решение по R1. Тест отдельно сочетает R1 с текущей версией и R2 со старой версией. Ожидаются 409 и одинаковые снимки БД. Допустимое принятие R2 даёт версию 5, после перезапуска сохраняются обе сдачи и решения. Это уточняет G-01: отказ должен сохранить историю даже при совпадении статуса.

```bash
dotnet test tests/TaskSpace.Api.Tests --filter FullyQualifiedName~Stale_R1_decision_after_return_and_R2_is_rejected_and_history_survives_restart
```

[Тест](../tests/TaskSpace.Api.Tests/WorkflowTransitionTests.cs) · [Результат Passed в полном TRX S07](evidence/s07/full.trx). Для сдаваемого SHA фактический результат сверять по одноимённому тесту в адресном r1-r2.trx и полном taskspace.trx соответствующего запуска CI. Для двухминутной демонстрации заранее собрать проект и выполнить команду с `-c Release --no-build` после Release-сборки.

**Замечание ЕК1 о сходстве векторов.** 23 октября M2 (Git-автор z.ramazanova) добавила T-08–T-12, SR-12–18 и D-06–09 в [коммите 8b4d28f](https://github.com/cherry-pick-me/TaskSpace/commit/8b4d28f4ab0aacc59e3e51fe0d5d496fa0cdd474). Изменение вошло в main через PR №9 (`6ba7b5d`). В [модели](../threat-model.md) T-08 занимает соединения и ресурсы обработки входящих запросов, T-09 затрагивает учётную запись, T-10 увеличивает стоимость отдельной выборки, T-11 постепенно исчерпывает место на диске. T-12 описывает эксплуатационную потерю базы. Для защиты различайте механизм, затронутый ресурс и наблюдаемый эффект. Git подтверждает корректировку модели. Проверки новых мер остаются планом, обратная связь о приёмке преподавателем не зафиксирована.

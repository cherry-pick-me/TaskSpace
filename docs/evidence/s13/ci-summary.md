# S13 — сверка первичных артефактов CI

Проверенный commit — `576570f9060589c400d3e5e7ddc528b2b952bb4f`. Архивы скачаны из GitHub Actions 7 декабря 2026 г. и разобраны локально. Отчёт сохраняет сводку проверки; исходные результаты доступны по ссылкам на запуски.

- [Тесты и сборки](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816848#artifacts). В `test-results` файл `commit.txt` совпадает с версией. `taskspace.trx` — 113/113, `web.xml` — 6/6. Сборки API и React в CI успешны.
- [CodeQL](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816807#artifacts). В `csharp.sarif` 0 результатов и 0 уведомлений уровня error.
- [SCA, SBOM, Trivy](https://github.com/cherry-pick-me/TaskSpace/actions/runs/47715816780#artifacts). В `run-info.txt` тот же commit, чистое дерево, `completed=yes`, Image ID `sha256:8e392edaa604b7e829968e3fad1cdebaad1ac42abb749fabffb9d330928c5a2b`. В `source-sca.json` 0 сигналов. `image.cdx.json` содержит 3765 компонентов. `image-scan.json` подтверждает тот же ID и amd64, 58 Medium и 5 Low. У семи пакетов util-linux на один CVE указано исправление; остальные 56 записей в этом отчёте без указанной исправленной версии. Trivy 0.76.2, БД обновлена `2026-12-06T18:54:25.887264713Z`. Syft 1.57.1.

| ID архива Actions | SHA-256 скачанного ZIP |
| --- | --- |
| 16014319381 | 2E904C17F63F2A7E66EC481888FC0F15F558780E34C8FD4ADD78F21C8B3A569B |
| 16014734322 | 6CA3C248559388391A9451352B345E8B7A3C8E60F65D64E2948DE5DAC0AD6C56 |
| 16014959629 | A29BC850BE6346FCCF8DC0D954C79A286D625B90DD2D82A192EDEB623FDF2E6E |

## Поиск секретов

Локальный Gitleaks 8.30.1, команда `gitleaks git --redact=100 --log-opts=576570f9060589c400d3e5e7ddc528b2b952bb4f .`. Проверено 54 коммита, два сигнала `generic-api-key`, код выхода 1. Оба сигнала относятся к строке 49 в `run-info.json` из `before` и `after` коммита `53d12e9`. В обоих случаях значение сопоставлено с заново вычисленным SHA-256 соответствующего `authenticated.json`. [До](../s12/before/run-info.json#L49) · [После](../s12/after/run-info.json#L49). Подавление правил не добавлялось.

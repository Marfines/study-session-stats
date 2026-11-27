# Study Session Stats

Консольная программа на Java 17: читает JSON с учебными сессиями,
считает число занятий, общую длительность и минуты по каждому предмету.
Работает на Windows, Linux и macOS. Код создан специально для задания.

## Сборка и запуск

Требуются JDK 17+ и Maven 3.9+.

```sh
mvn --batch-mode --no-transfer-progress clean verify
java -jar target/study-session-stats.jar examples/sessions.json
```

Результат:

```text
Sessions: 4
Total minutes: 175
CI/CD: 40 min
Git: 30 min
Java: 105 min
```

Формат входа: массив объектов с непустым строковым `subject` и целым
числом `minutes` от 1 до 1440. Пустой массив допустим. Ошибочные данные
дают код возврата 1, неправильное число аргументов - 2.
Gson 2.13.2 разбирает JSON; JUnit Jupiter 5.13.4 проверяет программу.
Maven Shade включает runtime-зависимости в исполняемый JAR.

## GitHub Actions

Workflow: [ci-cd.yml](.github/workflows/ci-cd.yml).
События: каждый `push` (включая теги), `pull_request`, ручной `workflow_dispatch`.

* `build`: матрица Ubuntu, Windows, macOS; установка Temurin 17;
  восстановление кэша Maven; `clean verify`; запуск готового JAR;
  загрузка JAR и отчётов тестов в Artifacts на 30 дней.
* `deploy`: после успеха всей матрицы, только для push тега `v*`;
  загрузка проверенного JAR и публикация в GitHub Releases.
  Для CLI-программы это доставка готового дистрибутива пользователю.

`actions/setup-java` кэширует `~/.m2/repository`. Ключ зависит от ОС,
архитектуры, менеджера зависимостей и хэша `pom.xml`. При совпадении ключа
ранее загруженные зависимости восстанавливаются. Первый запуск, изменение
`pom.xml` или удаление кэша потребуют скачивания зависимостей.
Кэш не является артефактом: он ускоряет сборку, а Artifacts содержит её результат.

Во вкладке **Actions** откройте успешный запуск и скачайте
`study-session-stats-<os>` из раздела **Artifacts** (нужен вход в GitHub).
Распакуйте ZIP и запустите JAR с Java 17+. Готовые версии также доступны
в **Releases**, без ограничения срока хранения артефактов workflow.

Для выпуска версии:

```sh
git tag v1.0.0
git push origin v1.0.0
```

Используются `actions/checkout@v6`, `actions/setup-java@v5`,
`actions/upload-artifact@v4`, `actions/download-artifact@v5` и GitHub CLI.
Права по умолчанию `contents: read`; только `deploy` получает `contents: write`.
Пользовательские секреты не требуются: публикация использует `GITHUB_TOKEN`.

## Docker и GHCR (домашнее задание 2)

`Dockerfile` использует два этапа. В `build` образ
`maven:3.9.11-eclipse-temurin-17` выполняет `mvn clean verify`, включая 23 теста.
В `runtime` используется `eclipse-temurin:17-jre-jammy`: копируются только
исполняемый JAR с Gson и демонстрационный JSON. Maven, JDK и исходники
приложения остаются в build-stage. Процесс работает с UID/GID 10001.
`ENTRYPOINT` запускает JAR; `CMD` задаёт путь к примеру по умолчанию.
Это консольная программа: после печати результата контейнер завершается с кодом 0.
HTTP-порт и постоянно работающий сервер ей не требуются.

### Локальная сборка

Нужен Docker с Linux-контейнерами (например, Docker Desktop с WSL 2).
Из корня проекта:

```sh
docker build -t study-session-stats:local .
docker run --rm study-session-stats:local
bash scripts/verify-container.sh study-session-stats:local
```

Последняя команда требует Bash и проверяет пример, входной JSON через bind mount,
ошибочные данные, непривилегированный запуск и отсутствие инструментов сборки.

### Публикация

Новая job `docker` в `.github/workflows/ci-cd.yml` выполняется после `build`.
События workflow сохранены: любой `push`, `pull_request`, `workflow_dispatch`.
На `push` и при ручном запуске образ собирается и публикуется в GHCR;
на `pull_request` образ только собирается и проверяется без входа в Registry.

1. `actions/checkout@v6` получает исходники.
2. `docker/setup-buildx-action@v4` настраивает Buildx.
3. Shell-шаг приводит имя репозитория к нижнему регистру для GHCR.
4. `docker/metadata-action@v6` формирует теги и OCI labels.
5. `docker/login-action@v4` входит в `ghcr.io` через встроенный `GITHUB_TOKEN`.
6. `docker/build-push-action@v7` собирает Dockerfile, присваивает теги и
   выполняет push одним шагом. Используется кэш слоёв GitHub Actions.
7. `docker pull` скачивает опубликованный образ по уникальному тегу;
   digest сравнивается с результатом build-push-action.
8. `scripts/verify-container.sh` запускает скачанный образ и проверяет его;
   `actions/upload-artifact@v4` сохраняет протокол `container-verification`.

Registry: `ghcr.io`. Имя образа: `ghcr.io/marfines/study-session-stats`.
Основной тег: `1.0.0-<полный SHA коммита>` (версия приложения + исходная ревизия).
Push Git-тега `v1.0.1` дополнительно создаёт тег образа `1.0.1`;
сборка основной ветки получает обновляемый тег `latest`.
Для воспроизведения конкретной сборки используйте полный тег или digest.
При изменении версии приложения обновите `pom.xml` и префикс в шаге `image`.

Для job заданы `contents: read` и `packages: write`. Собственный PAT в CI
не нужен, `GITHUB_TOKEN` создаётся GitHub автоматически. Никакие токены
не добавляются в Dockerfile, исходники или отчёт.
Если настройки организации ограничивают публикацию Packages, её должен
разрешить владелец организации.

### Скачать и запустить

Проверенная опубликованная сборка (доступна без авторизации):

```sh
docker pull ghcr.io/marfines/study-session-stats:1.0.0-93cce54ac269862ad0b7941c2d86eddc6046cacf
docker run --rm ghcr.io/marfines/study-session-stats:1.0.0-93cce54ac269862ad0b7941c2d86eddc6046cacf
```

[Успешный workflow](https://github.com/Marfines/study-session-stats/actions/runs/45876563978)
и [публичный пакет GHCR](https://github.com/users/Marfines/packages/container/package/study-session-stats).
Digest: `sha256:13117ae590d63790a29d22f2107e1d0c77180f30762ff9b7b74e13a0a5d5ac00`.
26.11.2026 проверены локальная multistage-сборка и CI; 27.11.2026 образ
повторно скачан из GHCR без авторизации и успешно запущен в Docker (WSL 2).
Проверены стандартный пример, собственный JSON, код возврата 1 для ошибочных
данных и состав runtime-образа. Для этой версии `latest` не назначался,
поскольку запуск выполнен из ветки `codex/docker-ghcr`.

Скопируйте точный тег из успешного запуска Actions (шаг Generate tags and OCI labels)
или со страницы Packages. Пример для Bash:

```sh
IMAGE=ghcr.io/marfines/study-session-stats
TAG=1.0.0-<полный_SHA_коммита>
docker pull "$IMAGE:$TAG"
docker run --rm "$IMAGE:$TAG"
```

В PowerShell:

```powershell
$Image = 'ghcr.io/marfines/study-session-stats'
$Tag = '1.0.0-<полный_SHA_коммита>'
docker pull "${Image}:$Tag"
docker run --rm "${Image}:$Tag"
# Собственный файл из examples/ вместо встроенного примера:
$Data = (Resolve-Path ./examples).Path
docker run --rm --mount "type=bind,src=$Data,dst=/data,readonly" `
  "${Image}:$Tag" /data/sessions.json
```

Ожидаемый вывод приведён в разделе «Сборка и запуск» выше.
Для публичного GHCR-пакета авторизация при скачивании не нужна.
Если пакет приватный, войдите через `docker login ghcr.io -u YOUR_LOGIN`
и введите PAT classic с `read:packages` в скрытом запросе пароля.
Никогда не вставляйте токен в команду или отчёт.
Владелец может включить публичный доступ в Packages → Package settings →
Change visibility → Public. Публичность репозитория сама по себе не делает пакет публичным.

Документация: [публикация образов GitHub Actions](https://docs.github.com/en/actions/tutorials/publish-packages/publish-docker-images),
[доступ к Packages](https://docs.github.com/en/packages/learn-github-packages/configuring-a-packages-access-control-and-visibility).

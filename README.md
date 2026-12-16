# Study Session Stats 2.0

Сервис на Java 17 принимает список учебных занятий и возвращает число сессий,
суммарную длительность и минуты по предметам. Данные не сохраняются.
База данных, очередь и внешние API не нужны. В проекте сохранён режим CLI.

[Workflow](.github/workflows/ci-cd.yml) · [Запуски Actions](https://github.com/Marfines/study-session-stats/actions/workflows/ci-cd.yml?query=branch%3Acodex%2Ffull-cicd) · [Пакет GHCR](https://github.com/users/Marfines/packages/container/package/study-session-stats)

## Проверка без Docker

Нужны JDK 17, Maven 3.9 и Python 3. Команды для Bash из корня проекта.

```bash
mvn -B -ntp clean verify
java -jar target/study-session-stats.jar examples/sessions.json
java -jar target/study-session-stats.jar --serve
```

Во втором терминале выполните запросы.

```bash
curl -fsS http://127.0.0.1:8080/health
curl -fsS -H 'Content-Type: application/json' --data-binary @examples/sessions.json http://127.0.0.1:8080/api/summary
python3 tests/e2e.py
```

POST принимает JSON-массив до 64 КиБ. У каждой записи есть непустой
строковый `subject` и целое число `minutes` от 1 до 1440. Для файла из примера
ожидается результат

```json
{"sessions":4,"totalMinutes":175,"bySubject":{"CI/CD":40,"Git":30,"Java":105}}
```

Неверные данные дают 400, превышение лимита 413, неверный Content-Type 415.
Для остановки JAR нажмите Ctrl+C. Перед проверкой контейнера освободите порт 8080.

## Docker и опубликованная сборка

В первом этапе Dockerfile Maven компилирует код и выполняет тесты.
Финальный этап содержит JRE 17 на Alpine и JAR с Gson. Для JRE зафиксирован
digest базового образа. Перед сменой пользователя apk устанавливает обновления
пакетов текущей ветки Alpine. Процесс работает от UID 10001.
Локальная проверка использует Docker с Linux-контейнерами и Python 3.

```bash
docker build -t study:local .
bash scripts/test-image.sh study:local
```

Для запуска образа из GHCR перейдите на коммит успешного запуска ветки
`codex/full-cicd` или подставьте его полный SHA в команду. При скачивании
публичного пакета вход не требуется.

```bash
IMAGE="ghcr.io/marfines/study-session-stats:2.0.0-$(git rev-parse HEAD)"
docker pull "$IMAGE"
docker image inspect "$IMAGE" --format '{{json .RepoDigests}}'
bash scripts/test-image.sh "$IMAGE"
docker run --rm -p 127.0.0.1:8080:8080 "$IMAGE"
```

Сверьте RepoDigests со сводкой publish. Для запуска по неизменяемой ссылке
используйте значение `ghcr.io/marfines/study-session-stats@sha256:…` из сводки.
Проверить API можно теми же командами curl, что и при запуске JAR.

## События и зависимости

Push в `codex/full-cicd` или `main` запускает полный цикл. Для pull request
выполняются все проверки до публикации. Ручной запуск предусмотрен после
переноса workflow в основную ветку. Публикация и деплой разрешены только
из этих двух веток вне pull request. Одновременные запуски одной ветки
выполняются последовательно.

1. **security** и **tests** независимы. Gitleaks сканирует историю Git с
   редактированием совпадений, Semgrep проверяет Java по правилам p/java.
   Maven CycloneDX раскрывает прямые и транзитивные зависимости, включая
   тестовые. Trivy проверяет их по базе уязвимостей. Hadolint анализирует
   Dockerfile. Замечания Semgrep, утечки, HIGH/CRITICAL в зависимостях или
   ошибка любого инструмента блокируют сборку. Maven Surefire выполняет
   модульные тесты, тесты CLI с временными файлами и интеграцию по HTTP.
2. **image** ждёт обе проверки. Docker собирает образ один раз. В E2E
   пользователь исправляет нулевую длительность и получает итог по предметам.
   Затем проверяется пустой день. Trivy формирует полный отчёт по образу.
   Уязвимости HIGH или CRITICAL блокируют передачу образа в Registry.
3. **publish** загружает проверенный tar, сверяет ID, входит в GHCR через
   краткоживущий GITHUB_TOKEN и публикует тег версии из pom.xml с полным SHA.
   После pull повторно проверяется ID, в deploy передаётся digest.
   Только publish имеет право packages:write.
4. **deploy** проверяет синтаксис playbook и запускает отдельную временную
   Ubuntu 24.04 под QEMU/KVM. У ВМ собственные ядро, диск, сеть и Docker Engine.
   Runner выполняет роль гипервизора и Ansible-контроллера. SSH через NAT
   подключается к порту 22 гостя, HTTP пробрасывается на его порт 8080.
   Docker-сокет хоста в ВМ не передаётся. Проверка разных boot ID исключает
   запуск на самом контроллере. ВМ отключается в конце задания даже при ошибке.

В Artifacts сохраняются security-reports, junit, container-tests и при успехе
deployment-evidence. Временный candidate хранится один день. Ошибки останавливают
зависимые jobs. При ошибке после push пакет остаётся доступен, запуск помечается
как неуспешный.

Кэши Maven у security и tests разделены. Если Maven не сможет получить
зависимость или плагин из Central (включая HTTP 429), скрипт
повторит сборку через зеркало Google. Ошибки тестов не приводят к повтору.

## Деплой и повторная проверка

[Подготовка ВМ](scripts/vm.sh) генерирует случайную учётную запись и пару
Ed25519 на каждый запуск. Приватный ключ хранится в закрытом каталоге tmpfs.
Публичный ключ хоста поступает с консоли гипервизора. Проверка known_hosts
обязательна. Параметры передаются через среду, в [inventory](ansible/inventory.yml)
нет действительных реквизитов. Доступ извне к портам гипервизора не открывается.

[Playbook](ansible/deploy.yml) управляет одним именованным контейнером.
При совпадении образа и конфигурации он сохраняет существующий контейнер.
На ВМ проверяются digest, статус running, GET /health и результат POST.
[Скрипт](scripts/deploy.sh) запускает playbook дважды, требует changed=0 при
повторе и сравнивает ID. Контроллер независимо повторяет E2E через сеть ВМ.

Для постоянного Linux-сервера с Docker Engine, Python 3, python3-requests и
sudo без пароля можно использовать тот же playbook. На Linux-контроллере
с Python 3.13 установите `python3 -m pip install ansible==15.1.0`.
Из защищённого хранилища передайте DEPLOY_HOST, DEPLOY_USER, при необходимости
DEPLOY_PORT, пути DEPLOY_KEY_FILE и DEPLOY_KNOWN_HOSTS к файлам с правами 0600,
а также IMAGE_REF со ссылкой по digest. Запустите `bash scripts/deploy.sh`.
Порт 8080 целевого сервера должен быть свободен и доступен только доверенным
клиентам. Для внешней проверки задайте BASE_URL и выполните `python3 tests/e2e.py`.

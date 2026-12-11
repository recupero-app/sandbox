# CalDAV sandbox (Baïkal)

A CalDAV server for developing and testing CalDAV clients: Baïkal with
SQLite, a test account and seed data with to-dos and events. One command
starts it, one command resets it, and it runs as a GitHub Action in CI. No
web installer, no manual setup.

It started as the test setup of
[Recupero](https://github.com/recupero-app/recupero), a self-hosted calendar
that schedules your tasks, and works for any CalDAV client.

The sandbox is a development and test tool only. All credentials in this
repository are public test values, not secrets.

## Quick start

You need Docker Engine 25 or later with Compose v2, for example a current
Docker Desktop.

```sh
docker compose up -d --wait   # start everything, wait until healthy
sh check.sh                   # check every mock
docker compose down           # stop, keep data
sh reset.sh                   # drop all data, reseed, start
```

On Windows, run the `.sh` scripts in Git Bash or WSL.

The first start builds the Baïkal image (it downloads the official release,
so it needs network access) and seeds every mock. Later starts keep the
existing data, including anything a client changed. `reset.sh` removes
the data and seeds again.

## Mocks

| Mock | What | Endpoint | Docs |
| --- | --- | --- | --- |
| `baikal` | CalDAV server (Baïkal, SQLite) | `http://127.0.0.1:8800/dav.php/` | [mocks/baikal](mocks/baikal/README.md) |

Test account for the CalDAV mock: user `alex`, password `caldav-sandbox`.
All ports are bound to `127.0.0.1` only.

## Test account

[`sandbox.env`](sandbox.env) is the only place the test account is set. The
mocks, the checks and the GitHub Action read it from there, and so can
tests:

| Variable | Value |
| --- | --- |
| `CALDAV_SANDBOX_URL` | `http://127.0.0.1:8800/dav.php/` |
| `CALDAV_SANDBOX_USER` | `alex` |
| `CALDAV_SANDBOX_PASSWORD` | `caldav-sandbox` |

Load it into a POSIX shell before running tests locally:

```sh
set -a; . path/to/caldav-sandbox-baikal/sandbox.env; set +a
```

In PowerShell:

```powershell
Get-Content path\to\sandbox\sandbox.env | Where-Object { $_ -match '^\w+=' } |
  ForEach-Object { $k, $v = $_ -split '=', 2; Set-Item "env:$k" $v }
```

`CALDAV_SANDBOX_URL` assumes the default port; with `BAIKAL_PORT` set,
adjust it.

## Scenarios

The data the mocks are seeded with comes from a scenario in
[`scenarios/`](scenarios/README.md): `default` for reading to-dos, unless
you choose another one such as `full-week`, a busy week over six calendars
for planning tests, or `baikal-admin-calendar`, a calendar as Baïkal's admin
UI creates it, which breaks `<c:expand>`:

```sh
SANDBOX_SCENARIO=full-week SANDBOX_SEED_DATE=2027-01-04 sh reset.sh
```

Sample dates are relative to the seed date, so the data stays current.
`SANDBOX_SEED_DATE` fixes it for reproducible tests.

## Settings

| Variable | Default | Effect |
| --- | --- | --- |
| `SANDBOX_SCENARIO` | `default` | Folder under `scenarios/` to seed from |
| `SANDBOX_SEED_DATE` | today (UTC) | Day the relative sample dates count from, `YYYY-MM-DD` |
| `BAIKAL_PORT` | `8800` | Host port of the CalDAV mock |
| `SANDBOX_SCENARIOS_DIR` | none | Absolute path of a folder with scenarios of your own, searched before `scenarios/` |
| `COMPOSE_FILE` | `compose.yaml` | Compose's own variable: add Compose files of your own, see [Extend the sandbox](#extend-the-sandbox) |

Compose also reads them from a `.env` file in the repository root. Scenario
and seed date only take effect on seeding, that is on the first start or
after `reset.sh`.

## Layout

```text
compose.yaml          entry point, includes every mock
check.sh, reset.sh    check and reset all mocks
sandbox.env           test account, the only place it is set
action.yml            GitHub Action that starts the sandbox
mocks/<name>/         one mock: compose.yaml, Dockerfile, seed, check.sh, README.md
scenarios/<name>/     seed data shared by the mocks
tests/fixtures/       what CI uses to test the extension points
```

A new mock gets its own folder under `mocks/` and one line in the `include`
list of `compose.yaml`. Its service and volume names start with the mock's
name, and it brings a `check.sh` that `check.sh` and CI pick up.

## Use in GitHub Actions

The repository is also a GitHub Action that starts the sandbox, waits until
it is healthy and runs `check.sh`. Pin it by commit SHA with the version as
a comment, so Dependabot (`github-actions` ecosystem) keeps it current:

```yaml
- name: Start sandbox
  id: sandbox
  uses: schreibtischhelden/caldav-sandbox-baikal@<commit-sha>  # vX.Y.Z
  with:
    seed-date: "2027-01-04"   # optional, for fixed test data

- name: Run integration tests
  env:
    CALDAV_SANDBOX_URL: ${{ steps.sandbox.outputs.caldav-url }}
    CALDAV_SANDBOX_USER: ${{ steps.sandbox.outputs.username }}
    CALDAV_SANDBOX_PASSWORD: ${{ steps.sandbox.outputs.password }}
  run: your-test-command   # for example cargo test, pytest or npm test

- name: Stop sandbox
  if: always()
  env:
    PROJECT: ${{ steps.sandbox.outputs.project }}
  run: docker compose -p "$PROJECT" down --volumes
```

| Input | Default | Effect |
| --- | --- | --- |
| `scenario` | `default` | Scenario to seed from, in `scenarios-path` or `scenarios/` |
| `seed-date` | today (UTC) | Day the relative sample dates count from |
| `baikal-port` | `8800` | Host port of the CalDAV mock |
| `check` | `true` | Run `check.sh` after the start |
| `scenarios-path` | none | Folder with scenarios of your own, relative to the workspace; wins over `scenarios/` on a name clash |
| `compose-files` | none | Compose files of your own, one per line, relative to the workspace, merged over the sandbox's |

| Output | Example |
| --- | --- |
| `caldav-url` | `http://127.0.0.1:8800/dav.php/` |
| `username` | `alex` |
| `password` | `caldav-sandbox` |
| `calendar-tasks` | `http://127.0.0.1:8800/dav.php/calendars/alex/tasks/` |
| `calendar-personal` | `http://127.0.0.1:8800/dav.php/calendars/alex/personal/` |
| `project` | `caldav-sandbox-baikal` (the Compose project name) |

Username and password come from `sandbox.env`. They are public test values
and deliberately not masked in the logs. Passing them on as shown above
keeps them out of the code under test.

To reset between test runs, call
`docker compose -p caldav-sandbox-baikal down --volumes` and start the action
again.

With scenarios and Compose files of your own, kept in your repository:

```yaml
- name: Start sandbox
  id: sandbox
  uses: schreibtischhelden/caldav-sandbox-baikal@<commit-sha>  # vX.Y.Z
  with:
    scenario: my-scenario
    scenarios-path: tests/caldav-scenarios      # folder with my-scenario/
    compose-files: |
      tests/caldav-sandbox.override.yaml
```

The action resolves both paths relative to `$GITHUB_WORKSPACE`, so check
out your repository first. It keeps the Compose project name
`caldav-sandbox-baikal` even if your file sets `name:`, so stopping by the
`project` output keeps working. See [Extend the sandbox](#extend-the-sandbox)
for what to put into these files.

## Use it in your own tests

Locally: clone this repository next to your project, start it with
`docker compose up -d --wait`, load `sandbox.env` as shown above and call
`sh reset.sh` before a test run that needs pristine data.

In CI: use the GitHub Action as shown above. Your tests read the account
from the variables you map the outputs to, so they never hard-code it.
The scenarios are plain `.ics` files. A scenario of your own is a folder with
one folder per calendar and an `expected.env` for `check.sh`, see
[`scenarios/README.md`](scenarios/README.md). Keep it in your own
repository and point the sandbox at its parent folder, instead of forking
this repository, see below.

Recupero, for example, pins the action by SHA in its CI and maps the
outputs to its own `RECUPERO_SANDBOX_*` variables.

## Extend the sandbox

To adapt the sandbox to your tests, add to it from your own repository
instead of forking it. Each extension point is off by default, and without
them the sandbox behaves as before.

| Extension point | Locally | GitHub Action |
| --- | --- | --- |
| Scenarios of your own | `SANDBOX_SCENARIOS_DIR` | `scenarios-path` |
| Compose files of your own | `COMPOSE_FILE` | `compose-files` |
| nginx snippets | a Compose file that mounts them into `/etc/nginx/baikal.d/` | the same |

**Scenarios.** `SANDBOX_SCENARIOS_DIR` names a folder of scenarios, laid out
like `scenarios/`. It is mounted read-only and searched first: a scenario
there wins over one of the same name in `scenarios/`, and all others stay
available. `check.sh` reads the `expected.env` from the same place. Compose
needs an absolute path; `reset.sh` and `check.sh` also take one relative to
the current directory:

```sh
SANDBOX_SCENARIOS_DIR=$PWD/tests/caldav-scenarios SANDBOX_SCENARIO=my-scenario sh path/to/caldav-sandbox-baikal/reset.sh
SANDBOX_SCENARIOS_DIR=$PWD/tests/caldav-scenarios SANDBOX_SCENARIO=my-scenario sh path/to/caldav-sandbox-baikal/check.sh
```

**Compose files.** Compose merges extra files over `compose.yaml`, so you
can change ports, add environment variables, mount files or add services of
your own. Relative paths inside them count from this repository's folder,
not from your file's, so use absolute ones, for example with
`${GITHUB_WORKSPACE}` in CI or `${PWD}` locally. Locally, list the files in
`COMPOSE_FILE` with absolute paths, separated by `:` (`;` on Windows), and
`compose.yaml` first:

```sh
export COMPOSE_FILE=$PWD/path/to/caldav-sandbox-baikal/compose.yaml:$PWD/tests/caldav-sandbox.override.yaml
sh path/to/caldav-sandbox-baikal/reset.sh
```

Keep the project name: do not set `name:`, or stop the sandbox with the
name you chose.

**nginx snippets.** The Baïkal mock includes every `*.conf` in
`/etc/nginx/baikal.d/` inside its server block, after its own locations. The
folder is empty in the image; mount snippets into it with a Compose file:

```yaml
services:
  baikal:
    volumes:
      - ${GITHUB_WORKSPACE}/tests/nginx/extra.conf:/etc/nginx/baikal.d/extra.conf:ro
```

PHP settings work the same way: mount an `.ini` file into
`/usr/local/etc/php/conf.d/`. The image has no build hook for patches of
your own; mounting keeps the pinned, checked build untouched.
[`tests/fixtures/`](tests/fixtures/README.md) has a working example of each
extension point, which CI tests.

## Licence

[MIT](LICENSE). The mocks run third-party software under its own licences;
each mock's README names them.

# Recupero sandbox

Mock backends for developing and testing
[Recupero](https://github.com/recupero-app/recupero), the self-hosted calendar
that schedules your tasks. One command starts them with a test account and
sample data; one command resets them.

The sandbox is a development and test tool only. It is never part of a
Recupero release. All credentials in this repository are public test values,
not secrets.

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
so it needs network access) and seeds every mock. Later starts keep the existing data,
including anything a client changed. `reset.sh` removes the data and seeds
again.

## Mocks

| Mock | What | Endpoint | Docs |
| --- | --- | --- | --- |
| `baikal` | CalDAV server (Baïkal, SQLite) | `http://127.0.0.1:8800/dav.php/` | [mocks/baikal](mocks/baikal/README.md) |

Test account for the CalDAV mock: user `alex`, password `recupero-dev`.
All ports are bound to `127.0.0.1` only.

## Test account

[`sandbox.env`](sandbox.env) is the only place the test account is set. The
mocks, the checks and the GitHub Action read it from there, and so can
tests:

| Variable | Value |
| --- | --- |
| `RECUPERO_SANDBOX_URL` | `http://127.0.0.1:8800/dav.php/` |
| `RECUPERO_SANDBOX_USER` | `alex` |
| `RECUPERO_SANDBOX_PASSWORD` | `recupero-dev` |

Load it into a POSIX shell before running tests locally:

```sh
set -a; . path/to/sandbox/sandbox.env; set +a
```

In PowerShell:

```powershell
Get-Content path\to\sandbox\sandbox.env | Where-Object { $_ -match '^\w+=' } |
  ForEach-Object { $k, $v = $_ -split '=', 2; Set-Item "env:$k" $v }
```

`RECUPERO_SANDBOX_URL` assumes the default port; with `BAIKAL_PORT` set,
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
  uses: recupero-app/sandbox@<commit-sha>  # vX.Y.Z
  with:
    seed-date: "2027-01-04"   # optional, for fixed test data

- name: Run integration tests
  env:
    RECUPERO_SANDBOX_URL: ${{ steps.sandbox.outputs.caldav-url }}
    RECUPERO_SANDBOX_USER: ${{ steps.sandbox.outputs.username }}
    RECUPERO_SANDBOX_PASSWORD: ${{ steps.sandbox.outputs.password }}
  run: cargo test --test caldav

- name: Stop sandbox
  if: always()
  run: docker compose -p recupero-sandbox down --volumes
```

| Input | Default | Effect |
| --- | --- | --- |
| `scenario` | `default` | Folder under `scenarios/` to seed from |
| `seed-date` | today (UTC) | Day the relative sample dates count from |
| `baikal-port` | `8800` | Host port of the CalDAV mock |
| `check` | `true` | Run `check.sh` after the start |

| Output | Example |
| --- | --- |
| `caldav-url` | `http://127.0.0.1:8800/dav.php/` |
| `username` | `alex` |
| `password` | `recupero-dev` |
| `calendar-tasks` | `http://127.0.0.1:8800/dav.php/calendars/alex/tasks/` |
| `calendar-personal` | `http://127.0.0.1:8800/dav.php/calendars/alex/personal/` |
| `project` | `recupero-sandbox` (the Compose project name) |

Username and password come from `sandbox.env`. They are public test values
and deliberately not masked in the logs. Passing them on as shown above
keeps them out of the code under test.

To reset between test runs, call
`docker compose -p recupero-sandbox down --volumes` and start the action
again.

## Use locally with Recupero

Clone this repository, start it with `docker compose up -d --wait` and call
`sh reset.sh` before a test run that needs pristine data.

## Licence

[MIT](LICENSE). The mocks run third-party software under its own licences;
each mock's README names them.

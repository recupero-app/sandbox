# Baïkal mock calendar

A CalDAV server for development and integration tests. It runs
[Baïkal](https://github.com/sabre-io/Baikal) (built on sabre/dav) with SQLite
and comes up preconfigured: no web installer, a test account and the
to-dos and events of the chosen [scenario](../../scenarios/README.md).

Start it from the repository root with `docker compose up -d --wait`, or only
this mock with `docker compose up -d --wait baikal`. `sh check.sh baikal`
checks it.

## Endpoints and test account

| What | Value |
| --- | --- |
| CalDAV base URL | `http://127.0.0.1:8800/dav.php/` |
| Service discovery | `http://127.0.0.1:8800/.well-known/caldav` → `302`, `Location: /dav.php` |
| Calendar home | `/dav.php/calendars/alex/` |
| To-do collection | `/dav.php/calendars/alex/tasks/` (VTODO only) |
| Event collection | `/dav.php/calendars/alex/personal/` (VEVENT only) |
| CalDAV user | `alex`, password `recupero-dev` (HTTP Basic) |
| Web admin | `http://127.0.0.1:8800/admin/`, user `admin`, password `recupero-dev` |

These credentials are public test values, not secrets. The port is bound to
`127.0.0.1` only; set `BAIKAL_PORT` to use another host port.
The test account comes from [`sandbox.env`](../../sandbox.env).
[`check.sh`](check.sh) reads `BAIKAL_URL`, `BAIKAL_PORT` and
`SANDBOX_SCENARIO`.

## Service discovery

The image's nginx listens on port 80 inside the container and would send
absolute redirects without the mapped host port
(`Location: http://127.0.0.1/dav.php`). Clients that only follow
same-origin redirects then fail on `/.well-known/caldav`.
[`nginx/relative-redirects.conf`](nginx/relative-redirects.conf) sets
`absolute_redirect off`, so the redirect is relative and works with any
port. `check.sh` checks this on every run.

## How it is seeded

The one-shot `baikal-seed` service runs [`seed.php`](seed.php) inside the
Baïkal image before the server starts. It copies
[`baikal.yaml`](baikal.yaml) into place, locks the web installer and builds
the SQLite database through sabre/dav's own PDO backend, so the stored
objects look exactly like ones written over CalDAV. It reads the `tasks/`
and `personal/` folders of the scenario; a missing folder leaves that
calendar empty.

If the database already exists, the seed does nothing. Data lives in the
named volumes `baikal-config` and `baikal-data`; `reset.sh` removes them.

## Image and licence

- Image: [`ckulka/baikal`](https://github.com/ckulka/baikal-docker), nginx
  variant, tag `0.10.1-nginx`, pinned by the digest of its multi-platform
  index in [`compose.yaml`](compose.yaml). Dependabot keeps tag and digest
  current. The Docker packaging is MIT licensed.
- Baïkal itself is licensed under the GPL-3.0. That is fine here: Recupero
  (MIT) only talks to it over the network as an external test container and
  never distributes or links it.
- The community image lags behind upstream Baïkal: its newest versioned tag
  is 0.10.1, while Baïkal has released up to 0.13.1. For a mock server this
  does not matter. When the image is updated, check that the database schema
  in the image still matches what `seed.php` expects; CI does this on every
  pull request.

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
| CalDAV user | `alex`, password `caldav-sandbox` (HTTP Basic) |
| Web admin | `http://127.0.0.1:8800/admin/`, user `admin`, password `caldav-sandbox` |

These credentials are public test values, not secrets. The port is bound to
`127.0.0.1` only; set `BAIKAL_PORT` to use another host port.
The test account comes from [`sandbox.env`](../../sandbox.env).
[`check.sh`](check.sh) reads `BAIKAL_URL`, `BAIKAL_PORT`,
`SANDBOX_SCENARIO` and `SANDBOX_SCENARIOS_DIR`.

## Service discovery

The image's nginx listens on port 80 inside the container and would send
absolute redirects without the mapped host port
(`Location: http://127.0.0.1/dav.php`). Clients that only follow
same-origin redirects then fail on `/.well-known/caldav`.
The site configuration [`nginx/baikal.conf`](nginx/baikal.conf) sets
`absolute_redirect off`, so the redirect is relative and works with any
port. `check.sh` checks this on every run.

The server block also includes every `*.conf` in `/etc/nginx/baikal.d/`,
after its own locations. The folder is empty in the image; a Compose file
of your own can mount snippets into it, see
[Extend the sandbox](../../README.md#extend-the-sandbox).

## How it is seeded

The one-shot `baikal-seed` service runs [`seed.php`](seed.php) inside the
Baïkal image before the server starts. It takes the scenario from
`SANDBOX_SCENARIOS_DIR` (mounted at `/scenarios-external`) if that has one
of the name, else from `scenarios/`. It copies
[`baikal.yaml`](baikal.yaml) into place, locks the web installer and builds
the SQLite database through sabre/dav's own PDO backend, so the stored
objects look exactly like ones written over CalDAV. It fills in
`configured_version` with the Baïkal version of the image.
Every folder of the scenario becomes a calendar; a missing `tasks/` or
`personal/` folder leaves that calendar empty. A `timezone.txt` in a folder
is stored as the calendar's `calendar-timezone` as is (see below).

If the database already exists, the seed does nothing. Data lives in the
named volumes `baikal-config` and `baikal-data`; `reset.sh` removes them.

## Calendars made by Baïkal's admin UI

When Baïkal's admin UI creates a user, it also creates the calendar
`default` and stores the configured time zone in its `calendar-timezone` as
a bare identifier such as `Europe/Berlin`. CalDAV expects a VCALENDAR with
a VTIMEZONE there. sabre/dav parses it for every REPORT with `<c:expand>`,
so on such a calendar each `calendar-query` and `calendar-multiget` with
expansion fails with HTTP 500 (`Sabre\VObject\ParseException: This parser
only supports VCARD and VCALENDAR files`), whatever objects it holds. The
same request without `<c:expand>` works. Calendars created over CalDAV, for
example by a calendar app, are not affected. The bug is in Baïkal up to at
least 0.13.1; upstream fix proposed in
[sabre-io/Baikal#1451](https://github.com/sabre-io/Baikal/pull/1451).

The scenario `baikal-admin-calendar` reproduces it with
`default/timezone.txt`, and `check.sh` expects the HTTP 500 there
(`EXPECT_EXPAND_FAILS` in its `expected.env`).

## Image and licence

- Built locally from [`Dockerfile`](Dockerfile), never pulled or published:
  the official Baïkal release zip from
  [GitHub](https://github.com/sabre-io/Baikal/releases), checked against its
  sha256, on the official `php:8.2-fpm-alpine` image with nginx and php-fpm
  in one container ([`start.sh`](start.sh)).
- Baïkal 0.13.0 with sabre/dav 4.7.1 and sabre/vobject 4.6.1, on PHP 8.2,
  the oldest PHP that Baïkal 0.13 supports.
- Pins: the PHP base image by tag and digest, which Dependabot keeps current
  within PHP 8.2. Baïkal by `BAIKAL_VERSION` and `BAIKAL_SHA256`, which
  Dependabot cannot track; the weekly workflow
  [`baikal-release.yml`](../../.github/workflows/baikal-release.yml) opens an
  issue when a newer Baïkal is released. After a bump, check that the
  database schema still matches what `seed.php` expects; CI does this on
  every pull request.
- Baïkal itself is licensed under the GPL-3.0. That is fine here: this
  repository (MIT) only builds a test container from the official release,
  and the clients under test only talk to it over the network; neither
  distributes or links it.

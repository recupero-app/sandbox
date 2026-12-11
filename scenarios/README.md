# Scenarios

A scenario is a named set of seed data, one folder per scenario. Every mock
seeds from the same scenario, chosen with `SANDBOX_SCENARIO` (default
`default`):

```sh
SANDBOX_SCENARIO=full-week sh reset.sh
```

| Scenario | For |
| --- | --- |
| [`default`](#default) | Reading to-dos: the forms of due date, priority and estimate |
| [`full-week`](#full-week) | Planning: a busy week over several calendars, recurrence, time zones |
| [`baikal-admin-calendar`](#baikal-admin-calendar) | A calendar as Baïkal's admin UI creates it, where `<c:expand>` fails with HTTP 500 |

Scenario and folder names use lowercase letters, digits and hyphens.

## Scenarios outside this repository

Keep scenarios of your own in your own repository, in a folder laid out
like this one, and point the sandbox at it: `SANDBOX_SCENARIOS_DIR`
(absolute path) locally, the input `scenarios-path` in the GitHub Action.
The sandbox looks there first, so a scenario of the same name replaces the
one here; all others stay available. `check.sh` reads the `expected.env`
from the same place. See
[Extend the sandbox](../README.md#extend-the-sandbox).

```sh
SANDBOX_SCENARIOS_DIR=$PWD/tests/caldav-scenarios SANDBOX_SCENARIO=my-scenario sh reset.sh
```

To start from one of the scenarios here, copy its folder; the files are
plain `.ics` and the format below applies unchanged.

## Folders

Each folder of a scenario becomes one calendar of the test account, named
after the folder, with one `.ics` file per object:

| Folder | Content | Calendar |
| --- | --- | --- |
| `tasks/` | to-dos (`VTODO`) | `tasks`, always there, VTODO only |
| `personal/` | events (`VEVENT`) | `personal`, always there, VEVENT only |
| any other, e.g. `work/` | events or to-dos | one calendar per folder, for the components its files contain |

`tasks` and `personal` exist in every scenario, empty if the folder is
missing. Files are seeded in name order. A `timezone.txt` in a folder sets
that calendar's `calendar-timezone` to its content, stored as is.

`expected.env` tells `mocks/*/check.sh` what to expect: calendars, object
counts and to-do fields. When you change a scenario, update it too. Without
it, the checks only cover the basics.

## Relative dates

In the `.ics` files, `{{DAY+3}}` stands for the date three days after the
seed date as `YYYYMMDD`, and `{{DAY-2}}` for two days before it. The seed
date is the day of seeding in UTC, so sample dates stay current after every
reset. For fixed test data, set `SANDBOX_SEED_DATE=YYYY-MM-DD`.

A placeholder only fills in the date. With `TZID=Europe/Berlin` the time
stays local, so in a week with a clock change the UTC time moves by an
hour, as it would in a real calendar. CI seeds every scenario with today,
`2027-03-28` and `2027-10-31`.

## `default`

Seven to-dos that cover the forms a scheduler has to handle:

| File | Due | Priority | Estimate | Status |
| --- | --- | --- | --- | --- |
| `01-quarterly-report.ics` | `DUE` day +3, 17:00Z | 1 | `X-ESTIMATED-DURATION:PT2H` | needs action |
| `02-call-plumber.ics` | none | 5 | none | needs action |
| `03-tax-return.ics` | none (`DTSTART` day +1, 09:00Z) | 3 | `DURATION:PT3H` | in process |
| `04-buy-groceries.ics` | none | none | none | none |
| `05-renew-passport.ics` | `DUE;VALUE=DATE` day +7 | 2 | `X-ESTIMATED-DURATION:PT45M` | needs action |
| `06-book-flights.ics` | `DUE` day −5 | 4 | `X-ESTIMATED-DURATION:PT30M` | completed day −4 |
| `07-return-library-books.ics` | `DUE` day −2 (overdue) | 6 | `X-ESTIMATED-DURATION:PT20M` | needs action |

RFC 5545 allows `DURATION` in a VTODO only together with `DTSTART` and never
with `DUE`, so the estimate for to-dos with a due date is in an `X-`
property. Clients handle this differently, so these samples cover both
forms.

One event in `personal/` blocks day +1, 13:00–14:00Z.

## `full-week`

A busy week in `Europe/Berlin` over six calendars, for planning tests. Times
are local (`TZID=Europe/Berlin`) unless marked Z. "Day" counts from the seed
date.

`personal` (the calendar a scheduling client plans into):

| File | When | What it covers |
| --- | --- | --- |
| `01-weekly-sync.ics` | weekly from day −7, 09:30–10:00 | `RRULE`; day +7 left out (`EXDATE`); day 0 moved to day +2, 14:00 (`RECURRENCE-ID`) |
| `02-dentist.ics` | day +1, 13:00–14:00 | overlaps the next one |
| `03-parent-teacher-meeting.ics` | day +1, 13:30–15:00 | overlaps the one before |
| `04-cancelled-lunch.ics` | day +3, 12:00–13:00 | `STATUS:CANCELLED` |
| `05-tentative-viewing.ics` | day +3, 17:00–18:00 | `STATUS:TENTATIVE` |
| `06-gym-utc.ics` | day +4, 17:00–18:00Z | UTC instead of local time |

`work` (busy time only): days 0 to 4, each daily from 08:00 to 17:45 in
four blocks (`RRULE:FREQ=DAILY;COUNT=5`) with gaps of 15, 30 and 15
minutes, for minimum block length and buffers.

`birthdays`: day +2 and day +5, all day, yearly, `TRANSP:TRANSPARENT`.

`holidays`: day +6 all day with `TRANSP:OPAQUE`; day +10 all day without
`TRANSP`, which RFC 5545 treats as opaque.

`absences`: days +5 to +8 someone else's holiday (`TRANSPARENT`); days +8
to +9 an own conference (`OPAQUE`).

`tasks`, all open:

| File | Due | Estimate | What it covers |
| --- | --- | --- | --- |
| `01-migrate-server.ics` | day +2, 17:00 | 6 h | longer than any gap in the working hours before it is due |
| `02-prepare-talk.ics` | day +9, 12:00 | 2 h | `DTSTART` day +5, 09:00: not before then |
| `03-water-plants.ics` | day +3, 18:00 floating | 15 min | `DUE` without `TZID` or Z |
| `04-write-documentation.ics` | day +6, 17:00 | 4 h | `PERCENT-COMPLETE:50`, in process |
| `05-fix-heating.ics` | none | 90 min | `PRIORITY:1` |
| `06-plan-summer-trip.ics` | day +30, 17:00 | 2 h | far beyond a 14-day horizon |

## `baikal-admin-calendar`

The calendar `default` as Baïkal's admin UI creates it for a new user:
events and to-dos, and `Europe/Berlin` as a bare identifier in its
`calendar-timezone` (`default/timezone.txt`). On it, every REPORT with
`<c:expand>` fails with HTTP 500, whatever objects it holds; without
expansion it works. See
[the Baïkal mock](../mocks/baikal/README.md#calendars-made-by-baïkals-admin-ui).
`check.sh` expects the HTTP 500 there and HTTP 207 in the other calendars.

| Calendar | File | What it covers |
| --- | --- | --- |
| `default` | `01-review-meeting.ics` | event day +1, 09:00–10:00Z: busy time a client loses to the HTTP 500 |
| `default` | `02-due-and-duration.ics` | to-do with `DUE` day +5 and `DURATION:PT2H`, which RFC 5545 forbids |
| `tasks` | `01-due-and-duration.ics` | the same kind of to-do in a normal calendar: expansion works there |
| `personal` | `01-team-meeting.ics` | event day +1, 13:00–14:00Z in a normal calendar |
| `default`, `personal` | `03-ics-injection.ics`, `02-ics-injection.ics` | verbatim event from an ICS-injection test: fixed date 2026-12-20 18:00 `TZID=Europe/Berlin` without VTIMEZONE, no `DTEND`, fullwidth `＠` in `UID`, `BEGIN:VALARM` injected as text into `DESCRIPTION`. Expands fine in `personal` |

The to-do with `DUE` and `DURATION` and then the injection event were
suspects for the HTTP 500 on a real Baïkal 0.13.0. Baïkal 0.10.1 and 0.13.0
accept and expand both without error in a normal calendar; the
`calendar-timezone` is the cause. A client that narrows the failure down to
one object blames whichever event the calendar holds.

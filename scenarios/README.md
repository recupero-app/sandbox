# Scenarios

A scenario is a named set of seed data, one folder per scenario. Every mock
seeds from the same scenario, chosen with `SANDBOX_SCENARIO` (default
`default`):

```sh
SANDBOX_SCENARIO=default sh reset.sh
```

Scenario names use lowercase letters, digits and hyphens.

## Folders

| Folder | Content | Used by |
| --- | --- | --- |
| `tasks/` | to-dos (`VTODO`), one `.ics` file each | `baikal`: calendar `tasks` |
| `personal/` | events (`VEVENT`) as busy time | `baikal`: calendar `personal` |

A scenario may leave a folder out. Files are seeded in name order.

## Relative dates

In the `.ics` files, `{{DAY+3}}` stands for the date three days after the
seed date as `YYYYMMDD`, and `{{DAY-2}}` for two days before it. The seed
date is the day of seeding in UTC, so sample dates stay current after every
reset. For fixed test data, set `SANDBOX_SEED_DATE=YYYY-MM-DD`.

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
property. Recupero has not settled on a convention yet; these samples cover
both forms.

One event in `personal/` blocks day +1, 13:00–14:00Z.

The checks in `mocks/*/check.sh` know the counts of this scenario. When you
change it, update them too.

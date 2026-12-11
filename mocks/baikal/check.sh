#!/bin/sh
# Checks the running Baïkal mock over CalDAV with curl: discovers the
# calendars with PROPFIND and fetches every calendar with REPORT. Counts and
# fields come from expected.env of the scenario, in SANDBOX_SCENARIOS_DIR or
# scenarios/. Exits non-zero if
# anything is missing. Needs curl and grep.
set -eu

# Test account from sandbox.env in the repository root.
# shellcheck source=SCRIPTDIR/../../sandbox.env
. "$(dirname "$0")/../../sandbox.env"

base="${BAIKAL_URL:-http://127.0.0.1:${BAIKAL_PORT:-8800}/dav.php}"
user="$CALDAV_SANDBOX_USER"
pass="$CALDAV_SANDBOX_PASSWORD"
scenario="${SANDBOX_SCENARIO:-default}"
home="$base/calendars/$user"
# scheme://host:port of the base URL, for the .well-known check.
origin=$(printf '%s' "$base" | sed -E 's#^([a-z]+://[^/]+).*#\1#')

fail() {
  echo "baikal: FAIL: $*" >&2
  exit 1
}

dav() {
  method="$1" depth="$2" url="$3" body="$4"
  curl -fsS -u "$user:$pass" -X "$method" -H "Depth: $depth" \
    -H 'Content-Type: application/xml; charset=utf-8' --data "$body" "$url"
}

count() {
  printf '%s' "$1" | grep -c "$2" || true
}

# 0. Service discovery (RFC 6764): /.well-known/caldav redirects to the DAV
#    root on the same origin, i.e. relative or with the mapped port. Clients
#    that only follow same-origin redirects depend on this.
location=$(curl -sS -o /dev/null -D - -X PROPFIND -u "$user:$pass" "$origin/.well-known/caldav" |
  tr -d '\r' | sed -n 's/^[Ll]ocation: *//p')
case "$location" in
  /dav.php*|"$origin"/dav.php*) ;;
  *) fail "/.well-known/caldav redirects to '$location', not to /dav.php on $origin" ;;
esac
code=$(curl -sS -o /dev/null -w '%{http_code}' -L -X PROPFIND \
  -u "$user:$pass" -H 'Depth: 0' "$origin/.well-known/caldav")
[ "$code" = 207 ] || fail "PROPFIND via /.well-known/caldav ended with HTTP $code, not 207"
echo "baikal: /.well-known/caldav ok (Location: $location)"

# Expectations of the scenario, if it has any (scenarios/<name>/expected.env).
EXPECT_CALENDARS="tasks personal"
EXPECT_TODOS=""
EXPECT_OPEN_TODOS=""
EXPECT_TODO_FIELDS=""
EXPECT_OBJECTS=""
EXPECT_EXPAND_FAILS=""
# Like seed.php, an external scenario of the same name wins.
expected="$(dirname "$0")/../../scenarios/$scenario/expected.env"
if [ -n "${SANDBOX_SCENARIOS_DIR:-}" ] && [ -d "$SANDBOX_SCENARIOS_DIR/$scenario" ]; then
  expected="$SANDBOX_SCENARIOS_DIR/$scenario/expected.env"
fi
if [ -f "$expected" ]; then
  # shellcheck source=/dev/null
  . "$expected"
else
  echo "baikal: scenario $scenario has no expected.env, checking the basics only"
fi

# 1. Calendar home: every calendar of the scenario, tasks supports VTODO.
home_xml=$(dav PROPFIND 1 "$home/" '<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop>
    <d:displayname/>
    <d:resourcetype/>
    <c:supported-calendar-component-set/>
  </d:prop>
</d:propfind>')
for cal in $EXPECT_CALENDARS; do
  printf '%s' "$home_xml" | grep -q "/calendars/$user/$cal/" || fail "no $cal calendar"
done
printf '%s' "$home_xml" | grep -q 'name="VTODO"' || fail "no calendar supports VTODO"
echo "baikal: PROPFIND $home/ ok ($EXPECT_CALENDARS)"

# 2. All objects of every calendar: no unexpanded placeholder, expected count.
query_all='<?xml version="1.0" encoding="utf-8"?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><d:getetag/><c:calendar-data/></d:prop>
  <c:filter><c:comp-filter name="VCALENDAR"/></c:filter>
</c:calendar-query>'
for cal in $EXPECT_CALENDARS; do
  objects=$(dav REPORT 1 "$home/$cal/" "$query_all")
  if printf '%s' "$objects" | grep -q '{{'; then fail "unexpanded placeholder in $cal"; fi
  n=$(count "$objects" 'BEGIN:VCALENDAR')
  for pair in $EXPECT_OBJECTS; do
    if [ "${pair%%=*}" = "$cal" ] && [ "$n" -ne "${pair#*=}" ]; then
      fail "expected ${pair#*=} objects in $cal, got $n"
    fi
  done
  echo "baikal: REPORT $cal ok ($n objects)"
done

# 3. Events with <c:expand>, as clients read busy times: HTTP 207, except in
#    the calendars of EXPECT_EXPAND_FAILS, which must reproduce the HTTP 500
#    of a calendar-timezone that is not a VCALENDAR.
start=$(date -u +%Y%m%dT000000Z)
end=$(date -u -d '+30 days' +%Y%m%dT000000Z 2>/dev/null || date -u -v+30d +%Y%m%dT000000Z)
query_expand="<?xml version=\"1.0\" encoding=\"utf-8\"?>
<c:calendar-query xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\">
  <d:prop><d:getetag/><c:calendar-data><c:expand start=\"$start\" end=\"$end\"/></c:calendar-data></d:prop>
  <c:filter><c:comp-filter name=\"VCALENDAR\"><c:comp-filter name=\"VEVENT\">
    <c:time-range start=\"$start\" end=\"$end\"/>
  </c:comp-filter></c:comp-filter></c:filter>
</c:calendar-query>"
for cal in $EXPECT_CALENDARS; do
  want=207
  for broken in $EXPECT_EXPAND_FAILS; do
    if [ "$broken" = "$cal" ]; then want=500; fi
  done
  code=$(curl -sS -o /dev/null -w '%{http_code}' -u "$user:$pass" -X REPORT -H 'Depth: 1' \
    -H 'Content-Type: application/xml; charset=utf-8' --data "$query_expand" "$home/$cal/")
  [ "$code" = "$want" ] || fail "REPORT with expand on $cal: HTTP $code, expected $want"
  echo "baikal: REPORT $cal with expand ok (HTTP $code)"
done

# 4. To-dos: all, with the expected fields, and only the open ones.
all=$(dav REPORT 1 "$home/tasks/" '<?xml version="1.0" encoding="utf-8"?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><d:getetag/><c:calendar-data/></d:prop>
  <c:filter>
    <c:comp-filter name="VCALENDAR"><c:comp-filter name="VTODO"/></c:comp-filter>
  </c:filter>
</c:calendar-query>')
n_all=$(count "$all" 'BEGIN:VTODO')
if [ -n "$EXPECT_TODOS" ] && [ "$n_all" -ne "$EXPECT_TODOS" ]; then
  fail "expected $EXPECT_TODOS VTODOs, got $n_all"
fi
for field in $EXPECT_TODO_FIELDS; do
  printf '%s' "$all" | grep -q "$field" || fail "no VTODO with $field"
done
echo "baikal: REPORT calendar-query VTODO ok ($n_all to-dos)"

open=$(dav REPORT 1 "$home/tasks/" '<?xml version="1.0" encoding="utf-8"?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><d:getetag/><c:calendar-data/></d:prop>
  <c:filter>
    <c:comp-filter name="VCALENDAR">
      <c:comp-filter name="VTODO">
        <c:prop-filter name="COMPLETED"><c:is-not-defined/></c:prop-filter>
      </c:comp-filter>
    </c:comp-filter>
  </c:filter>
</c:calendar-query>')
n_open=$(count "$open" 'BEGIN:VTODO')
if [ -n "$EXPECT_OPEN_TODOS" ] && [ "$n_open" -ne "$EXPECT_OPEN_TODOS" ]; then
  fail "expected $EXPECT_OPEN_TODOS open VTODOs, got $n_open"
fi
echo "baikal: REPORT open VTODOs ok ($n_open to-dos)"

echo "baikal: all good"

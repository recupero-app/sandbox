#!/bin/sh
# Checks the running Baïkal mock over CalDAV with curl: discovers the
# calendars with PROPFIND and fetches the to-dos with REPORT. The counts and
# fields are checked only for the `default` scenario. Exits non-zero if
# anything is missing. Needs curl and grep.
set -eu

# Test account from sandbox.env in the repository root.
# shellcheck source=SCRIPTDIR/../../sandbox.env
. "$(dirname "$0")/../../sandbox.env"

base="${BAIKAL_URL:-http://127.0.0.1:${BAIKAL_PORT:-8800}/dav.php}"
user="$RECUPERO_SANDBOX_USER"
pass="$RECUPERO_SANDBOX_PASSWORD"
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

# 1. Calendar home: both collections, tasks supports VTODO.
home_xml=$(dav PROPFIND 1 "$home/" '<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop>
    <d:displayname/>
    <d:resourcetype/>
    <c:supported-calendar-component-set/>
  </d:prop>
</d:propfind>')
printf '%s' "$home_xml" | grep -q "/calendars/$user/tasks/" || fail "no tasks calendar"
printf '%s' "$home_xml" | grep -q "/calendars/$user/personal/" || fail "no personal calendar"
printf '%s' "$home_xml" | grep -q 'name="VTODO"' || fail "no calendar supports VTODO"
echo "baikal: PROPFIND $home/ ok (tasks, personal; VTODO supported)"

# 2. All to-dos in the tasks calendar.
all=$(dav REPORT 1 "$home/tasks/" '<?xml version="1.0" encoding="utf-8"?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><d:getetag/><c:calendar-data/></d:prop>
  <c:filter>
    <c:comp-filter name="VCALENDAR"><c:comp-filter name="VTODO"/></c:comp-filter>
  </c:filter>
</c:calendar-query>')
n_all=$(count "$all" 'BEGIN:VTODO')
if printf '%s' "$all" | grep -q '{{'; then fail "unexpanded date placeholder"; fi
echo "baikal: REPORT calendar-query VTODO ok ($n_all to-dos)"

if [ "$scenario" != default ]; then
  echo "baikal: scenario $scenario, skipping the checks for the default data"
  echo "baikal: all good"
  exit 0
fi

[ "$n_all" -eq 7 ] || fail "expected 7 VTODOs, got $n_all"
for field in 'DUE:' 'DUE;VALUE=DATE:' 'PRIORITY:' 'X-ESTIMATED-DURATION:' 'DURATION:' 'STATUS:COMPLETED'; do
  printf '%s' "$all" | grep -q "$field" || fail "no VTODO with $field"
done

# 3. Only open to-dos (no COMPLETED property).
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
[ "$n_open" -eq 6 ] || fail "expected 6 open VTODOs, got $n_open"
echo "baikal: REPORT open VTODOs ok ($n_open to-dos)"

echo "baikal: all good"

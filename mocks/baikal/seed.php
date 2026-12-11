<?php
// Seeds the Baïkal mock: configuration, SQLite schema, test user and the
// data of one scenario from scenarios/ or SANDBOX_SCENARIOS_DIR. It runs in
// the one-shot `baikal-seed` service of compose.yaml, inside the Baïkal
// image, and uses sabre/dav's own PDO backend so the stored objects look
// exactly like ones written over CalDAV.
//
// Idempotent: if the database already exists, nothing is changed. To start
// over, remove the volumes (see reset.sh in the repository root).

declare(strict_types=1);

const SEED_DIR      = '/seed';
const SCENARIOS_DIR = '/scenarios';
// SANDBOX_SCENARIOS_DIR, see compose.yaml. Without it, the same folder as
// SCENARIOS_DIR. Searched first, so its scenarios win on a name clash.
const EXTERNAL_SCENARIOS_DIR = '/scenarios-external';
const BAIKAL_ROOT   = '/var/www/baikal';
const CONFIG_FILE = BAIKAL_ROOT . '/config/baikal.yaml';
const DB_FILE     = BAIKAL_ROOT . '/Specific/db/db.sqlite';
const INSTALL_LOCK = BAIKAL_ROOT . '/Specific/INSTALL_DISABLED';
const REALM       = 'BaikalDAV';

// Calendars every scenario has, so clients always find them, even empty:
// URI => [display name, components]. Every other folder in the scenario
// becomes a calendar of its own (see calendars()).
const BASE_CALENDARS = [
    'tasks'    => ['Tasks', ['VTODO']],
    'personal' => ['Personal', ['VEVENT']],
];

require BAIKAL_ROOT . '/vendor/autoload.php';
require_once BAIKAL_ROOT . '/Core/Distrib.php'; // BAIKAL_VERSION

function say(string $msg): void
{
    fwrite(STDOUT, "seed: $msg\n");
}

// Sample dates are relative to the seed date, so the data never goes stale:
// `{{DAY+3}}` becomes the date three days after it as YYYYMMDD (UTC). The
// seed date is today unless SEED_DATE (YYYY-MM-DD) is set.
function seedDate(): DateTimeImmutable
{
    $utc = new DateTimeZone('UTC');
    $env = getenv('SEED_DATE');
    if ($env === false || $env === '') {
        return new DateTimeImmutable('today', $utc);
    }
    $date = DateTimeImmutable::createFromFormat('!Y-m-d', $env, $utc);
    if ($date === false || $date->format('Y-m-d') !== $env) {
        fwrite(STDERR, "seed: SEED_DATE must be YYYY-MM-DD, got '$env'\n");
        exit(1);
    }
    return $date;
}

// A required setting from the environment. The test account comes from
// sandbox.env in the repository root, through env_file in compose.yaml.
function env(string $name): string
{
    $value = getenv($name);
    if ($value === false || $value === '') {
        fwrite(STDERR, "seed: $name is not set (see sandbox.env)\n");
        exit(1);
    }
    return $value;
}

// The scenario folder, from SCENARIO (default `default`): from the external
// scenarios folder if it has one of that name, else from scenarios/.
function scenarioDir(): string
{
    $name = getenv('SCENARIO');
    if ($name === false || $name === '') {
        $name = 'default';
    }
    if (preg_match('/^[a-z0-9][a-z0-9-]*$/', $name)) {
        foreach ([EXTERNAL_SCENARIOS_DIR, SCENARIOS_DIR] as $root) {
            if (is_dir("$root/$name")) {
                return "$root/$name";
            }
        }
    }
    fwrite(STDERR, "seed: no scenario '$name' in scenarios/ or SANDBOX_SCENARIOS_DIR\n");
    exit(1);
}

// The calendars to create: the base calendars plus one per folder of the
// scenario, named after the folder. An extra calendar supports the
// components its files contain, VEVENT if it is empty.
function calendars(string $scenario): array
{
    $calendars = BASE_CALENDARS;
    $dirs = glob("$scenario/*", GLOB_ONLYDIR) ?: [];
    sort($dirs);
    foreach ($dirs as $dir) {
        $uri = basename($dir);
        if (isset($calendars[$uri])) {
            continue;
        }
        if (!preg_match('/^[a-z0-9][a-z0-9-]*$/', $uri)) {
            fwrite(STDERR, "seed: calendar folder '$uri' must use a-z, 0-9 and -\n");
            exit(1);
        }
        $components = [];
        foreach (glob("$dir/*.ics") ?: [] as $file) {
            preg_match_all('/^BEGIN:(VEVENT|VTODO|VJOURNAL)\r?$/m', file_get_contents($file), $m);
            $components = array_merge($components, $m[1]);
        }
        $components = array_values(array_unique($components)) ?: ['VEVENT'];
        sort($components);
        $calendars[$uri] = [ucfirst($uri), $components];
    }
    return $calendars;
}

function expandDates(string $data, DateTimeImmutable $base): string
{
    return preg_replace_callback(
        '/\{\{DAY([+-]\d+)\}\}/',
        fn (array $m) => $base->modify($m[1] . ' days')->format('Ymd'),
        $data
    );
}

if (!is_file(CONFIG_FILE)) {
    $config = str_replace('{{BAIKAL_VERSION}}', BAIKAL_VERSION, file_get_contents(SEED_DIR . '/baikal.yaml'));
    file_put_contents(CONFIG_FILE, $config) !== false or exit(1);
    say('wrote ' . CONFIG_FILE . ' for Baïkal ' . BAIKAL_VERSION);
}

// Lock the web installer, as Baïkal does after a manual installation.
if (!is_file(INSTALL_LOCK)) {
    touch(INSTALL_LOCK) or exit(1);
}

if (is_file(DB_FILE)) {
    say('database exists, nothing to do (run reset.sh to start over)');
    exit(0);
}

$username = env('CALDAV_SANDBOX_USER');
$password = env('CALDAV_SANDBOX_PASSWORD');
$scenario = scenarioDir();
$base = seedDate();
say('scenario ' . basename($scenario) . ', seed date ' . $base->format('Y-m-d'));

// Build into a temporary file and move it into place at the end, so an
// interrupted run never leaves a half-seeded database behind.
@mkdir(dirname(DB_FILE), 0755, true);
$tmp = DB_FILE . '.tmp';
@unlink($tmp);
$pdo = new PDO('sqlite:' . $tmp, null, null, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$pdo->exec(file_get_contents(BAIKAL_ROOT . '/Core/Resources/Db/SQLite/db.sql'));

$principal = 'principals/' . $username;
$pdo->prepare('INSERT INTO users (username, digesta1) VALUES (?, ?)')
    ->execute([$username, md5($username . ':' . REALM . ':' . $password)]);
$pdo->prepare('INSERT INTO principals (uri, email, displayname) VALUES (?, ?, ?)')
    ->execute([$principal, null, 'Alex (test user)']);
say('created user ' . $username);

$backend = new Sabre\CalDAV\Backend\PDO($pdo);
foreach (calendars($scenario) as $uri => [$name, $components]) {
    $props = [
        '{DAV:}displayname' => $name,
        '{urn:ietf:params:xml:ns:caldav}supported-calendar-component-set'
            => new Sabre\CalDAV\Xml\Property\SupportedCalendarComponentSet($components),
    ];
    // Optional calendar-timezone, stored as is. Baïkal's admin UI stores a
    // bare identifier such as `Europe/Berlin` there, which breaks <c:expand>.
    $tzFile = "$scenario/$uri/timezone.txt";
    if (is_file($tzFile)) {
        $props['{urn:ietf:params:xml:ns:caldav}calendar-timezone'] = trim(file_get_contents($tzFile));
    }
    [$calendarId] = $backend->createCalendar($principal, $uri, $props);
    $files = glob("$scenario/$uri/*.ics") ?: [];
    sort($files);
    foreach ($files as $file) {
        // iCalendar wants CRLF line endings; the repository stores LF.
        $data = expandDates(file_get_contents($file), $base);
        $data = str_replace("\n", "\r\n", str_replace("\r\n", "\n", $data));
        Sabre\VObject\Reader::read($data); // fail early on a broken sample
        $backend->createCalendarObject([$calendarId, 0], basename($file), $data);
    }
    say(sprintf('created calendar %s (%s) with %d objects', $uri, implode(',', $components), count($files)));
}

$pdo = null;
rename($tmp, DB_FILE) or exit(1);
say('wrote ' . DB_FILE);

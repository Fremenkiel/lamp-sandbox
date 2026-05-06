<?php
// Example site — proves the stack works.
// Probes DB + Redis + Mailpit, then dumps phpinfo().

declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');

function probe(string $label, callable $fn): array {
    try {
        $detail = $fn();
        return [$label, true, $detail];
    } catch (\Throwable $e) {
        return [$label, false, $e->getMessage()];
    }
}

$siteName = 'example';

$results = [
    probe('MySQL (mysql:3306)', function () use ($siteName) {
        $pdo = new PDO(
            "mysql:host=mysql;port=3306;dbname={$siteName};charset=utf8mb4",
            $siteName,
            $siteName,
            [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_TIMEOUT => 3]
        );
        $row = $pdo->query('SELECT VERSION() AS v')->fetch(PDO::FETCH_ASSOC);
        return 'connected, server version ' . $row['v'];
    }),
    probe('Redis (redis:6379)', function () {
        if (!class_exists('Redis')) {
            throw new RuntimeException('php-redis extension not loaded');
        }
        $r = new Redis();
        $r->connect('redis', 6379, 2.0);
        $r->set('sandbox:probe', (string) time());
        return 'PONG = ' . ($r->ping() ?: 'OK');
    }),
    probe('Mailpit SMTP (mailpit:1025)', function () {
        $fp = @fsockopen('mailpit', 1025, $errno, $errstr, 2.0);
        if (!$fp) {
            throw new RuntimeException("fsockopen failed: $errstr ($errno)");
        }
        $banner = trim((string) fgets($fp, 1024));
        fclose($fp);
        return 'banner: ' . ($banner !== '' ? $banner : '(empty)');
    }),
    probe('Mailpit HTTP UI (mailpit:8025)', function () {
        $ctx = stream_context_create(['http' => ['timeout' => 2]]);
        $body = @file_get_contents('http://mailpit:8025/', false, $ctx);
        if ($body === false) {
            throw new RuntimeException('HTTP fetch failed');
        }
        return 'reachable (' . strlen($body) . ' bytes)';
    }),
];

?><!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>php-sandbox — example site</title>
<style>
    body  { font-family: -apple-system, system-ui, sans-serif; max-width: 880px; margin: 2rem auto; padding: 0 1rem; }
    h1    { margin-bottom: 0.25rem; }
    .meta { color: #666; margin-bottom: 1.5rem; }
    table { border-collapse: collapse; width: 100%; margin-bottom: 2rem; }
    th, td { padding: 0.6rem 0.8rem; border-bottom: 1px solid #eee; text-align: left; vertical-align: top; }
    .ok    { color: #0a7d1c; font-weight: 600; }
    .fail  { color: #c00; font-weight: 600; }
    code   { background: #f4f4f4; padding: 0.1rem 0.3rem; border-radius: 3px; }
    details summary { cursor: pointer; margin: 1rem 0; font-weight: 600; }
</style>
</head>
<body>

<h1>php-sandbox &mdash; example site</h1>
<p class="meta">
    PHP <?= htmlspecialchars(PHP_VERSION) ?> &middot;
    SAPI <?= htmlspecialchars(PHP_SAPI) ?> &middot;
    host <?= htmlspecialchars($_SERVER['HTTP_HOST'] ?? 'unknown') ?>
</p>

<h2>Connectivity probes</h2>
<table>
    <thead><tr><th>Service</th><th>Status</th><th>Detail</th></tr></thead>
    <tbody>
    <?php foreach ($results as [$label, $ok, $detail]): ?>
        <tr>
            <td><?= htmlspecialchars($label) ?></td>
            <td class="<?= $ok ? 'ok' : 'fail' ?>"><?= $ok ? 'OK' : 'FAIL' ?></td>
            <td><code><?= htmlspecialchars($detail) ?></code></td>
        </tr>
    <?php endforeach; ?>
    </tbody>
</table>

<details>
    <summary>Show phpinfo()</summary>
    <?php phpinfo(); ?>
</details>

</body>
</html>

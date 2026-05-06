# lamp-sandbox

Docker-based LAMP sandbox for testing PHP version upgrades and debugging WordPress / legacy PHP sites locally on macOS.

- **5 PHP versions side by side**: 7.4, 8.1, 8.2, 8.3, 8.4 (each `php:<ver>-apache` with mod_php).
- **Shared MySQL 8.0**, phpMyAdmin, Mailpit (mail catcher), Redis.
- **Multi-tenant**: drop a directory under `./sites/` and a vhost appears at `https://<name>.localhost:80XX`. No config edits, no restarts.
- **HTTPS** with a self-signed wildcard cert (`mkcert` upgrade path documented).
- **Xdebug** wired for nvim, off by default, flipped on per container with one Make target.

---

## Table of contents

1. [Quick start](#1-quick-start)
2. [Adding a site](#2-adding-a-site)
3. [Switching PHP versions](#3-switching-php-versions)
4. [Database access](#4-database-access)
5. [Mail testing](#5-mail-testing)
6. [Xdebug + nvim debugging](#6-xdebug--nvim-debugging)
7. [HTTPS / mkcert upgrade](#7-https--mkcert-upgrade)
8. [Composer / WP-CLI usage](#8-composer--wp-cli-usage)
9. [Tearing down](#9-tearing-down)
10. [Troubleshooting](#10-troubleshooting)

---

## 1. Quick start

```bash
cp .env.example .env
make build         # one-time, ~10 min for all 5 PHP images
make up            # starts all containers
```

Browse the example site (proves DB + Redis + Mailpit connectivity):

| URL                                       | PHP    |
|-------------------------------------------|--------|
| https://example.localhost:18074           | 7.4    |
| https://example.localhost:18081           | 8.1    |
| https://example.localhost:18082           | 8.2    |
| https://example.localhost:18083           | 8.3    |
| https://example.localhost:18084           | 8.4    |
| http://example.localhost:8083             | 8.3 (HTTP) |

The first time you hit an HTTPS URL you'll need to accept the self-signed cert warning. Install `mkcert` (see [section 7](#7-https--mkcert-upgrade)) to get rid of the warning permanently.

`*.localhost` resolves to `127.0.0.1` automatically on macOS — no `/etc/hosts` edits.

---

## 2. Adding a site

### The easy way

```bash
make new-site NAME=foo
```

This:

1. Creates `./sites/foo/public/index.php` with `<?php phpinfo();`.
2. Creates MySQL DB + user + password, all named `foo`.
3. The vhost is live immediately at `https://foo.localhost:8083` (or any of the per-version ports below).

### The manual way

```bash
mkdir -p sites/foo/public
echo '<?php phpinfo();' > sites/foo/public/index.php
make db-sync                      # creates DB + user named "foo"
```

Then visit `https://foo.localhost:8083`.

### Docroot resolution

For a site at `./sites/<name>/`:
- If `./sites/<name>/public/` exists, that's the docroot (modern Composer / Laravel / WP-bedrock layout).
- Otherwise the docroot is `./sites/<name>/` itself (classic WP / legacy app layout).

Switching is automatic per request — no config to edit.

### Naming rules

Site directory names must be **alphanumeric + underscore**, starting with a letter or underscore. No dots, dashes, or spaces. (MySQL identifier rule, plus mod_vhost_alias takes the first dotted component of the host header.)

---

## 3. Switching PHP versions

Same site code, different port. Just change the port number in the URL.

| PHP     | HTTP            | HTTPS              | Container        |
|---------|-----------------|--------------------|------------------|
| **7.4** | `:8074`         | `:18074`           | `sandbox-php74`  |
| **8.1** | `:8081`         | `:18081`           | `sandbox-php81`  |
| **8.2** | `:8082`         | `:18082`           | `sandbox-php82`  |
| **8.3** | `:8083`         | `:18083`           | `sandbox-php83`  |
| **8.4** | `:8084`         | `:18084`           | `sandbox-php84`  |

So `https://wp-client.localhost:8074` runs the same code under PHP 7.4 that `https://wp-client.localhost:8084` runs under PHP 8.4. Useful for upgrade testing.

---

## 4. Database access

- **phpMyAdmin**: http://localhost:8080
- **MySQL CLI**: `make mysql` (drops you into a root shell inside the MySQL container)
- **From the host**: `mysql -h 127.0.0.1 -P 3306 -u root -proot`
- **From inside a PHP container**: host = `mysql`, port = `3306`

### Convention

For each directory under `./sites/`, a DB + user is auto-created on first MySQL boot:

| Field        | Value                  |
|--------------|------------------------|
| DB name      | `<sitename>`           |
| Username     | `<sitename>`           |
| Password     | `<sitename>`           |

So `./sites/foo/` gets DB `foo`, user `foo`, password `foo`. Local sandbox only — fine for development.

Root password is in `.env` (`MYSQL_ROOT_PASSWORD`, default `root`).

### Adding sites after first boot

`/docker-entrypoint-initdb.d/` only runs on first MySQL init. For directories you add later:

```bash
make db-sync
```

This re-runs the seed script against the running MySQL. It's idempotent (uses `CREATE DATABASE IF NOT EXISTS`).

---

## 5. Mail testing

Mailpit catches everything sent by `mail()` / `wp_mail()` / `phpmailer` / etc. Nothing leaves the sandbox.

- **Web UI**: http://localhost:8025
- **SMTP** (internal): `mailpit:1025`
- **SMTP** (from host): `localhost:1025`

PHP's `sendmail_path` is configured to pipe through `msmtp` to `mailpit:1025` automatically — `mail()` Just Works in every container.

---

## 6. Xdebug + nvim debugging

Xdebug is installed in every PHP image but **disabled by default** for performance. Flip it on per container.

### Workflow

```bash
make xdebug-on PHP=83          # restart php83 with XDEBUG_MODE=debug,develop
# ... debug ...
make xdebug-off PHP=83         # back to normal perf
```

### Triggering a debug session

`xdebug.start_with_request = trigger`, so Xdebug **only** attaches when the request carries a trigger. Three ways:

1. **URL parameter**: append `?XDEBUG_TRIGGER=1` to any URL.
   `https://foo.localhost:8083/wp-admin/?XDEBUG_TRIGGER=1`
2. **Cookie**: set `XDEBUG_TRIGGER=1` cookie via DevTools, or use the [Xdebug helper browser extension](https://xdebug.org/docs/step_debug#browser-extensions) (Chrome / Firefox).
3. **CLI**: `XDEBUG_TRIGGER=1 php some-script.php` (when running PHP via `make shell`).

### Path mapping

The debugger needs to know that `/var/www/sites/foo` inside the container is `./sites/foo` on the host. Configure your nvim plugin's path map accordingly.

| Container path                         | Host path                                                |
|----------------------------------------|----------------------------------------------------------|
| `/var/www/sites/<name>`                | `/Users/kevinwagner/php-sandbox/sites/<name>`            |

### Option A: nvim-dap-php (recommended)

Lazy.nvim spec:

```lua
{
  "mfussenegger/nvim-dap",
  dependencies = {
    "rcarriga/nvim-dap-ui",
    "nvim-neotest/nvim-nio",
  },
  config = function()
    local dap = require("dap")

    -- Xdebug 3 over DBGp.
    dap.adapters.php = {
      type    = "executable",
      command = "node",
      args    = { vim.fn.stdpath("data") .. "/mason/packages/php-debug-adapter/extension/out/phpDebug.js" },
    }

    dap.configurations.php = {
      {
        type        = "php",
        request     = "launch",
        name        = "Listen for Xdebug (php-sandbox)",
        port        = 9003,
        pathMappings = {
          -- container path = host path
          ["/var/www/sites"] = vim.fn.getcwd() .. "/sites",
        },
        hostname    = "0.0.0.0",
      },
    }

    require("dapui").setup()
  end,
}
```

Install `php-debug-adapter` via Mason: `:MasonInstall php-debug-adapter`.

Usage:

1. Open a PHP file, set a breakpoint: `:lua require'dap'.toggle_breakpoint()`
2. Start listening: `:lua require'dap'.continue()`
3. In your browser, hit the URL with `?XDEBUG_TRIGGER=1`.
4. nvim-dap stops at your breakpoint. Step with `:lua require'dap'.step_over()` etc.

### Option B: vdebug (fallback / classic)

```vim
" vim-plug
Plug 'vim-vdebug/vdebug'
```

```vim
let g:vdebug_options = {
\   'port': 9003,
\   'idekey': 'nvim',
\   'server': '',
\   'path_maps': {
\       '/var/www/sites': expand('~/php-sandbox/sites'),
\   },
\   'debug_window_level': 0,
\   'debug_file_level': 0,
\   'debug_file': '',
\   'watch_window_style': 'expanded',
\   'marker_default': '⬦',
\   'marker_closed_tree': '▸',
\   'marker_open_tree': '▾',
\}
```

Usage: `<F5>` to listen, hit a URL with `?XDEBUG_TRIGGER=1`, `<F10>` for breakpoint, `<F11>` step into, `<F12>` step over.

### Common gotchas

- **macOS**: `xdebug.client_host = host.docker.internal` — already set. This is what lets the container reach your host nvim.
- **Linux**: docker-compose adds `host.docker.internal:host-gateway` via `extra_hosts`, so the same hostname works on Linux too.
- **Firewall**: macOS may prompt to allow incoming connections on port 9003 the first time. Allow it.
- **Xdebug 3 vs 2**: this sandbox uses Xdebug 3. Old configs with `xdebug.remote_host` / `remote_port` are Xdebug 2 syntax and will be silently ignored.
- **PHP 7.4** is pinned to Xdebug 3.1.6 (the last release supporting 7.4). Same protocol, same nvim config.
- **Nothing breaking?** Tail `logs/<ver>/xdebug.log` to see whether Xdebug is attempting to connect.

---

## 7. HTTPS / mkcert upgrade

Each PHP image bakes a self-signed wildcard cert for `*.localhost` at build time, so HTTPS works out of the box (with a browser warning). To kill the warning, install [mkcert](https://github.com/FiloSottile/mkcert):

```bash
brew install mkcert nss
mkcert -install
mkcert -cert-file ./certs/cert.pem -key-file ./certs/key.pem '*.localhost' localhost 127.0.0.1 ::1
make down && make up
```

The PHP containers prefer `./certs/cert.pem` + `./certs/key.pem` when both exist (mounted at `/certs/`); otherwise they fall back to the baked-in cert. `make mkcert-install` prints these instructions any time.

---

## 8. Composer / WP-CLI usage

Both are installed in every PHP image.

```bash
make shell PHP=83
# inside the container:
cd /var/www/sites/foo
composer install
composer require monolog/monolog
wp core download
wp core install --url=foo.localhost --title=Foo --admin_user=admin --admin_password=admin --admin_email=admin@foo.localhost
wp plugin list
```

Run the same site under PHP 7.4:

```bash
make shell PHP=74
cd /var/www/sites/foo
composer install        # uses 7.4 platform constraints
```

---

## 9. Tearing down

| Command       | Effect                                                                    |
|---------------|---------------------------------------------------------------------------|
| `make down`   | Stop containers. **Volumes preserved** (DB data survives).                |
| `make nuke`   | Stop containers AND wipe the `mysql_data` volume. **Everything is gone.** |
| `make build`  | Rebuild images (after editing the Dockerfile or PHP version pins).        |

---

## 10. Troubleshooting

### "Port already in use"

Something else is using one of the sandbox's ports. Find what:

```bash
lsof -nP -iTCP:8083 -sTCP:LISTEN
lsof -nP -iTCP:3306 -sTCP:LISTEN
```

Kill it, or remap the port in `docker-compose.yml`.

### A new site directory isn't showing up at `<name>.localhost:80XX`

- The directory name must match `^[a-zA-Z_][a-zA-Z0-9_]*$` (no dots, dashes, or spaces). mod_vhost_alias splits on `.` and the first segment becomes the site name; underscores are also legal in MySQL identifiers.
- Run `make db-sync` to make sure the DB+user got created.
- HTTPS browser cache can be sticky after switching certs — try a hard reload or incognito window.

### `*.localhost` not resolving (Linux)

macOS resolves `*.localhost` to 127.0.0.1 by default. Most Linux distros do too via systemd-resolved or `nss-myhostname`, but if yours doesn't, either:

- Add an entry per site to `/etc/hosts`: `127.0.0.1 example.localhost foo.localhost`, or
- Install `dnsmasq` and forward `*.localhost` to 127.0.0.1.

### See what a service is doing

```bash
docker compose logs mysql
docker compose logs php83
docker compose logs mailpit
make logs PHP=83          # tails Apache + PHP error + Xdebug logs for php83
```

### Xdebug not stopping at breakpoints

- Confirm Xdebug is actually on: `make shell PHP=83` then `php -m | grep -i xdebug` and check `php -i | grep xdebug.mode`.
- Confirm the request carries the trigger: `?XDEBUG_TRIGGER=1` in the URL is the simplest way.
- Tail `logs/83/xdebug.log` while triggering — Xdebug logs every connection attempt and any path-map mismatches.
- Verify your nvim path map matches the container path (`/var/www/sites`, **not** `/var/www/html`).

### Reset everything

```bash
make nuke      # stop + wipe MySQL volume
make build     # rebuild images
make up        # back up
```

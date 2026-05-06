# php-sandbox — ergonomics for the LAMP sandbox.
#
# Common:
#   make up                     # start everything
#   make logs PHP=83            # tail PHP 8.3 container logs
#   make shell PHP=83           # bash into PHP 8.3 container
#   make new-site NAME=foo      # scaffold ./sites/foo + create DB+user
#   make xdebug-on PHP=83       # turn on Xdebug for PHP 8.3
#
# `make help` lists everything.

SHELL          := /usr/bin/env bash
.DEFAULT_GOAL  := help

PHP            ?=
NAME           ?=
COMPOSE        := docker compose

# Resolve a PHP version like "83" -> service "php83".
ifeq ($(PHP),)
SERVICE        :=
else
SERVICE        := php$(PHP)
endif

# Pull MYSQL_ROOT_PASSWORD from .env if present, else default to "root".
ROOT_PW        := $(shell grep -E '^MYSQL_ROOT_PASSWORD=' .env 2>/dev/null | cut -d= -f2- || echo root)
ROOT_PW        := $(if $(ROOT_PW),$(ROOT_PW),root)

## help: list available targets
.PHONY: help
help:
	@echo "php-sandbox targets:"
	@echo ""
	@grep -E '^## ' Makefile | sed 's/^## /  /'
	@echo ""
	@echo "PHP versions: 74, 81, 82, 83, 84  (use PHP=83 etc.)"

## up: start everything (docker compose up -d)
.PHONY: up
up:
	$(COMPOSE) up -d

## down: stop everything (volumes preserved)
.PHONY: down
down:
	$(COMPOSE) down

## nuke: stop everything AND wipe DB volume
.PHONY: nuke
nuke:
	$(COMPOSE) down -v

## build: rebuild all images
.PHONY: build
build:
	$(COMPOSE) build

## ps: list running containers
.PHONY: ps
ps:
	$(COMPOSE) ps

## logs: tail logs (PHP=83 for one version, or unset for all)
.PHONY: logs
logs:
ifeq ($(PHP),)
	$(COMPOSE) logs -f --tail=200
else
	@echo "Tailing logs/$(PHP)/ (Apache + PHP error + Xdebug)"
	@touch logs/$(PHP)/error.log logs/$(PHP)/access.log logs/$(PHP)/php_error.log logs/$(PHP)/xdebug.log 2>/dev/null || true
	@tail -F logs/$(PHP)/error.log logs/$(PHP)/access.log logs/$(PHP)/php_error.log logs/$(PHP)/xdebug.log
endif

## shell: bash into a PHP container (requires PHP=83)
.PHONY: shell
shell:
	@test -n "$(PHP)" || (echo "Usage: make shell PHP=83" && exit 1)
	$(COMPOSE) exec $(SERVICE) bash

## mysql: open mysql client into the DB
.PHONY: mysql
mysql:
	$(COMPOSE) exec mysql mysql -uroot -p$(ROOT_PW)

## new-site: scaffold ./sites/NAME/public/index.php + create DB+user (requires NAME=foo)
.PHONY: new-site
new-site:
	@test -n "$(NAME)" || (echo "Usage: make new-site NAME=foo" && exit 1)
	@if [[ ! "$(NAME)" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$$ ]]; then \
		echo "ERROR: NAME must be alnum + underscore (no dots/dashes/spaces)"; exit 1; \
	fi
	@mkdir -p sites/$(NAME)/public
	@if [[ ! -f sites/$(NAME)/public/index.php ]]; then \
		printf '<?php\n// %s — scaffolded by make new-site\nphpinfo();\n' "$(NAME)" > sites/$(NAME)/public/index.php; \
		echo "Created sites/$(NAME)/public/index.php"; \
	else \
		echo "sites/$(NAME)/public/index.php already exists, leaving alone"; \
	fi
	@$(MAKE) --no-print-directory db-sync
	@echo ""
	@echo "Done. Try: https://$(NAME).localhost:8083  (PHP 8.3)"

## db-sync: re-run DB auto-seed against running MySQL (catches sites added post-init)
.PHONY: db-sync
db-sync:
	@$(COMPOSE) exec -T -e MYSQL_HOST=127.0.0.1 -e MYSQL_ROOT_PASSWORD=$(ROOT_PW) mysql \
		bash /docker-entrypoint-initdb.d/01-seed-site-dbs.sh

## xdebug-on: enable Xdebug in PHP container (requires PHP=83)
.PHONY: xdebug-on
xdebug-on:
	@test -n "$(PHP)" || (echo "Usage: make xdebug-on PHP=83" && exit 1)
	@echo "Enabling Xdebug in $(SERVICE) (mode=debug,develop)..."
	XDEBUG_MODE=debug,develop $(COMPOSE) up -d --no-deps $(SERVICE)
	@echo "Xdebug ON. Trigger a session: append ?XDEBUG_TRIGGER=1 to a URL."

## xdebug-off: disable Xdebug in PHP container (requires PHP=83)
.PHONY: xdebug-off
xdebug-off:
	@test -n "$(PHP)" || (echo "Usage: make xdebug-off PHP=83" && exit 1)
	@echo "Disabling Xdebug in $(SERVICE)..."
	XDEBUG_MODE=off $(COMPOSE) up -d --no-deps $(SERVICE)
	@echo "Xdebug OFF."

## mkcert-install: print mkcert upgrade instructions (does not run anything)
.PHONY: mkcert-install
mkcert-install:
	@echo "Upgrade self-signed cert to a trusted local cert via mkcert:"
	@echo ""
	@echo "  brew install mkcert nss"
	@echo "  mkcert -install"
	@echo "  mkcert -cert-file ./certs/cert.pem -key-file ./certs/key.pem '*.localhost' localhost 127.0.0.1 ::1"
	@echo "  make down && make up"
	@echo ""
	@echo "Containers prefer ./certs/cert.pem + ./certs/key.pem when both exist."

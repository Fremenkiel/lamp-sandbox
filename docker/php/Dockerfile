# syntax=docker/dockerfile:1.6
ARG PHP_VERSION=8.3

# ---- Composer stage (multi-stage; simpler than curl install) ----
FROM composer:latest AS composer

# ---- Main image ----
FROM php:${PHP_VERSION}-apache

ARG PHP_VERSION
ENV PHP_VERSION=${PHP_VERSION}

# Default Xdebug mode (off keeps perf normal). Override per container at runtime.
ENV XDEBUG_MODE=off
ENV XDEBUG_IDEKEY=nvim
ENV XDEBUG_CLIENT_HOST=host.docker.internal
ENV XDEBUG_CLIENT_PORT=9003

# Apache modules + system deps for PHP extensions.
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        ca-certificates curl less vim git unzip bash procps \
        libicu-dev libzip-dev libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libxml2-dev libonig-dev libxslt1-dev \
        libcurl4-openssl-dev openssl default-mysql-client msmtp msmtp-mta \
        ; \
    rm -rf /var/lib/apt/lists/*

# Configure GD with freetype + jpeg (handles PHP 7.4 vs 8.x flag differences).
RUN set -eux; \
    if php -r 'exit(version_compare(PHP_VERSION, "7.4", "<") ? 0 : 1);'; then \
        docker-php-ext-configure gd --with-freetype-dir=/usr --with-jpeg-dir=/usr; \
    else \
        docker-php-ext-configure gd --with-freetype --with-jpeg; \
    fi; \
    docker-php-ext-install -j"$(nproc)" \
        pdo_mysql mysqli gd intl zip bcmath mbstring opcache exif soap

# Xdebug — pin to 3.1.x for PHP 7.4 (last compatible series), latest stable for 8.x.
RUN set -eux; \
    if php -r 'exit(version_compare(PHP_VERSION, "8.0", "<") ? 0 : 1);'; then \
        pecl install xdebug-3.1.6; \
    else \
        pecl install xdebug; \
    fi; \
    docker-php-ext-enable xdebug

# Redis extension (for connectivity probe in example site).
RUN pecl install redis && docker-php-ext-enable redis

# Apache modules: rewrite, vhost_alias, ssl, headers.
RUN a2enmod rewrite vhost_alias ssl headers

# Composer (latest, copied from composer:latest stage).
COPY --from=composer /usr/bin/composer /usr/local/bin/composer

# WP-CLI (download phar, chmod, /usr/local/bin/wp).
RUN set -eux; \
    curl -fsSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar; \
    chmod +x /usr/local/bin/wp

# msmtp config — pipe PHP sendmail to Mailpit.
RUN set -eux; \
    printf '%s\n' \
        'defaults' \
        'auth off' \
        'tls off' \
        'logfile /var/log/msmtp.log' \
        '' \
        'account mailpit' \
        'host mailpit' \
        'port 1025' \
        'from sandbox@localhost' \
        '' \
        'account default : mailpit' \
        > /etc/msmtprc; \
    chmod 644 /etc/msmtprc; \
    touch /var/log/msmtp.log; chmod 666 /var/log/msmtp.log

# PHP overrides + Xdebug ini.
COPY php-overrides.ini /usr/local/etc/php/conf.d/zz-php-overrides.ini
COPY xdebug.ini /usr/local/etc/php/conf.d/zz-xdebug.ini

# Apache vhost (mod_vhost_alias, HTTP + HTTPS).
COPY apache-vhost.conf /etc/apache2/sites-available/000-default.conf
COPY apache-vhost.conf /etc/apache2/sites-available/default-ssl.conf
RUN a2dissite 000-default && a2ensite 000-default && a2ensite default-ssl

# Apache must listen on both 80 and 443 inside the container.
RUN set -eux; \
    printf '%s\n' 'Listen 80' 'Listen 443' > /etc/apache2/ports.conf

# Cert generation script + entrypoint wrapper.
COPY gen-cert.sh /usr/local/bin/gen-cert.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/gen-cert.sh /usr/local/bin/entrypoint.sh

# Bake a self-signed *.localhost cert into the image. Mount-time override via /certs.
RUN mkdir -p /etc/apache2/ssl && /usr/local/bin/gen-cert.sh /etc/apache2/ssl

# Site root (bind-mounted from host at runtime).
RUN mkdir -p /var/www/sites && chown -R www-data:www-data /var/www/sites
ENV APACHE_DOCUMENT_ROOT=/var/www/sites

# Apache logs — bind-mounted from host /logs/<ver>/ at runtime.
RUN mkdir -p /var/log/apache2 && chown -R www-data:www-data /var/log/apache2

EXPOSE 80 443

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["apache2-foreground"]

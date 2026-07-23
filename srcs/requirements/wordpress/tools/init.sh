#!/bin/bash
set -e
DB_PASS=$(cat /run/secrets/db_password)
WP_ADMIN_PASS=$(sed -n 1p /run/secrets/credentials)
WP_USER_PASS=$(sed -n 2p /run/secrets/credentials)

# Attend que MariaDB soit prête (boucle d'attente, PAS une boucle de maintien en vie)
until mariadb -h mariadb -u "${MYSQL_USER}" -p"${DB_PASS}" -e "SELECT 1" >/dev/null 2>&1; do
    echo "Waiting for MariaDB..."
    sleep 2
done

if [ ! -f wp-config.php ]; then
    wp core download --allow-root
    wp config create --allow-root \
        --dbname="${MYSQL_DATABASE}" \
        --dbuser="${MYSQL_USER}" \
        --dbpass="${DB_PASS}" \
        --dbhost=mariadb
    wp core install --allow-root \
        --url="https://${DOMAIN_NAME}" \
        --title="${WP_TITLE}" \
        --admin_user="${WP_ADMIN_USER}" \
        --admin_password="${WP_ADMIN_PASS}" \
        --admin_email="${WP_ADMIN_EMAIL}"
    wp user create "${WP_USER}" "${WP_USER_EMAIL}" --allow-root \
        --role=author --user_pass="${WP_USER_PASS}"
    chown -R www-data:www-data /var/www/html
fi

mkdir -p /run/php
exec php-fpm8.2 -F

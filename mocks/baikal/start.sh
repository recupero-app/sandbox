#!/bin/sh
# Entrypoint of the Baïkal image (see Dockerfile): hands the data volumes to
# PHP's user, starts php-fpm in the background and nginx in the foreground.
# The seed service writes the volumes as root, so the chown is needed on
# every start.
set -eu
chown -R www-data:www-data /var/www/baikal/config /var/www/baikal/Specific
php-fpm --daemonize
exec nginx -g 'daemon off;'


#!/bin/bash
set -e

cd /var/www/html

if [ ! -f config.php ]; then
    echo "Configurando o Moodle..."

    runuser -u www-data -- php admin/cli/install.php \
        --lang=pt_br \
        --wwwroot="${MOODLE_WWWROOT}" \
        --dataroot=/var/moodledata \
        --dbtype=pgsql \
        --dbhost="${MOODLE_DATABASE_HOST}" \
        --dbport="${MOODLE_DATABASE_PORT_NUMBER}" \
        --dbname="${MOODLE_DATABASE_NAME}" \
        --dbuser="${MOODLE_DATABASE_USER}" \
        --dbpass="${MOODLE_DATABASE_PASSWORD}" \
        --fullname="${MOODLE_SITE_NAME}" \
        --shortname=Moodle \
        --adminuser="${MOODLE_USERNAME}" \
        --adminpass="${MOODLE_PASSWORD}" \
        --non-interactive \
        --agree-license

    chown www-data:www-data config.php
    chmod 640 config.php
fi

echo "Iniciando Apache..."
exec apache2-foreground

#!/bin/bash
set -e

cd /var/www/html

INSTALL_MARKER="/var/moodledata/.installation_complete"

if [ -f "$INSTALL_MARKER" ] && [ -f config.php ]; then
    echo "Moodle ja instalado."

elif [ -f "$INSTALL_MARKER" ] || [ -f config.php ]; then
    echo "ERRO: Instalacao incompleta ou inconsistente."
    echo "Verifique a configuracao e o banco de dados."
    exit 1

else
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

    touch "$INSTALL_MARKER"

    echo "Instalacao concluida com sucesso."
fi

echo "Iniciando Apache..."
exec apache2-foreground

# TODO: Investigar falhas intermitentes na autenticacao inicial.

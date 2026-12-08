#!/bin/bash
set -euo pipefail
umask 077

exec > /var/log/user-data.log 2>&1

echo "=== Iniciando configuracao da EC2 ==="
echo "Data: $(date)"

echo "--- Configurando memoria swap ---"

if [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
fi

if ! swapon --show=NAME --noheadings | grep -qx /swapfile; then
    swapon /swapfile
fi

if ! grep -q '^/swapfile ' /etc/fstab; then
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "Swap configurado com sucesso."

echo "--- Instalando Docker Engine e Git ---"

dnf install -y docker git

systemctl enable --now docker

docker --version

echo "--- Instalando Docker Compose v2 ---"

if ! docker compose version >/dev/null 2>&1; then
    if ! dnf install -y docker-compose-plugin; then
        mkdir -p /usr/local/lib/docker/cli-plugins

        curl -fSL \
            https://github.com/docker/compose/releases/download/v2.32.4/docker-compose-linux-x86_64 \
            -o /usr/local/lib/docker/cli-plugins/docker-compose

        chmod 755 /usr/local/lib/docker/cli-plugins/docker-compose
    fi
fi

docker compose version

echo "Docker e Docker Compose instalados com sucesso."

echo "--- Clonando repositorio GitHub ---"

if [ ! -d /opt/moodle-app/.git ]; then
    git clone \
        --branch feature/terraform-aws \
        --depth 1 \
        "${repo_url}" \
        /opt/moodle-app
fi

echo "Repositorio clonado com sucesso."

echo "--- Obtendo endereco publico da EC2 ---"

TOKEN=$(curl -fsS -X PUT \
    "http://169.254.169.254/latest/api/token" \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

PUBLIC_DNS=$(curl -fsS \
    -H "X-aws-ec2-metadata-token: $TOKEN" \
    "http://169.254.169.254/latest/meta-data/public-hostname")

test -n "$PUBLIC_DNS"

echo "--- Gerando arquivo de ambiente ---"

cat > /opt/moodle-app/docker/.env <<'ENVEOF'
MOODLE_DATABASE_TYPE=pgsql
MOODLE_DATABASE_HOST=${db_address}
MOODLE_DATABASE_PORT_NUMBER=${db_port}
MOODLE_DATABASE_NAME=${db_name}
MOODLE_DATABASE_USER=${db_username}
MOODLE_DATABASE_PASSWORD=${db_password_env}
MOODLE_USERNAME=${moodle_username}
MOODLE_PASSWORD=${moodle_password_env}
MOODLE_SITE_NAME=${moodle_site_name_env}
ENVEOF

printf 'MOODLE_WWWROOT=http://%s\n' "$PUBLIC_DNS" \
    >> /opt/moodle-app/docker/.env

chmod 600 /opt/moodle-app/docker/.env

echo "Arquivo de ambiente configurado com sucesso."

echo "--- Aguardando disponibilidade do RDS ---"

MAX_TRIES=60
WAIT_SECONDS=5
count=0

until timeout 5 bash -c 'echo > /dev/tcp/$1/$2' \
    _ "${db_address}" "${db_port}" 2>/dev/null; do

    count=$((count + 1))

    if [ "$count" -ge "$MAX_TRIES" ]; then
        echo "ERRO: Banco de dados RDS indisponivel."
        exit 1
    fi

    echo "Tentativa $count/$MAX_TRIES. Aguardando..."
    sleep "$WAIT_SECONDS"
done

echo "Banco de dados RDS acessivel."

echo "--- Iniciando Moodle com Docker Compose ---"

cd /opt/moodle-app/docker

if ! docker compose -f docker-compose.aws.yml up -d --build; then
    echo "ERRO: Falha ao iniciar o Moodle."
    exit 1
fi

docker compose -f docker-compose.aws.yml ps

echo "Inicializacao do container solicitada com sucesso."

echo "========================================"
echo "Configuracao da EC2 concluida."
echo "URL do Moodle: http://$PUBLIC_DNS"
echo "Data de conclusao: $(date)"
echo "========================================"

# TODO: Validar a inicializacao completa na AWS.

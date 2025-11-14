#!/bin/bash
set -e

# =============================================================================
# Установка OpenSSL 3.4.0 + GOST + OpenResty 1.21.4.4 с поддержкой GOST TLS
# Ubuntu 22.04
# =============================================================================

echo "Обновление пакетов и установка зависимостей..."
apt update
apt install -y build-essential libpcre3-dev libssl-dev zlib1g-dev git cmake curl gnupg2 lsb-release

# -----------------------------
# OpenSSL 3.4.0 + GOST Engine
# -----------------------------
echo "Сборка OpenSSL 3.4.0 с поддержкой GOST..."
cd /usr/local/src

wget -q https://www.openssl.org/source/openssl-3.4.0.tar.gz
tar -xzf openssl-3.4.0.tar.gz

git clone --recursive https://github.com/gost-engine/engine.git

cd openssl-3.4.0
./config enable-legacy shared enable-gost \
  --prefix=/usr/local/openssl-3.4.0 \
  --openssldir=/usr/local/openssl-3.4.0 \
  -Wl,-rpath=/usr/local/openssl-3.4.0/lib64

make -j$(nproc) && make install

# GOST Engine
cd ../engine
git submodule update --init --recursive
mkdir -p build && cd build

cmake -DCMAKE_BUILD_TYPE=Release \
  -DOPENSSL_ROOT_DIR=/usr/local/openssl-3.4.0 \
  -DOPENSSL_INCLUDE_DIR=/usr/local/openssl-3.4.0/include \
  -DOPENSSL_ENGINES_DIR=/usr/local/openssl-3.4.0/lib64/engines-3 \
  -DOPENSSL_CRYPTO_LIBRARY=/usr/local/openssl-3.4.0/lib64/libcrypto.so \
  -DOPENSSL_SSL_LIBRARY=/usr/local/openssl-3.4.0/lib64/libssl.so ..

make -j$(nproc) && make install

# Конфигурация OpenSSL для загрузки GOST
cat > /usr/local/openssl-3.4.0/openssl.cnf <<EOF
openssl_conf = openssl_def
[openssl_def]
engines = engine_section
[engine_section]
gost = gost_section
[gost_section]
engine_id = gost
dynamic_path = /usr/local/openssl-3.4.0/lib64/engines-3/gost.so
default_algorithms = ALL
init = 1
EOF

# Настройка ld.so
echo "/usr/local/openssl-3.4.0/lib64" > /etc/ld.so.conf.d/openssl-3.4.0.conf
ldconfig

# -----------------------------
# OpenResty 1.21.4.4
# -----------------------------
echo "Сборка OpenResty 1.21.4.4 с кастомным OpenSSL..."
cd /usr/local/src

wget --no-check-certificate -q https://openresty.org/download/openresty-1.21.4.4.tar.gz
tar -xzf openresty-1.21.4.4.tar.gz
cd openresty-1.21.4.4

./configure \
  --with-openssl=/usr/local/src/openssl-3.4.0 \
  --with-openssl-opt='enable-weak-ssl-ciphers enable-ssl3 enable-gost' \
  --with-http_realip_module --with-pcre-jit --with-luajit \
  --with-http_ssl_module --with-stream_ssl_module

make -j$(nproc) && make install

# -----------------------------
# Настройка OpenResty: директории, сервис, конфиг
# -----------------------------
echo "Настройка OpenResty..."

# Создание необходимых директорий
mkdir -p /usr/local/openresty/{logs,certs}
chown -R $(whoami): /usr/local/openresty
chmod 755 /usr/local/openresty/logs

# Systemd сервис
cat > /etc/systemd/system/openresty.service <<'EOF'
[Unit]
Description=OpenResty - High Performance Web Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/openresty/bin/openresty -g "daemon off;"
ExecReload=/usr/local/openresty/bin/openresty -s reload
ExecStop=/usr/local/openresty/bin/openresty -s stop
WorkingDirectory=/usr/local/openresty
Environment="LD_LIBRARY_PATH=/usr/local/openssl-3.4.0/lib64"
Environment="OPENSSL_CONF=/usr/local/openssl-3.4.0/openssl.cnf"
User=root
Group=root
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable openresty 2>/dev/null || true
systemctl start openresty

export OPENSSL_CONF=/usr/local/openssl-3.4.0/openssl.cnf

# -----------------------------
# GOST-сертификаты
# -----------------------------
echo "Генерация GOST-сертификатов..."

if [ ! -f /usr/local/openresty/certs/gost.key ]; then
  /usr/local/openssl-3.4.0/bin/openssl genpkey \
    -algorithm gost2012_256 \
    -pkeyopt paramset:A \
    -out /usr/local/openresty/certs/gost.key
fi

if [ ! -f /usr/local/openresty/certs/gost.pem ]; then
  /usr/local/openssl-3.4.0/bin/openssl req -new -x509 -days 365 \
    -key /usr/local/openresty/certs/gost.key \
    -out /usr/local/openresty/certs/gost.pem \
    -subj "/C=RU/ST=Moscow/L=Moscow/O=Test Org/CN=localhost"
fi

# -----------------------------
# NGINX конфигурация с GOST TLS
# -----------------------------
echo "Настройка nginx.conf с GOST TLS..."

cat > /usr/local/openresty/nginx/conf/nginx.conf <<'EOF'
worker_processes 1;
error_log logs/error.log warn;
pid logs/nginx.pid;

events {
    worker_connections 1024;
}

http {
    include       mime.types;
    default_type  application/octet-stream;
    sendfile      on;
    keepalive_timeout  65;

    server {
        listen 443 ssl;
        server_name localhost;

        ssl_protocols TLSv1.2;
        ssl_ciphers GOST2012-GOST8912-GOST8912:DEFAULT;
        ssl_prefer_server_ciphers on;

        ssl_certificate     /usr/local/openresty/certs/gost.pem;
        ssl_certificate_key /usr/local/openresty/certs/gost.key;

        location / {
            add_header Content-Type text/plain;
            return 200 "GOST TLS OK\nServer: OpenResty with GOST2012\n";
        }
    }
}
EOF

# -----------------------------
# Запуск и проверка
# -----------------------------
echo "Запуск OpenResty..."
/usr/local/openresty/bin/openresty -t && /usr/local/openresty/bin/openresty -s reload || \
  (/usr/local/openresty/bin/openresty; sleep 2)

# Проверка сборки
echo "=== Проверка OpenSSL в OpenResty ==="
/usr/local/openresty/bin/openresty -V 2>&1 | grep -i openssl

echo "=== Доступные GOST шифры ==="
/usr/local/openssl-3.4.0/bin/openssl ciphers | grep -i gost | head -5

echo "=== Сервис OpenResty ==="
systemctl is-active openresty || echo "Сервис ещё не запущен, но будет при загрузке"

echo ""
echo "Готово! Сервер слушает на https://localhost:443 с GOST TLS"
echo ""
echo "Тест подключения:"
echo "   /usr/local/openssl-3.4.0/bin/openssl s_client -connect 127.0.0.1:443 \\"
echo "     -engine gost -tls1_2 -cipher GOST2012-GOST8912-GOST8912"
echo ""
echo "   curl -k --verbose https://localhost"
echo ""

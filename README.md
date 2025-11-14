# OpenResty + OpenSSL 3.4.0 + GOST TLS (Ubuntu 22.04)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Ubuntu 22.04](https://img.shields.io/badge/Ubuntu-22.04-orange.svg)](https://ubuntu.com)
[![OpenSSL 3.4.0](https://img.shields.io/badge/OpenSSL-3.4.0-blue.svg)](https://www.openssl.org)
[![GOST Engine](https://img.shields.io/badge/GOST-Engine-green.svg)](https://github.com/gost-engine/engine)

Автоматическая установка **OpenResty 1.21.4.4** с кастомным **OpenSSL 3.4.0**, включающим **GOST-движок** и поддержку **GOST TLS (2012)** на **Ubuntu 22.04**.

> Поддерживает шифры: `GOST2012-GOST8912-GOST8912`, `TLSv1.2`, самоподписанные сертификаты ГОСТ.

---

## Возможности

- OpenSSL 3.4.0 с `enable-gost` и `enable-legacy`
- GOST Engine (2012, paramset A)
- OpenResty 1.21.4.4 с поддержкой GOST TLS
- Автоматическая генерация GOST-сертификатов
- Systemd-сервис с автозагрузкой
- Полная проверка сборки и TLS-соединения
- `OPENSSL_CONF` настроен глобально и в сервисе

---

## Требования

- **Ubuntu 22.04 LTS**
- **root-доступ** (`sudo`)
- Интернет-соединение
- Минимум **1 ГБ RAM**, **2 CPU**

---


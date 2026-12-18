#!/bin/bash
# ==============================================================================
# Add custom Fail2Ban configuration for nginx
#
# Usage: sudo ./fail2ban-nginx-setup.sh <NGINX_LOG_DIR>
# ==============================================================================

set -euo pipefail

# Must run as root
if [[ $EUID -ne 0 ]]; then
  echo "Run this script with sudo." >&2
  exit 1
fi

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <NGINX_LOG_DIR>" >&2
  exit 1
fi

NGINX_LOG_DIR="$1"

# --- Save instant ban jail rules ----------------------------------------------

TARGET_FILE="/etc/fail2ban/filter.d/nginx-honeypot.conf"

cat >"$TARGET_FILE" <<EOF
[Definition]

failregex = ^<HOST> -.*"(GET|POST|HEAD) /\.env.*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /\.git.*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /\.aws.*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /\.ssh.*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /cgi-bin[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /wp-.*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /.+\.php.*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /phpmyadmin[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /phpinfo\.php[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /admin/config[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /server-status[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /actuator[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /boaform[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /telescope[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /vendor/phpunit[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /config\.json[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /xmlrpc\.php[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /setup\.cgi[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /debug[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /console[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /\.DS_Store[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /backup[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /db[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /sql[\s/].*" \d+
            ^<HOST> -.*"(GET|POST|HEAD) /shell[\s/].*" \d+

ignoreregex =

datepattern = {^LN-BEG}%%ExY(?P<_sep>[-/.])%%m(?P=_sep)%%d[T ]%%H:%%M:%%S(?:[.,]%%f)?(?:\s*%%z)?
              ^[^\[]*\[({DATE})
              {^LN-BEG}

journalmatch = _SYSTEMD_UNIT=nginx.service + _COMM=nginx
EOF

chmod 0644 "$TARGET_FILE"

echo "Wrote '${TARGET_FILE}'"

# --- Add nginx configuration --------------------------------------------------

TARGET_FILE="/etc/fail2ban/jail.d/nginx.local"

ERROR_LOG="${NGINX_LOG_DIR}/error.log"
ACCESS_LOG="${NGINX_LOG_DIR}/fail2ban-access.log"

mkdir -p "$NGINX_LOG_DIR"
chgrp docker "$NGINX_LOG_DIR"
chmod 2775 "$NGINX_LOG_DIR"
touch "$ERROR_LOG" "$ACCESS_LOG"
chgrp docker "$ERROR_LOG" "$ACCESS_LOG"
chmod 664 "$ERROR_LOG" "$ACCESS_LOG"

cat >"$TARGET_FILE" <<EOF
[nginx-http-auth]
enabled = true
backend = polling
journalmatch =
port = http,https
logpath = ${ERROR_LOG}
chain = DOCKER-USER

[nginx-limit-req]
enabled = true
backend = polling
journalmatch =
port = http,https
logpath = ${ERROR_LOG}
chain = DOCKER-USER

[nginx-botsearch]
enabled = true
backend = polling
journalmatch =
port = http,https
logpath = ${ACCESS_LOG}
chain = DOCKER-USER

[nginx-honeypot]
enabled = true
backend = polling
journalmatch =
port = http,https
logpath = ${ACCESS_LOG}
chain = DOCKER-USER
maxretry = 1
bantime = 1w
bantime.maxtime = 4w
EOF

chmod 0644 "$TARGET_FILE"

echo "Wrote '${TARGET_FILE}'"
echo "error log = ${ERROR_LOG}"
echo "access log = ${ACCESS_LOG}"

# --- Set Fail2Ban to start after Docker ---------------------------------------

mkdir -p /etc/systemd/system/fail2ban.service.d
cat >/etc/systemd/system/fail2ban.service.d/after-docker.conf <<'EOF'
[Unit]
After=docker.service
EOF

# --- Restart Fail2Ban for changes to take effect -------------------------------

systemctl daemon-reload
systemctl restart fail2ban

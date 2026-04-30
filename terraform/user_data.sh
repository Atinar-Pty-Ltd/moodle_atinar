#!/bin/bash
# =============================================================================
# Moodle LMS Bootstrap — Ubuntu 24.04 LTS
# Runs as root once at first boot via EC2 user_data.
# All output is logged to /var/log/moodle-install.log
# =============================================================================
exec > >(tee -a /var/log/moodle-install.log) 2>&1
set -euo pipefail

echo "======================================================================"
echo " Moodle LMS Bootstrap starting at $(date)"
echo "======================================================================"

# ── Terraform-injected variables (substituted before this script runs) ────────
DB_NAME="${db_name}"
DB_USER="${db_user}"
DB_PASS="${db_password}"
ADMIN_USER="${admin_user}"
ADMIN_PASS="${admin_pass}"
ADMIN_EMAIL="${admin_email}"
PUBLIC_IP="${public_ip}"
GITHUB_REPO="${github_repo}"
GITHUB_BRANCH="${github_branch}"
GITHUB_TOKEN="${github_token}"

# ── Derived config ────────────────────────────────────────────────────────────
MOODLE_ROOT="/var/www/moodle"
MOODLE_DATA="/var/moodledata"
WEB_USER="www-data"

# Build clone URL (with token if provided, plain HTTPS otherwise)
if [ -n "$GITHUB_TOKEN" ]; then
  CLONE_URL="https://$GITHUB_TOKEN@github.com/$GITHUB_REPO.git"
else
  CLONE_URL="https://github.com/$GITHUB_REPO.git"
fi

echo "--- [1/12] Adding 2 GB swap (before heavy operations) ---"
if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=128M count=16 status=progress
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
free -h

echo "--- [2/12] System update & base packages ---"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"
apt-get install -y \
  curl wget git unzip software-properties-common \
  ca-certificates gnupg lsb-release

echo "--- [3/12] Install Nginx ---"
apt-get install -y nginx
systemctl enable nginx

echo "--- [4/12] Install PHP 8.3 + required extensions ---"
# Ubuntu 24.04 ships PHP 8.3 natively.
# Note: sodium, ctype, fileinfo are bundled in php8.3-common;
#       xmlreader is bundled in php8.3-xml. Do NOT list them separately.
apt-get install -y \
  php8.3 \
  php8.3-fpm \
  php8.3-pgsql \
  php8.3-curl \
  php8.3-gd \
  php8.3-intl \
  php8.3-mbstring \
  php8.3-xml \
  php8.3-zip \
  php8.3-opcache

# Verify PHP version
php --version

echo "--- [5/12] Install PostgreSQL 16 ---"
apt-get install -y postgresql-16 postgresql-client-16
systemctl enable postgresql

# Wait for PostgreSQL to be ready
systemctl start postgresql
sleep 3

echo "--- [5a] Configure PostgreSQL database and user ---"
# Switch pg_hba.conf to md5 for all local connections (except postgres peer)
PG_HBA="/etc/postgresql/16/main/pg_hba.conf"
cat > $PG_HBA <<'PGEOF'
# TYPE  DATABASE        USER            ADDRESS                 METHOD
local   all             postgres                                peer
local   all             all                                     md5
host    all             all             127.0.0.1/32            md5
host    all             all             ::1/128                 md5
local   replication     all                                     peer
host    replication     all             127.0.0.1/32            md5
host    replication     all             ::1/128                 md5
PGEOF

systemctl reload postgresql

# Create DB user and database
sudo -u postgres psql -c "CREATE USER $DB_USER WITH PASSWORD '$DB_PASS';"
sudo -u postgres psql -c "CREATE DATABASE $DB_NAME OWNER $DB_USER ENCODING 'UTF8' LC_COLLATE 'en_US.UTF-8' LC_CTYPE 'en_US.UTF-8';"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE $DB_NAME TO $DB_USER;"

echo "--- [5b] Tune PostgreSQL for 1 GB RAM ---"
PG_CONF="/etc/postgresql/16/main/postgresql.conf"
# Adjust key memory settings
sed -i "s/^#*shared_buffers\s*=.*/shared_buffers = 128MB/" $PG_CONF
sed -i "s/^#*effective_cache_size\s*=.*/effective_cache_size = 512MB/" $PG_CONF
sed -i "s/^#*work_mem\s*=.*/work_mem = 4MB/" $PG_CONF
sed -i "s/^#*maintenance_work_mem\s*=.*/maintenance_work_mem = 32MB/" $PG_CONF
sed -i "s/^#*max_connections\s*=.*/max_connections = 30/" $PG_CONF
systemctl restart postgresql

echo "--- [6/12] Install Composer ---"
curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
composer --version

echo "--- [7/12] Clone Moodle repository ---"
if [ -d "$MOODLE_ROOT" ]; then
  rm -rf "$MOODLE_ROOT"
fi
git clone --depth=1 --branch "$GITHUB_BRANCH" "$CLONE_URL" "$MOODLE_ROOT"
chown -R $WEB_USER:$WEB_USER "$MOODLE_ROOT"

echo "--- [8/12] Install PHP dependencies (composer install) ---"
cd "$MOODLE_ROOT"
sudo -u $WEB_USER composer install --no-dev --optimize-autoloader --no-interaction
cd /

echo "--- [9/12] Create moodledata directory ---"
mkdir -p "$MOODLE_DATA"
chown -R $WEB_USER:$WEB_USER "$MOODLE_DATA"
chmod 700 "$MOODLE_DATA"

echo "--- [10/12] Write Moodle config.php ---"
# config.php goes at the repo root; public/config.php is a symlink to it
cat > "$MOODLE_ROOT/config.php" <<MOODLECFG
<?php
unset(\$CFG);
global \$CFG;
\$CFG = new stdClass();

// Database
\$CFG->dbtype    = 'pgsql';
\$CFG->dblibrary = 'native';
\$CFG->dbhost    = '127.0.0.1';
\$CFG->dbname    = '$DB_NAME';
\$CFG->dbuser    = '$DB_USER';
\$CFG->dbpass    = '$DB_PASS';
\$CFG->prefix    = 'mdl_';
\$CFG->dboptions = [
    'dbport' => 5432,
];

// Site URL and data directory
\$CFG->wwwroot   = 'http://$PUBLIC_IP';
\$CFG->dataroot  = '$MOODLE_DATA';
\$CFG->admin     = 'admin';

// File permissions
\$CFG->directorypermissions = 02777;

// Enable Slim router (Nginx is configured to support it)
\$CFG->routerconfigured = true;

// Performance
\$CFG->cachejs       = true;
\$CFG->langstringcache = true;

require_once(__DIR__ . '/lib/setup.php');
MOODLECFG

# Symlink so public/index.php can find config.php
ln -sf "$MOODLE_ROOT/config.php" "$MOODLE_ROOT/public/config.php"
chown $WEB_USER:$WEB_USER "$MOODLE_ROOT/config.php"

echo "--- [11/12] Configure Nginx ---"
# Tune PHP-FPM for low RAM
FPM_POOL="/etc/php/8.3/fpm/pool.d/www.conf"
sed -i 's/^pm\s*=.*/pm = ondemand/' $FPM_POOL
sed -i 's/^pm.max_children\s*=.*/pm.max_children = 5/' $FPM_POOL
sed -i 's/^;pm.process_idle_timeout\s*=.*/pm.process_idle_timeout = 10s/' $FPM_POOL
sed -i 's/^;pm.max_requests\s*=.*/pm.max_requests = 200/' $FPM_POOL

# Set PHP-FPM to run as www-data (already the default on Ubuntu)
systemctl enable php8.3-fpm
systemctl start php8.3-fpm

# Remove default Nginx site
rm -f /etc/nginx/sites-enabled/default

# Write Moodle Nginx vhost
cat > /etc/nginx/sites-available/moodle <<'NGINXCFG'
server {
    listen 80 default_server;
    listen [::]:80 default_server;

    server_name _;

    root /var/www/moodle/public;
    index index.php;

    # Max upload size (match PHP settings below)
    client_max_body_size 256M;

    # Moodle router + standard PHP fallback
    location / {
        try_files $uri $uri/ /index.php$is_args$args;
    }

    # PHP-FPM
    location ~ [^/]\.php(/|$) {
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param PATH_INFO $fastcgi_path_info;
        fastcgi_read_timeout 300;
        fastcgi_buffers 16 16k;
        fastcgi_buffer_size 32k;
    }

    # Security: deny access to sensitive files
    location ~ /\.ht            { deny all; }
    location = /config.php      { deny all; }
    location ~ /vendor/         { deny all; }
    location ~ /node_modules/   { deny all; }

    # Static asset caching
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot)$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
        try_files $uri =404;
    }
}
NGINXCFG

ln -sf /etc/nginx/sites-available/moodle /etc/nginx/sites-enabled/moodle

# Tune PHP 8.3 ini for Moodle
PHP_INI="/etc/php/8.3/fpm/php.ini"
sed -i 's/^memory_limit\s*=.*/memory_limit = 256M/' $PHP_INI
sed -i 's/^post_max_size\s*=.*/post_max_size = 256M/' $PHP_INI
sed -i 's/^upload_max_filesize\s*=.*/upload_max_filesize = 256M/' $PHP_INI
sed -i 's/^max_execution_time\s*=.*/max_execution_time = 300/' $PHP_INI
sed -i 's/^max_input_vars\s*=.*/max_input_vars = 5000/' $PHP_INI
# Also apply to CLI php.ini
PHP_CLI_INI="/etc/php/8.3/cli/php.ini"
sed -i 's/^memory_limit\s*=.*/memory_limit = 512M/' $PHP_CLI_INI
sed -i 's/^max_execution_time\s*=.*/max_execution_time = 0/' $PHP_CLI_INI
sed -i 's/^max_input_vars\s*=.*/max_input_vars = 5000/' $PHP_CLI_INI

nginx -t
systemctl restart php8.3-fpm
systemctl restart nginx

echo "--- [12/12] Run Moodle CLI database installer ---"
# Must run as www-data (same uid that will serve web requests)
sudo -u $WEB_USER php "$MOODLE_ROOT/admin/cli/install_database.php" \
  --lang=en \
  --agree-license \
  --adminuser="$ADMIN_USER" \
  --adminpass="$ADMIN_PASS" \
  --adminemail="$ADMIN_EMAIL" \
  --fullname="Atinar LMS" \
  --shortname="atinar" \
  --summary="Welcome to Atinar LMS"

echo "--- Setting up Moodle cron (every minute) ---"
echo "* * * * * $WEB_USER /usr/bin/php $MOODLE_ROOT/admin/cli/cron.php > /dev/null 2>&1" \
  >> /etc/cron.d/moodle
chmod 644 /etc/cron.d/moodle

echo "--- Final permission fix ---"
chown -R $WEB_USER:$WEB_USER "$MOODLE_ROOT" "$MOODLE_DATA"
find "$MOODLE_ROOT" -type f -name "*.php" -exec chmod 644 {} +
find "$MOODLE_ROOT" -type d -exec chmod 755 {} +
chmod 700 "$MOODLE_DATA"

echo "======================================================================"
echo " Bootstrap complete at $(date)"
echo " Moodle LMS is available at: http://$PUBLIC_IP"
echo " Admin login: $ADMIN_USER"
echo "======================================================================"

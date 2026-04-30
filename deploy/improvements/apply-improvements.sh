#!/bin/bash
# =============================================================================
# Moodle LMS Improvements Bootstrap
# Idempotent — safe to re-run.
# Installs Redis, PHP-Redis, fail2ban, unattended-upgrades, OPcache tuning,
# and switches Moodle cron from cron daemon to systemd timer.
# Run as root via SSM.
# =============================================================================
set -euo pipefail
exec > >(tee -a /var/log/moodle-improvements.log) 2>&1

export HOME=/root
export DEBIAN_FRONTEND=noninteractive

REPO_DIR="/var/www/moodle"
DEPLOY_DIR="$REPO_DIR/deploy/improvements"

echo "=== Improvements at $(date) ==="

echo "--- [1/6] Install packages ---"
apt-get update -y
apt-get install -y redis-server php8.3-redis fail2ban unattended-upgrades

echo "--- [2/6] Enable & start Redis ---"
systemctl enable --now redis-server
redis-cli ping

echo "--- [3/6] Enable PHP Redis module + OPcache config ---"
phpenmod redis
phpenmod opcache
# Tuning at priority 99 so it overrides the mods-available defaults loaded at priority 10
install -m 0644 "$DEPLOY_DIR/opcache.ini" /etc/php/8.3/fpm/conf.d/99-opcache-tuning.ini

echo "--- [4/6] Configure fail2ban ---"
install -m 0644 "$DEPLOY_DIR/fail2ban-sshd.local" /etc/fail2ban/jail.d/sshd.local
systemctl enable --now fail2ban
systemctl restart fail2ban

echo "--- [5/6] Enable unattended security upgrades ---"
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF

cat > /etc/apt/apt.conf.d/50unattended-upgrades <<'EOF'
Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}-security";
    "${distro_id}ESMApps:${distro_codename}-apps-security";
    "${distro_id}ESM:${distro_codename}-infra-security";
};
Unattended-Upgrade::AutoFixInterruptedDpkg "true";
Unattended-Upgrade::MinimalSteps "true";
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "false";
EOF

echo "--- [6/6] Replace cron daemon entry with systemd timer ---"
install -m 0644 "$DEPLOY_DIR/moodle-cron.service" /etc/systemd/system/moodle-cron.service
install -m 0644 "$DEPLOY_DIR/moodle-cron.timer"   /etc/systemd/system/moodle-cron.timer
rm -f /etc/cron.d/moodle
systemctl daemon-reload
systemctl enable --now moodle-cron.timer

echo "--- Restart services ---"
systemctl restart php8.3-fpm

echo "=== DONE at $(date) ==="
echo "Redis ping: $(redis-cli ping)"
echo "Fail2ban: $(systemctl is-active fail2ban)"
echo "Moodle cron timer: $(systemctl is-active moodle-cron.timer)"
echo "PHP-FPM: $(systemctl is-active php8.3-fpm)"

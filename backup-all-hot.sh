#!/bin/bash
# Script master pour lancer tous les backups à chaud
# Appelé toutes les 3 heures par cron

set -e

LOG_FILE="/var/log/hot-backup-master.log"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log "=========================================="
log "DÉBUT DU BACKUP COMPLET"
log "=========================================="

# 1. Backup Postgres
log "Étape 1/3 : Backup Postgres"
if /usr/local/bin/backup-postgres-hot.sh; then
    log "✅ Backup Postgres réussi"
else
    log "❌ Backup Postgres échoué (code: $?)"
fi

# 2. Backup Redis
log ""
log "Étape 2/3 : Backup Redis"
if /usr/local/bin/backup-redis-hot.sh; then
    log "✅ Backup Redis réussi"
else
    log "❌ Backup Redis échoué (code: $?)"
fi

# 3. Rotation (seulement une fois par jour, à 23:00)
HOUR=$(date +%H)
if [ "$HOUR" = "23" ]; then
    log ""
    log "Étape 3/3 : Rotation des backups (exécution de fin de journée)"
    if /usr/local/bin/backup-rotation.sh; then
        log "✅ Rotation réussie"
    else
        log "❌ Rotation échouée (code: $?)"
    fi
else
    log ""
    log "Étape 3/3 : Rotation des backups (skip, exécutée seulement à 23:00)"
fi

log ""
log "=========================================="
log "FIN DU BACKUP COMPLET"
log "=========================================="

# Afficher l'utilisation du NFS
log ""
log "💾 Utilisation du stockage NFS :"
df -h /mnt/nfs-storage | grep -v Filesystem | tee -a "$LOG_FILE"

exit 0

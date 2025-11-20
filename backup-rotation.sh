#!/bin/bash
# Rotation des backups : Garde seulement le dernier backup de chaque jour
# Supprime les backups de plus de X jours

set -e

# Configuration
BACKUP_BASE="/mnt/nfs-storage/hot-backups"
LOG_FILE="/var/log/hot-backup-rotation.log"
RETENTION_DAYS=30  # Nombre de jours à conserver

# Fonction de log
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log "=========================================="
log "DÉBUT DE LA ROTATION DES BACKUPS"
log "=========================================="
log "Rétention : $RETENTION_DAYS jours"
log ""

# Compteurs
TOTAL_BEFORE=0
TOTAL_AFTER=0
DELETED_COUNT=0
FREED_SPACE=0

# Fonction pour traiter un répertoire
process_directory() {
    local DIR=$1
    local TYPE=$2

    if [ ! -d "$DIR" ]; then
        log "⚠️  Répertoire $DIR introuvable, skip"
        return
    fi

    log "📁 Traitement de : $DIR"

    # Compter les fichiers avant
    BEFORE=$(find "$DIR" -type f -name "*.gz" 2>/dev/null | wc -l)
    TOTAL_BEFORE=$((TOTAL_BEFORE + BEFORE))
    log "  Backups actuels : $BEFORE"

    # Stratégie 1 : Garder seulement le dernier backup de chaque jour
    # Grouper par date (YYYY-MM-DD)

    DATES=$(find "$DIR" -type f -name "*.gz" -printf "%f\n" 2>/dev/null | \
            grep -oP '\d{4}-\d{2}-\d{2}' | sort -u)

    if [ -z "$DATES" ]; then
        log "  Aucun backup trouvé"
        return
    fi

    log "  Dates trouvées : $(echo "$DATES" | wc -l)"

    # Pour chaque date, garder seulement le plus récent
    for DATE in $DATES; do
        # Trouver tous les backups de cette date
        BACKUPS_OF_DATE=$(find "$DIR" -type f -name "*${DATE}*.gz" 2>/dev/null | sort)

        # Compter combien il y en a
        COUNT=$(echo "$BACKUPS_OF_DATE" | wc -l)

        if [ $COUNT -gt 1 ]; then
            # Garder seulement le dernier (le plus récent en timestamp)
            LATEST=$(echo "$BACKUPS_OF_DATE" | tail -1)

            # Supprimer tous les autres
            echo "$BACKUPS_OF_DATE" | head -n -1 | while read BACKUP; do
                SIZE=$(stat -c%s "$BACKUP" 2>/dev/null || stat -f%z "$BACKUP" 2>/dev/null || echo 0)
                FREED_SPACE=$((FREED_SPACE + SIZE))
                log "    🗑️  Suppression : $(basename "$BACKUP") ($(($SIZE / 1024 / 1024)) MB)"
                rm -f "$BACKUP"
                DELETED_COUNT=$((DELETED_COUNT + 1))
            done

            log "    ✅ Gardé : $(basename "$LATEST")"
        fi
    done

    # Stratégie 2 : Supprimer les backups de plus de RETENTION_DAYS jours
    log "  Suppression des backups > $RETENTION_DAYS jours..."

    OLD_BACKUPS=$(find "$DIR" -type f -name "*.gz" -mtime +$RETENTION_DAYS 2>/dev/null)

    if [ -n "$OLD_BACKUPS" ]; then
        echo "$OLD_BACKUPS" | while read BACKUP; do
            SIZE=$(stat -c%s "$BACKUP" 2>/dev/null || stat -f%z "$BACKUP" 2>/dev/null || echo 0)
            AGE_DAYS=$(( ( $(date +%s) - $(stat -c%Y "$BACKUP" 2>/dev/null || stat -f%m "$BACKUP" 2>/dev/null) ) / 86400 ))
            FREED_SPACE=$((FREED_SPACE + SIZE))
            log "    🗑️  Suppression (${AGE_DAYS} jours) : $(basename "$BACKUP")"
            rm -f "$BACKUP"
            DELETED_COUNT=$((DELETED_COUNT + 1))
        done
    else
        log "    Aucun backup ancien à supprimer"
    fi

    # Compter les fichiers après
    AFTER=$(find "$DIR" -type f -name "*.gz" 2>/dev/null | wc -l)
    TOTAL_AFTER=$((TOTAL_AFTER + AFTER))
    log "  Backups restants : $AFTER"
    log ""
}

# Traiter Postgres
if [ -d "$BACKUP_BASE/postgres" ]; then
    log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    log "POSTGRES"
    log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # Traiter chaque sous-répertoire (chaque service)
    find "$BACKUP_BASE/postgres" -mindepth 1 -maxdepth 1 -type d | while read SERVICE_DIR; do
        process_directory "$SERVICE_DIR" "postgres"
    done
fi

# Traiter Redis
if [ -d "$BACKUP_BASE/redis" ]; then
    log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    log "REDIS"
    log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    find "$BACKUP_BASE/redis" -mindepth 1 -maxdepth 1 -type d | while read SERVICE_DIR; do
        process_directory "$SERVICE_DIR" "redis"
    done
fi

# Résumé
FREED_SPACE_MB=$((FREED_SPACE / 1024 / 1024))
log ""
log "=========================================="
log "RÉSUMÉ DE LA ROTATION"
log "=========================================="
log "📊 Backups avant : $TOTAL_BEFORE"
log "📊 Backups après : $TOTAL_AFTER"
log "🗑️  Supprimés : $DELETED_COUNT"
log "💾 Espace libéré : ${FREED_SPACE_MB} MB"
log ""
log "FIN DE LA ROTATION"
log "=========================================="

exit 0

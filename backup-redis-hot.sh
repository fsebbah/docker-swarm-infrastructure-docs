#!/bin/bash
# Backup à chaud de tous les Redis du cluster Docker Swarm
# Exécution : Toutes les 3 heures via cron

set -e

# Configuration
BACKUP_BASE="/mnt/nfs-storage/hot-backups/redis"
LOG_FILE="/var/log/hot-backup-redis.log"
TIMESTAMP=$(date +%Y-%m-%d_%H-%M)

# Fonction de log
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log "=========================================="
log "DÉBUT DU BACKUP REDIS"
log "=========================================="

# Créer le répertoire de backup
mkdir -p "$BACKUP_BASE"

# Compteurs
TOTAL_SIZE=0
BACKUP_COUNT=0
ERROR_COUNT=0

# Trouver tous les conteneurs Redis
REDIS_CONTAINERS=$(docker ps --format '{{.Names}}' | grep -i redis || true)

if [ -z "$REDIS_CONTAINERS" ]; then
    log "⚠️  Aucun conteneur Redis trouvé"
    exit 1
fi

log "Conteneurs Redis trouvés :"
echo "$REDIS_CONTAINERS" | while read container; do
    log "  - $container"
done

# Backup de chaque conteneur Redis
echo "$REDIS_CONTAINERS" | while read CONTAINER; do
    log ""
    log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    log "📦 Backup de : $CONTAINER"

    # Extraire le nom du service
    SERVICE_NAME=$(echo "$CONTAINER" | sed 's/\.[0-9]*\..*$//' | sed 's/_/-/g')

    # Créer le répertoire pour ce service
    BACKUP_DIR="$BACKUP_BASE/$SERVICE_NAME"
    mkdir -p "$BACKUP_DIR"

    BACKUP_FILE="$BACKUP_DIR/dump_${TIMESTAMP}.rdb"
    BACKUP_FILE_GZ="${BACKUP_FILE}.gz"

    log "  Lancement de BGSAVE..."

    # Lancer BGSAVE (background save - non bloquant)
    if docker exec "$CONTAINER" redis-cli BGSAVE 2>/dev/null | grep -q "Background saving started"; then
        log "  BGSAVE démarré, attente de la fin..."

        # Attendre que BGSAVE se termine (vérifier toutes les 2 secondes)
        MAX_WAIT=60  # 60 secondes max
        WAITED=0
        while [ $WAITED -lt $MAX_WAIT ]; do
            SAVE_STATUS=$(docker exec "$CONTAINER" redis-cli LASTSAVE 2>/dev/null || echo "0")
            sleep 2
            NEW_SAVE_STATUS=$(docker exec "$CONTAINER" redis-cli LASTSAVE 2>/dev/null || echo "0")

            if [ "$NEW_SAVE_STATUS" != "$SAVE_STATUS" ]; then
                log "  BGSAVE terminé"
                break
            fi

            WAITED=$((WAITED + 2))

            if [ $WAITED -ge $MAX_WAIT ]; then
                log "  ⚠️  BGSAVE prend trop de temps, on continue quand même"
            fi
        done

        # Trouver l'emplacement du dump.rdb dans le conteneur
        # Redis stocke généralement dump.rdb dans /data
        RDB_LOCATIONS="/data/dump.rdb /var/lib/redis/dump.rdb /usr/local/etc/redis/dump.rdb"

        RDB_FILE=""
        for loc in $RDB_LOCATIONS; do
            if docker exec "$CONTAINER" test -f "$loc" 2>/dev/null; then
                RDB_FILE="$loc"
                break
            fi
        done

        if [ -n "$RDB_FILE" ]; then
            log "  Fichier RDB trouvé : $RDB_FILE"

            # Copier dump.rdb depuis le conteneur
            if docker cp "$CONTAINER:$RDB_FILE" "$BACKUP_FILE" 2>/dev/null; then
                # Compresser
                gzip -f "$BACKUP_FILE"

                # Calculer la taille
                SIZE=$(stat -c%s "$BACKUP_FILE_GZ" 2>/dev/null || stat -f%z "$BACKUP_FILE_GZ" 2>/dev/null)
                SIZE_MB=$((SIZE / 1024 / 1024))
                if [ $SIZE_MB -eq 0 ]; then
                    SIZE_KB=$((SIZE / 1024))
                    log "  ✅ Redis sauvegardé : ${SIZE_KB} KB"
                else
                    log "  ✅ Redis sauvegardé : ${SIZE_MB} MB"
                fi

                TOTAL_SIZE=$((TOTAL_SIZE + SIZE))
                BACKUP_COUNT=$((BACKUP_COUNT + 1))
            else
                log "  ❌ Échec de la copie de dump.rdb"
                ERROR_COUNT=$((ERROR_COUNT + 1))
            fi
        else
            log "  ⚠️  dump.rdb introuvable dans le conteneur"
            log "  Tentative avec redis-cli --rdb..."

            # Alternative : utiliser redis-cli --rdb
            if docker exec "$CONTAINER" redis-cli --rdb /tmp/backup.rdb 2>/dev/null; then
                if docker cp "$CONTAINER:/tmp/backup.rdb" "$BACKUP_FILE" 2>/dev/null; then
                    gzip -f "$BACKUP_FILE"
                    SIZE=$(stat -c%s "$BACKUP_FILE_GZ" 2>/dev/null || stat -f%z "$BACKUP_FILE_GZ" 2>/dev/null)
                    SIZE_MB=$((SIZE / 1024 / 1024))
                    log "  ✅ Redis sauvegardé (méthode alternative) : ${SIZE_MB} MB"
                    TOTAL_SIZE=$((TOTAL_SIZE + SIZE))
                    BACKUP_COUNT=$((BACKUP_COUNT + 1))
                else
                    log "  ❌ Échec du backup Redis"
                    ERROR_COUNT=$((ERROR_COUNT + 1))
                fi
            else
                log "  ❌ Échec du backup Redis (toutes méthodes)"
                ERROR_COUNT=$((ERROR_COUNT + 1))
            fi
        fi
    else
        log "  ❌ Échec du lancement de BGSAVE"
        ERROR_COUNT=$((ERROR_COUNT + 1))
    fi

    log "  Conteneur $CONTAINER terminé"
done

# Résumé
TOTAL_SIZE_MB=$((TOTAL_SIZE / 1024 / 1024))
log ""
log "=========================================="
log "RÉSUMÉ"
log "=========================================="
log "✅ Backups réussis : $BACKUP_COUNT"
log "❌ Échecs : $ERROR_COUNT"
log "📊 Taille totale : ${TOTAL_SIZE_MB} MB"
log "📁 Emplacement : $BACKUP_BASE"
log ""
log "FIN DU BACKUP REDIS"
log "=========================================="

# Retourner un code d'erreur si des backups ont échoué
if [ $ERROR_COUNT -gt 0 ]; then
    exit 1
fi

exit 0

#!/bin/bash
# Backup à chaud de tous les PostgreSQL du cluster Docker Swarm
# Exécution : Toutes les 3 heures via cron

set -e

# Configuration
BACKUP_BASE="/mnt/nfs-storage/hot-backups/postgres"
LOG_FILE="/var/log/hot-backup-postgres.log"
TIMESTAMP=$(date +%Y-%m-%d_%H-%M)
DATE_ONLY=$(date +%Y-%m-%d)

# Fonction de log
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log "=========================================="
log "DÉBUT DU BACKUP POSTGRES"
log "=========================================="

# Créer le répertoire de backup
mkdir -p "$BACKUP_BASE"

# Compteurs
TOTAL_SIZE=0
BACKUP_COUNT=0
ERROR_COUNT=0

# Trouver tous les conteneurs Postgres
POSTGRES_CONTAINERS=$(docker ps --format '{{.Names}}' | grep -i postgres || true)

if [ -z "$POSTGRES_CONTAINERS" ]; then
    log "⚠️  Aucun conteneur Postgres trouvé"
    exit 1
fi

log "Conteneurs Postgres trouvés :"
echo "$POSTGRES_CONTAINERS" | while read container; do
    log "  - $container"
done

# Backup de chaque conteneur Postgres
echo "$POSTGRES_CONTAINERS" | while read CONTAINER; do
    log ""
    log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    log "📦 Backup de : $CONTAINER"

    # Extraire le nom du service (avant le .1 ou .2)
    SERVICE_NAME=$(echo "$CONTAINER" | sed 's/\.[0-9]*\..*$//')

    # Créer le répertoire pour ce service
    BACKUP_DIR="$BACKUP_BASE/$SERVICE_NAME"
    mkdir -p "$BACKUP_DIR"

    # Détecter les credentials et bases
    # Essayer d'obtenir POSTGRES_USER et POSTGRES_DB depuis les variables d'environnement
    PG_USER=$(docker exec "$CONTAINER" printenv POSTGRES_USER 2>/dev/null || echo "admin")
    PG_DB=$(docker exec "$CONTAINER" printenv POSTGRES_DB 2>/dev/null || echo "postgres")

    log "  User: $PG_USER, DB: $PG_DB"

    # Lister toutes les bases de données (sauf system databases)
    DATABASES=$(docker exec "$CONTAINER" psql -U "$PG_USER" -d "$PG_DB" -t -c "SELECT datname FROM pg_database WHERE datistemplate = false AND datname NOT IN ('postgres', 'template0', 'template1');" 2>/dev/null | grep -v '^$' | xargs || echo "")

    if [ -z "$DATABASES" ]; then
        log "  ⚠️  Aucune base utilisateur trouvée, backup de la base par défaut"
        DATABASES="$PG_DB"
    fi

    log "  Bases à sauvegarder : $DATABASES"

    # Backup de chaque base
    for DB in $DATABASES; do
        log "  → Backup de la base '$DB'..."

        BACKUP_FILE="$BACKUP_DIR/${DB}_${TIMESTAMP}.sql"
        BACKUP_FILE_GZ="${BACKUP_FILE}.gz"

        # Faire le pg_dump
        if docker exec "$CONTAINER" pg_dump -U "$PG_USER" -d "$DB" > "$BACKUP_FILE" 2>/dev/null; then
            # Compresser
            gzip -f "$BACKUP_FILE"

            # Calculer la taille
            SIZE=$(stat -c%s "$BACKUP_FILE_GZ" 2>/dev/null || stat -f%z "$BACKUP_FILE_GZ" 2>/dev/null)
            SIZE_MB=$((SIZE / 1024 / 1024))
            TOTAL_SIZE=$((TOTAL_SIZE + SIZE))
            BACKUP_COUNT=$((BACKUP_COUNT + 1))

            log "  ✅ $DB sauvegardé : ${SIZE_MB} MB"
        else
            log "  ❌ Échec du backup de $DB"
            ERROR_COUNT=$((ERROR_COUNT + 1))
        fi
    done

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
log "FIN DU BACKUP POSTGRES"
log "=========================================="

# Retourner un code d'erreur si des backups ont échoué
if [ $ERROR_COUNT -gt 0 ]; then
    exit 1
fi

exit 0

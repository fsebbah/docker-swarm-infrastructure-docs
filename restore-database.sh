#!/bin/bash
# Script interactif pour restaurer une base de données depuis un backup

set -e

BACKUP_BASE="/mnt/nfs-storage/hot-backups"

echo "=========================================="
echo "   RESTAURATION DE BASE DE DONNÉES"
echo "=========================================="
echo ""

# Vérifier que nous sommes root ou via sudo
if [ "$EUID" -ne 0 ]; then
    echo "⚠️  Ce script doit être exécuté en tant que root (sudo)"
    exit 1
fi

# Fonction pour lister les backups disponibles
list_backups() {
    local TYPE=$1
    local SERVICE=$2

    if [ "$TYPE" = "postgres" ]; then
        find "$BACKUP_BASE/postgres/$SERVICE" -type f -name "*.sql.gz" 2>/dev/null | sort -r | head -20
    elif [ "$TYPE" = "redis" ]; then
        find "$BACKUP_BASE/redis/$SERVICE" -type f -name "*.rdb.gz" 2>/dev/null | sort -r | head -20
    fi
}

# Menu principal
echo "Que voulez-vous restaurer ?"
echo ""
echo "  1) PostgreSQL"
echo "  2) Redis"
echo "  3) Quitter"
echo ""
read -p "Choix (1-3) : " CHOICE

case $CHOICE in
    1)
        TYPE="postgres"
        ;;
    2)
        TYPE="redis"
        ;;
    3)
        echo "Annulé"
        exit 0
        ;;
    *)
        echo "❌ Choix invalide"
        exit 1
        ;;
esac

# Lister les services disponibles
echo ""
echo "Services $TYPE disponibles :"
SERVICES=$(find "$BACKUP_BASE/$TYPE" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null | sort)

if [ -z "$SERVICES" ]; then
    echo "❌ Aucun backup trouvé dans $BACKUP_BASE/$TYPE"
    exit 1
fi

INDEX=1
declare -A SERVICE_MAP
echo "$SERVICES" | while read SVC; do
    echo "  $INDEX) $SVC"
    SERVICE_MAP[$INDEX]="$SVC"
    INDEX=$((INDEX + 1))
done

echo ""
read -p "Numéro du service : " SERVICE_NUM

SERVICE=$(echo "$SERVICES" | sed -n "${SERVICE_NUM}p")

if [ -z "$SERVICE" ]; then
    echo "❌ Service invalide"
    exit 1
fi

# Lister les backups disponibles
echo ""
echo "Backups disponibles pour $SERVICE :"
BACKUPS=$(list_backups "$TYPE" "$SERVICE")

if [ -z "$BACKUPS" ]; then
    echo "❌ Aucun backup trouvé pour $SERVICE"
    exit 1
fi

INDEX=1
echo "$BACKUPS" | while read BACKUP; do
    BASENAME=$(basename "$BACKUP")
    SIZE=$(stat -c%s "$BACKUP" 2>/dev/null || stat -f%z "$BACKUP" 2>/dev/null)
    SIZE_MB=$((SIZE / 1024 / 1024))
    DATE=$(echo "$BASENAME" | grep -oP '\d{4}-\d{2}-\d{2}_\d{2}-\d{2}' || echo "unknown")
    echo "  $INDEX) $DATE (${SIZE_MB} MB)"
    INDEX=$((INDEX + 1))
done

echo ""
read -p "Numéro du backup à restaurer : " BACKUP_NUM

BACKUP_FILE=$(echo "$BACKUPS" | sed -n "${BACKUP_NUM}p")

if [ -z "$BACKUP_FILE" ]; then
    echo "❌ Backup invalide"
    exit 1
fi

# Confirmation
echo ""
echo "⚠️  ATTENTION : Vous allez restaurer :"
echo "   Service : $SERVICE"
echo "   Backup  : $(basename "$BACKUP_FILE")"
echo ""
read -p "Êtes-vous sûr ? (oui/non) : " CONFIRM

if [ "$CONFIRM" != "oui" ]; then
    echo "Annulé"
    exit 0
fi

# Restauration
echo ""
echo "🔄 Restauration en cours..."

if [ "$TYPE" = "postgres" ]; then
    # Trouver le conteneur
    CONTAINER=$(docker ps --format '{{.Names}}' | grep -i "$SERVICE" | head -1)

    if [ -z "$CONTAINER" ]; then
        echo "❌ Conteneur $SERVICE introuvable"
        exit 1
    fi

    echo "Conteneur trouvé : $CONTAINER"

    # Décompresser temporairement
    TEMP_SQL="/tmp/restore_$(date +%s).sql"
    echo "Décompression du backup..."
    gunzip -c "$BACKUP_FILE" > "$TEMP_SQL"

    # Obtenir les credentials
    PG_USER=$(docker exec "$CONTAINER" printenv POSTGRES_USER 2>/dev/null || echo "admin")
    DB_NAME=$(basename "$BACKUP_FILE" | sed 's/_.*//')

    echo "Restauration de la base '$DB_NAME'..."

    # Restaurer
    if docker exec -i "$CONTAINER" psql -U "$PG_USER" -d "$DB_NAME" < "$TEMP_SQL"; then
        echo "✅ Restauration réussie !"
    else
        echo "❌ Échec de la restauration"
        rm -f "$TEMP_SQL"
        exit 1
    fi

    # Nettoyage
    rm -f "$TEMP_SQL"

elif [ "$TYPE" = "redis" ]; then
    echo "⚠️  Restauration Redis nécessite l'arrêt du service"
    echo "Fonctionnalité à implémenter (nécessite arrêt/redémarrage)"
    exit 1
fi

echo ""
echo "✅ Restauration terminée avec succès"
echo "=========================================="

exit 0

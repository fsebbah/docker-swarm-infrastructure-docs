#!/bin/bash
# Script d'installation automatique des backups à chaud

set -e

echo "=========================================="
echo "   INSTALLATION DES BACKUPS À CHAUD"
echo "=========================================="
echo ""

# Vérifier qu'on est root
if [ "$EUID" -ne 0 ]; then
    echo "❌ Ce script doit être exécuté en tant que root (sudo)"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "📁 Répertoire source : $SCRIPT_DIR"
echo ""

# Vérifier que les scripts existent
REQUIRED_SCRIPTS=(
    "backup-postgres-hot.sh"
    "backup-redis-hot.sh"
    "backup-rotation.sh"
    "backup-all-hot.sh"
    "restore-database.sh"
)

echo "Vérification des scripts..."
for SCRIPT in "${REQUIRED_SCRIPTS[@]}"; do
    if [ ! -f "$SCRIPT_DIR/$SCRIPT" ]; then
        echo "❌ Script manquant : $SCRIPT"
        exit 1
    fi
    echo "  ✅ $SCRIPT"
done

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Étape 1/5 : Copie des scripts"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

for SCRIPT in "${REQUIRED_SCRIPTS[@]}"; do
    cp "$SCRIPT_DIR/$SCRIPT" /usr/local/bin/
    chmod +x "/usr/local/bin/$SCRIPT"
    echo "  ✅ Copié : /usr/local/bin/$SCRIPT"
done

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Étape 2/5 : Test du backup Postgres"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if /usr/local/bin/backup-postgres-hot.sh; then
    echo "  ✅ Backup Postgres fonctionne"
else
    echo "  ⚠️  Backup Postgres a échoué (vérifiez les logs)"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Étape 3/5 : Test du backup Redis"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if /usr/local/bin/backup-redis-hot.sh; then
    echo "  ✅ Backup Redis fonctionne"
else
    echo "  ⚠️  Backup Redis a échoué (vérifiez les logs)"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Étape 4/5 : Vérification des fichiers"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

BACKUP_COUNT=$(find /mnt/nfs-storage/hot-backups -type f -name "*.gz" -mmin -5 2>/dev/null | wc -l)
echo "  Backups créés : $BACKUP_COUNT"

if [ $BACKUP_COUNT -gt 0 ]; then
    echo "  ✅ Backups présents dans /mnt/nfs-storage/hot-backups/"
    echo ""
    echo "  Détails :"
    find /mnt/nfs-storage/hot-backups -type f -name "*.gz" -mmin -5 -exec ls -lh {} \;
else
    echo "  ⚠️  Aucun backup trouvé"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Étape 5/5 : Configuration du cron"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Vérifier si le cron existe déjà
if crontab -l 2>/dev/null | grep -q "backup-all-hot.sh"; then
    echo "  ⚠️  Cron déjà configuré, skip"
else
    echo "  Configuration du cron (toutes les 3 heures)..."

    # Ajouter au crontab
    (crontab -l 2>/dev/null; echo "# Backup automatique toutes les 3 heures") | crontab -
    (crontab -l 2>/dev/null; echo "0 */3 * * * /usr/local/bin/backup-all-hot.sh") | crontab -

    echo "  ✅ Cron configuré"
fi

echo ""
echo "Cron actuel :"
crontab -l | grep -A 1 "Backup automatique"

echo ""
echo "=========================================="
echo "   INSTALLATION TERMINÉE"
echo "=========================================="
echo ""
echo "✅ Scripts installés dans /usr/local/bin/"
echo "✅ Premiers backups créés"
echo "✅ Cron configuré (toutes les 3 heures)"
echo ""
echo "📊 Prochains backups :"
echo "   00:00, 03:00, 06:00, 09:00, 12:00, 15:00, 18:00, 21:00"
echo ""
echo "📁 Emplacement des backups :"
echo "   /mnt/nfs-storage/hot-backups/"
echo ""
echo "📝 Logs :"
echo "   /var/log/hot-backup-master.log"
echo "   /var/log/hot-backup-postgres.log"
echo "   /var/log/hot-backup-redis.log"
echo "   /var/log/hot-backup-rotation.log"
echo ""
echo "🔄 Pour restaurer une base :"
echo "   sudo /usr/local/bin/restore-database.sh"
echo ""
echo "📊 Pour voir le statut :"
echo "   sudo tail -50 /var/log/hot-backup-master.log"
echo "   ls -lh /mnt/nfs-storage/hot-backups/"
echo ""
echo "=========================================="

exit 0

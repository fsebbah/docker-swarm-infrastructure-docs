# Guide : Backup à chaud automatique

## 🎯 Ce qui est inclus

**4 scripts automatisés :**

1. `backup-postgres-hot.sh` - Backup de toutes les bases PostgreSQL
2. `backup-redis-hot.sh` - Backup de tous les Redis
3. `backup-rotation.sh` - Rotation automatique (garde 1/jour)
4. `backup-all-hot.sh` - Script master (lance tout)
5. `restore-database.sh` - Restauration interactive

---

## ⚡ Installation rapide (5 minutes)

```bash
cd /home/fsebb/data_proces/swarm-restart-service

# 1. Copier les scripts
sudo cp backup-postgres-hot.sh /usr/local/bin/
sudo cp backup-redis-hot.sh /usr/local/bin/
sudo cp backup-rotation.sh /usr/local/bin/
sudo cp backup-all-hot.sh /usr/local/bin/
sudo cp restore-database.sh /usr/local/bin/

# 2. Rendre exécutables
sudo chmod +x /usr/local/bin/backup-*.sh
sudo chmod +x /usr/local/bin/restore-database.sh

# 3. Tester manuellement
sudo /usr/local/bin/backup-all-hot.sh

# 4. Vérifier les backups
ls -lh /mnt/nfs-storage/hot-backups/

# 5. Ajouter au cron (toutes les 3 heures)
sudo crontab -e
```

Ajouter cette ligne au crontab :
```cron
0 */3 * * * /usr/local/bin/backup-all-hot.sh
```

**Explications :**
- `0 */3 * * *` = Toutes les 3 heures à la minute 0
- Horaires : 00:00, 03:00, 06:00, 09:00, 12:00, 15:00, 18:00, 21:00

Sauvegarder et quitter (`:wq` dans vim ou Ctrl+O puis Ctrl+X dans nano).

---

## 📅 Calendrier des backups

### Backups créés

```
Toutes les 3 heures :
  00:00 → backup-postgres + backup-redis
  03:00 → backup-postgres + backup-redis
  06:00 → backup-postgres + backup-redis
  09:00 → backup-postgres + backup-redis
  12:00 → backup-postgres + backup-redis
  15:00 → backup-postgres + backup-redis
  18:00 → backup-postgres + backup-redis
  21:00 → backup-postgres + backup-redis

Une fois par jour (à 23:00) :
  23:00 → Rotation (garde seulement le backup de 21:00)
```

### Backups conservés

```
Jour actuel : 8 backups (toutes les 3h)
Jours précédents : 1 backup par jour (celui de 21:00)
Rétention : 30 jours
```

**Exemple après 7 jours :**
```
2025-11-20 : 8 backups (00h, 03h, 06h, 09h, 12h, 15h, 18h, 21h)
2025-11-19 : 1 backup (21h)
2025-11-18 : 1 backup (21h)
2025-11-17 : 1 backup (21h)
...
Total : ~14 backups (8 aujourd'hui + 6 jours précédents)
```

---

## 📁 Organisation des backups

```
/mnt/nfs-storage/hot-backups/
├── postgres/
│   ├── chat_studio_postgres_chat_studio/
│   │   ├── chat_studio_2025-11-20_00-00.sql.gz
│   │   ├── chat_studio_2025-11-20_03-00.sql.gz
│   │   ├── ...
│   │   └── chat_studio_2025-11-19_21-00.sql.gz
│   └── db3_postgres_db3/
│       └── ...
└── redis/
    └── redis-server/
        ├── dump_2025-11-20_00-00.rdb.gz
        └── ...
```

---

## 🧪 Tests après installation

### Test 1 : Backup manuel

```bash
# Lancer un backup complet
sudo /usr/local/bin/backup-all-hot.sh

# Vérifier les logs
sudo tail -50 /var/log/hot-backup-master.log
sudo tail -50 /var/log/hot-backup-postgres.log
sudo tail -50 /var/log/hot-backup-redis.log

# Vérifier les fichiers créés
find /mnt/nfs-storage/hot-backups/ -type f -name "*.gz" -mmin -5
```

**Résultat attendu :**
- Logs affichent "✅ Backup réussi"
- Fichiers .gz présents dans `/mnt/nfs-storage/hot-backups/`

---

### Test 2 : Rotation

```bash
# Créer plusieurs backups factices pour tester
# (Simuler plusieurs backups du même jour)

# Lancer la rotation
sudo /usr/local/bin/backup-rotation.sh

# Vérifier les logs
sudo tail -50 /var/log/hot-backup-rotation.log

# Vérifier qu'il ne reste qu'un backup par jour
ls -lh /mnt/nfs-storage/hot-backups/postgres/*/
```

---

### Test 3 : Restauration

```bash
# Lancer le script interactif
sudo /usr/local/bin/restore-database.sh

# Suivre les instructions à l'écran
# ATTENTION : Ne pas restaurer sur une base de production sans backup !
```

**Conseil :** Testez d'abord sur une base de test ou un autre conteneur.

---

## 📊 Monitoring

### Vérifier que les backups tournent

```bash
# Voir les derniers backups
ls -lt /mnt/nfs-storage/hot-backups/postgres/*/ | head -20

# Voir les logs récents
sudo tail -100 /var/log/hot-backup-master.log

# Vérifier le cron
sudo crontab -l | grep backup

# Voir l'espace disque utilisé
du -sh /mnt/nfs-storage/hot-backups/
df -h /mnt/nfs-storage/
```

### Alertes en cas de problème

Les scripts retournent un code d'erreur en cas de problème. Vous pouvez ajouter une notification :

```bash
# Modifier le crontab
sudo crontab -e

# Ajouter ceci pour recevoir des notifications par mail
MAILTO=votre-email@example.com
0 */3 * * * /usr/local/bin/backup-all-hot.sh || echo "Backup failed at $(date)" | mail -s "Backup Error" votre-email@example.com
```

---

## 🔄 Procédure de restauration complète

### Scénario : databases est tombé, vous voulez restaurer sur host2

**Étape 1 : Préparer le nouveau conteneur**

```bash
# Sur host2, créer un nouveau conteneur Postgres
docker run -d \
  --name postgres_recovery \
  -e POSTGRES_USER=admin \
  -e POSTGRES_PASSWORD=rootPI \
  -e POSTGRES_DB=postgres \
  -v postgres_recovery_data:/var/lib/postgresql/data \
  pgvector/pgvector:pg17
```

**Étape 2 : Créer la base de données**

```bash
docker exec -it postgres_recovery psql -U admin -c "CREATE DATABASE chat_studio;"
```

**Étape 3 : Restaurer le backup**

```bash
# Trouver le dernier backup
LAST_BACKUP=$(ls -t /mnt/nfs-storage/hot-backups/postgres/chat_studio_postgres_chat_studio/chat_studio_*.sql.gz | head -1)

echo "Restauration de : $LAST_BACKUP"

# Décompresser et restaurer
gunzip -c "$LAST_BACKUP" | docker exec -i postgres_recovery psql -U admin -d chat_studio
```

**Étape 4 : Vérifier**

```bash
docker exec postgres_recovery psql -U admin -d chat_studio -c "\dt"
docker exec postgres_recovery psql -U admin -d chat_studio -c "SELECT COUNT(*) FROM users;"
```

**Étape 5 : Mettre à jour les services pour pointer vers le nouveau Postgres**

```bash
# Mettre à jour l'environnement de Celery
docker service update \
  --env-add DATABASE_URL=postgresql://admin:rootPI@host2.local:5432/chat_studio \
  celery_stack_celery_worker
```

---

## ⚙️ Configuration avancée

### Modifier la fréquence des backups

```bash
sudo crontab -e

# Toutes les 2 heures au lieu de 3
0 */2 * * * /usr/local/bin/backup-all-hot.sh

# Toutes les heures
0 * * * * /usr/local/bin/backup-all-hot.sh

# Toutes les 6 heures
0 */6 * * * /usr/local/bin/backup-all-hot.sh
```

### Modifier la rétention

Éditer `/usr/local/bin/backup-rotation.sh` :

```bash
sudo nano /usr/local/bin/backup-rotation.sh

# Trouver cette ligne :
RETENTION_DAYS=30

# Modifier selon vos besoins :
RETENTION_DAYS=7   # 1 semaine
RETENTION_DAYS=90  # 3 mois
```

### Exclure une base de données

Éditer `/usr/local/bin/backup-postgres-hot.sh` :

```bash
sudo nano /usr/local/bin/backup-postgres-hot.sh

# Ajouter une condition pour exclure certaines bases
# Chercher la boucle "for DB in $DATABASES"
# Ajouter :
if [ "$DB" = "base_a_exclure" ]; then
    log "  ⚠️  $DB exclu du backup"
    continue
fi
```

---

## 🆘 Dépannage

### Les backups ne se créent pas

```bash
# Vérifier le cron
sudo systemctl status cron

# Vérifier les erreurs dans le cron log
sudo grep CRON /var/log/syslog | tail -20

# Vérifier les permissions
ls -l /usr/local/bin/backup-*.sh

# Tester manuellement
sudo /usr/local/bin/backup-all-hot.sh
```

### Espace disque plein

```bash
# Vérifier l'utilisation
df -h /mnt/nfs-storage/

# Libérer de l'espace (réduire la rétention)
sudo nano /usr/local/bin/backup-rotation.sh
# Changer RETENTION_DAYS à 7

# Lancer la rotation immédiatement
sudo /usr/local/bin/backup-rotation.sh
```

### Backup Postgres échoue

```bash
# Vérifier les logs détaillés
sudo cat /var/log/hot-backup-postgres.log

# Tester la connexion au conteneur
docker exec chat_studio_postgres_chat_studio.1.xxx psql -U admin -d postgres -c "\l"

# Vérifier les credentials
docker exec chat_studio_postgres_chat_studio.1.xxx printenv | grep POSTGRES
```

### Backup Redis échoue

```bash
# Vérifier les logs
sudo cat /var/log/hot-backup-redis.log

# Tester Redis
docker exec redis_server redis-cli PING

# Vérifier que BGSAVE fonctionne
docker exec redis_server redis-cli BGSAVE
docker exec redis_server redis-cli LASTSAVE
```

---

## 📈 Statistiques et monitoring

### Dashboard simple

Créez un script de monitoring :

```bash
#!/bin/bash
# /usr/local/bin/backup-status.sh

echo "=== STATUT DES BACKUPS ==="
echo ""

echo "📁 Derniers backups Postgres :"
find /mnt/nfs-storage/hot-backups/postgres -name "*.gz" -mmin -200 -exec ls -lh {} \; | tail -5

echo ""
echo "📁 Derniers backups Redis :"
find /mnt/nfs-storage/hot-backups/redis -name "*.gz" -mmin -200 -exec ls -lh {} \; | tail -3

echo ""
echo "💾 Espace disque :"
df -h /mnt/nfs-storage/ | grep -v Filesystem

echo ""
echo "📊 Nombre total de backups :"
echo "  Postgres : $(find /mnt/nfs-storage/hot-backups/postgres -name "*.gz" | wc -l)"
echo "  Redis : $(find /mnt/nfs-storage/hot-backups/redis -name "*.gz" | wc -l)"

echo ""
echo "🕐 Dernière exécution :"
tail -5 /var/log/hot-backup-master.log
```

Rendez-le exécutable :
```bash
sudo chmod +x /usr/local/bin/backup-status.sh
```

Utilisez-le :
```bash
sudo /usr/local/bin/backup-status.sh
```

---

## ✅ Checklist de validation

Après installation, vérifiez :

- [ ] Scripts copiés dans `/usr/local/bin/`
- [ ] Scripts exécutables (`chmod +x`)
- [ ] Cron configuré (toutes les 3h)
- [ ] Premier backup réussi (test manuel)
- [ ] Fichiers créés dans `/mnt/nfs-storage/hot-backups/`
- [ ] Logs présents dans `/var/log/hot-backup-*.log`
- [ ] Rotation testée
- [ ] Procédure de restore documentée
- [ ] Test de restore effectué (sur base de test)
- [ ] Monitoring en place (backup-status.sh)

---

## 🎯 Résumé

**Ce système vous offre :**

✅ **Backups automatiques** toutes les 3 heures
✅ **Aucun downtime** (backups à chaud)
✅ **Rotation intelligente** (1 backup/jour conservé)
✅ **30 jours d'historique**
✅ **Restauration facile** (script interactif)
✅ **Logs détaillés**
✅ **Stockage sur NFS partagé** (accessible depuis tous les nœuds)

**En cas de panne de databases :**
- Vous avez des backups de moins de 3h
- Restauration possible en 5-10 minutes
- Perte maximale : 3h de données

**Prochain niveau (optionnel) :**
- Patroni pour réplication en temps réel (0 perte de données)
- Redis Sentinel pour haute disponibilité Redis
- Backups distants (cloud)

---

**Prêt à installer ? Suivez la section "Installation rapide" ci-dessus !**

# Stratégie de Backup à Chaud - Réflexion

## 🎯 Objectif

Sauvegarder Postgres et Redis **pendant qu'ils tournent** (à chaud), sans les arrêter.

---

## ✅ Backup à chaud : C'est possible et sûr !

### PostgreSQL : `pg_dump` ✅

```bash
pg_dump -h localhost -U admin -d chat_studio > backup.sql
```

**Comment ça marche :**
- pg_dump crée une copie cohérente de la base
- Utilise les transactions MVCC de Postgres
- La base continue de tourner normalement
- ✅ **100% sûr, même en production**

**Avantages :**
- Pas de downtime
- Backup cohérent (point-in-time)
- Compression possible
- Backup au niveau logique (portable)

**Inconvénients :**
- Plus lent qu'un snapshot (mais acceptable)
- Nécessite de l'espace disque temporaire

---

### Redis : `SAVE` ou `BGSAVE` ✅

```bash
# Option 1 : SAVE (synchrone, bloque Redis quelques secondes)
redis-cli SAVE

# Option 2 : BGSAVE (asynchrone, recommandé)
redis-cli BGSAVE
```

**Comment ça marche :**
- Crée un fichier `dump.rdb` (snapshot)
- BGSAVE = fork en background (pas de blocage)
- ✅ **Sûr pour production**

**Avantages :**
- Rapide (quelques secondes)
- Pas de downtime (BGSAVE)
- Format compact

**Inconvénients :**
- Point-in-time (peut perdre quelques secondes)
- Nécessite de la RAM (fork)

---

## 📅 Votre stratégie : Toutes les 3 heures

### Fréquence proposée

```
00:00 → Backup #1
03:00 → Backup #2
06:00 → Backup #3
09:00 → Backup #4
12:00 → Backup #5
15:00 → Backup #6
18:00 → Backup #7
21:00 → Backup #8
```

**8 backups par jour**

---

### Rotation : Garder 1 par jour

```
Stratégie "dernier du jour" :

Jour 1 (2025-11-20) :
  - 00:00 → Créé, puis écrasé par 03:00
  - 03:00 → Créé, puis écrasé par 06:00
  - ...
  - 21:00 → Créé, GARDÉ (dernier du jour)

Jour 2 (2025-11-21) :
  - 00:00 → Créé, puis écrasé par 03:00
  - ...
  - 21:00 → Créé, GARDÉ (dernier du jour)

...

Après 30 jours → On a 30 backups (1 par jour à 21:00)
```

**Résultat :**
- Backups récents : Toutes les 3h (jour en cours)
- Backups anciens : 1 par jour (historique)
- Rotation : Garder X jours (configurable)

---

## 🗂️ Organisation des backups

### Structure proposée

```
/mnt/nfs-storage/hot-backups/
├── postgres/
│   ├── chat_studio/
│   │   ├── 2025-11-20_00-00.sql.gz     ← Écrasé
│   │   ├── 2025-11-20_03-00.sql.gz     ← Écrasé
│   │   ├── ...
│   │   ├── 2025-11-20_21-00.sql.gz     ← GARDÉ (dernier du jour)
│   │   ├── 2025-11-19_21-00.sql.gz     ← Jour précédent
│   │   └── 2025-11-18_21-00.sql.gz     ← Il y a 2 jours
│   ├── db3/
│   │   └── ...
│   └── azychat/
│       └── ...
├── redis/
│   ├── 2025-11-20_00-00.rdb.gz
│   ├── 2025-11-20_03-00.rdb.gz
│   └── ...
└── metadata/
    └── last_backup.log  ← Pour monitoring
```

---

## 🔐 Sécurité : Réplication des backups

### Ne pas garder UNIQUEMENT sur databases !

```
databases → /mnt/nfs-storage/hot-backups/  ← Backup initial
         │
         ├─→ rsync vers host2:/backup/
         ├─→ rsync vers host3:/backup/
         └─→ rsync vers host4:/backup/

Si databases tombe → Backups disponibles sur 3 autres nœuds !
```

**Ou mieux : Si /mnt/nfs-storage est un NFS partagé, c'est déjà répliqué**

---

## ⚙️ Scripts à créer

### 1. `backup-postgres.sh`
- Détecte tous les conteneurs Postgres
- Fait un pg_dump de chaque base
- Compresse (gzip)
- Timestamp dans le nom
- Log les résultats

### 2. `backup-redis.sh`
- Trouve le conteneur Redis
- Exécute BGSAVE
- Copie dump.rdb
- Compresse
- Timestamp

### 3. `backup-rotation.sh`
- Liste les backups
- Garde le dernier de chaque jour
- Supprime les autres
- Garde X jours d'historique (configurable)

### 4. `backup-replicate.sh`
- Synchronise vers les autres nœuds
- Utilise rsync
- Vérifie les checksums

### 5. `restore-database.sh`
- Script interactif de restore
- Liste les backups disponibles
- Restore Postgres ou Redis
- Teste la connectivité

---

## 📊 Espace disque requis

### Estimation pour votre setup :

```
Postgres chat_studio : ~500 MB (estimation)
Postgres db3 : ~200 MB (estimation)
Redis : ~50 MB (estimation)

Par backup (compressé) : ~200 MB (compression ~70%)

8 backups/jour × 200 MB = 1.6 GB par jour (max)
30 jours × 200 MB = 6 GB pour l'historique

Total requis : ~10 GB
```

**Vérifiez l'espace disponible :**
```bash
df -h /mnt/nfs-storage
```

---

## ⏱️ Temps de backup

### Estimations :

- **Postgres (500 MB)** : 1-2 minutes
- **Redis (50 MB)** : 10-20 secondes
- **Compression** : 30 secondes
- **Total par run** : ~3 minutes

**Impact :** Quasi-nul (processus en background)

---

## 🧪 Plan de test

### Après mise en place :

1. **Test de backup**
   ```bash
   # Lancer manuellement
   /usr/local/bin/backup-postgres.sh
   /usr/local/bin/backup-redis.sh

   # Vérifier les fichiers
   ls -lh /mnt/nfs-storage/hot-backups/
   ```

2. **Test de restore**
   ```bash
   # Créer une base de test
   # Restaurer un backup
   # Vérifier les données
   ```

3. **Test de rotation**
   ```bash
   # Simuler plusieurs jours
   # Vérifier que seul le dernier du jour est gardé
   ```

4. **Test de réplication**
   ```bash
   # Vérifier que les backups sont sur les autres nœuds
   ssh host2 "ls /backup/hot-backups/"
   ```

---

## 🚨 Monitoring

### Alertes à mettre en place :

1. **Backup failed** → Email/notification
2. **Espace disque < 10%** → Alerte
3. **Backup trop ancien** (>4h) → Alerte
4. **Réplication failed** → Alerte

### Log centralisé :

```bash
/var/log/hot-backups.log

[2025-11-20 03:00:01] START backup-postgres.sh
[2025-11-20 03:00:45] chat_studio: 523 MB backed up
[2025-11-20 03:01:12] db3: 187 MB backed up
[2025-11-20 03:01:30] END backup-postgres.sh (SUCCESS)
```

---

## 📋 Checklist de mise en place

- [ ] Créer les scripts de backup
- [ ] Tester les backups manuellement
- [ ] Configurer la rotation
- [ ] Mettre en place le cron (toutes les 3h)
- [ ] Configurer la réplication vers autres nœuds
- [ ] Documenter la procédure de restore
- [ ] Tester un restore complet
- [ ] Mettre en place le monitoring
- [ ] Tester après 7 jours (vérifier rotation)

---

## 💡 Améliorations futures (optionnelles)

### 1. Backup incrémental (WAL shipping)
Postgres peut faire des backups continus avec WAL (Write-Ahead Log)
→ Point-in-time recovery à la seconde près

### 2. Encryption
Chiffrer les backups (gpg ou openssl)
→ Sécurité renforcée

### 3. Backup distant
Copier vers un cloud (S3, Backblaze B2)
→ Protection contre sinistre complet

### 4. Notifications
Slack/Discord/Email en cas de problème
→ Monitoring proactif

---

## ❓ Questions à valider

**Q1: Où sont stockés les backups actuels ?**
```bash
ls -lh /mnt/nfs-storage/
df -h /mnt/nfs-storage/
```

**Q2: /mnt/nfs-storage est-il un NFS partagé ou local ?**
- Si NFS → Déjà accessible depuis tous les nœuds ✅
- Si local → Besoin de rsync vers autres nœuds

**Q3: Combien de jours garder ?**
- 7 jours ? (1 semaine)
- 30 jours ? (1 mois)
- 90 jours ? (3 mois)

**Q4: Besoin d'alerting ?**
- Email ?
- Slack/Discord ?
- Juste logs ?

---

## 🎯 Conclusion

**Backup à chaud :**
- ✅ Faisable et sûr
- ✅ Pas de downtime
- ✅ Production-ready

**Fréquence 3h :**
- ✅ Bon compromis
- ⚠️ Max 3h de perte en cas de crash

**Rotation 1/jour :**
- ✅ Économise l'espace
- ✅ Garde un historique long

**Prêt à implémenter ?** Je crée les scripts !

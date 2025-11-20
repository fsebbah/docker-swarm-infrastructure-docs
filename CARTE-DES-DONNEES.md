# Carte complète des données - Docker Swarm

**Généré le : 2025-11-20**
**Cluster : databases, host2, host3, host4**

---

## 📊 Vue d'ensemble

| Service | Type | Volume | Stockage physique | Nœud actuel | État |
|---------|------|--------|-------------------|-------------|------|
| **azychat_postgres** | PostgreSQL | azychat_pg_data | NFS 192.168.1.163 (host4) | host4 (contraint) | 🔴 DOWN |
| **azychat_redis** | Redis | azychat_redis_data | NFS 192.168.1.163 (host4) | databases | ✅ UP |
| **azychat_qdrant** | Qdrant | azychat_qdrant_data | NFS 192.168.1.163 (host4) | databases | ✅ UP |
| **chat_studio_postgres** | PostgreSQL | chat_studio_postgres_data | Local databases | databases | ✅ UP |
| **db3_postgres** | PostgreSQL | db3_postgres_data | Local databases | databases | ✅ UP |
| **celery_worker** | Worker | (aucun) | N/A | databases | ✅ UP |
| **celery_flower** | Monitoring | (aucun) | N/A | databases | ✅ UP |
| **torah_qdrant** | Qdrant | qdrant_data2 | Local | Variable | ✅ UP |
| **qdrant-isolated-***| Qdrant test | (volumes divers) | Local | Variable | ✅ UP |

---

## 🗺️ Carte physique des données

### 📦 Sur databases (192.168.1.185)

```
/data/docker/volumes/
├── chat_studio_postgres_chat_studio_data/_data/  ← PostgreSQL chat_studio
│   └── Taille: ~500 MB (estimation)
│   └── Type: DISQUE LOCAL
│   └── Critique: ⚠️ TRÈS IMPORTANT
│
├── db3_postgres_db3_data/_data/                  ← PostgreSQL db3
│   └── Taille: ~200 MB (estimation)
│   └── Type: DISQUE LOCAL
│   └── Critique: ⚠️ IMPORTANT
│
└── (volumes montés via NFS vers host4)
    ├── azychat_pg_data → NFS 192.168.1.163:/mnt/nfsdata/postgres
    ├── azychat_redis_data → NFS 192.168.1.163:/mnt/nfsdata/redis
    └── azychat_qdrant_data → NFS 192.168.1.163:/mnt/nfsdata/qdrant
```

**Point critique :**
- ✅ chat_studio et db3 : Données en local (rapide, mais SPOF)
- ⚠️ azychat_* : Dépendent de host4 NFS (192.168.1.163)

---

### 📦 Sur host4 (192.168.1.163)

```
/mnt/nfsdata/
├── postgres/     ← azychat_postgres (base de données principale)
│   └── Critique: 🔴 ULTRA IMPORTANT
│   └── Accessible via: NFS depuis les autres nœuds
│   └── Problème actuel: host2/host3 ne peuvent pas y accéder (no route to host)
│
├── redis/        ← azychat_redis (queue de tâches)
│   └── Critique: ⚠️ IMPORTANT
│   └── Accessible via: NFS
│
└── qdrant/       ← azychat_qdrant (base vectorielle)
    └── Critique: ⚠️ IMPORTANT
    └── Accessible via: NFS
```

**Point critique :**
- 🔴 **host4 est un SPOF** pour azychat_postgres, redis, qdrant
- ⚠️ Problème réseau : host2 et host3 ne peuvent pas accéder à 192.168.1.163

---

### 📦 NFS partagé (192.168.1.4)

```
/mnt/nfs-storage/
├── docker-volumes/           ← Backups volumes (rsync quotidien)
├── hot-backups/ (futur)      ← Backups à chaud (à installer)
│   ├── postgres/
│   └── redis/
└── 545 GB disponibles
```

**Point fort :**
- ✅ Accessible depuis TOUS les nœuds (databases, host2, host3, host4)
- ✅ Idéal pour backups et données partagées

---

## 🔴 Points critiques identifiés

### 1. azychat_postgres DOWN ❌

**Problème :**
```
Volume: NFS 192.168.1.163:/mnt/nfsdata/postgres
Erreur: "no route to host" depuis host2/host3
État: Service à 0/1
```

**Solution immédiate :**
```bash
# Contraindre sur host4 uniquement
docker service update --constraint-add 'node.hostname == host4' azychat_postgres
```

**Données :** ULTRA IMPORTANTES, ne pas toucher avant backup

---

### 2. Dépendance à host4 (192.168.1.163) ⚠️

**Services concernés :**
- azychat_postgres
- azychat_redis
- azychat_qdrant

**Problème :**
- Si host4 tombe → Ces 3 services perdent leurs données
- host2 et host3 ne peuvent pas accéder au NFS de host4

**Options :**

#### Option A : Garder comme ça (SIMPLE) ✅
```
✅ Performances optimales
✅ Pas de changement
⚠️ host4 reste un SPOF
→ Solution: Backups automatiques (déjà prêts)
```

#### Option B : Migrer vers NFS partagé (192.168.1.4) 🔄
```
✅ Accessible depuis tous les nœuds
✅ Meilleure résilience
⚠️ Légère baisse de performance
→ Nécessite migration avec downtime
```

---

### 3. chat_studio et db3 : SPOF sur databases 📍

**Stockage :** Local sur databases uniquement

**Si databases tombe :**
```
❌ chat_studio_postgres inaccessible
❌ db3_postgres inaccessible
❌ Celery worker/flower down
```

**Solution :**
- Backups automatiques toutes les 3h (déjà préparés)
- Restore en 5-10 min sur un autre nœud

---

## 📋 Checklist de sécurisation

### Immédiat (AUJOURD'HUI)

- [ ] **Redémarrer azychat_postgres** avec contrainte host4
  ```bash
  docker service update --constraint-add 'node.hostname == host4' azychat_postgres
  ```

- [ ] **Installer les backups automatiques**
  ```bash
  cd /home/fsebb/data_proces/swarm-restart-service
  sudo ./install-backups.sh
  ```

### Court terme (CETTE SEMAINE)

- [ ] Vérifier la taille réelle des données
  ```bash
  du -sh /data/docker/volumes/chat_studio_postgres_chat_studio_data/
  du -sh /data/docker/volumes/db3_postgres_db3_data/
  ssh host4.local "du -sh /mnt/nfsdata/postgres/"
  ```

- [ ] Tester un restore de backup

### Moyen terme (DANS 1 MOIS)

- [ ] Décider : Garder NFS host4 OU migrer vers NFS partagé
- [ ] Documenter la procédure de restore pour chaque service
- [ ] Tester un failover complet (simulation panne)

---

## 🔧 Commandes utiles

### Voir où tourne chaque service

```bash
docker service ps azychat_postgres --format "{{.Node}}: {{.CurrentState}}"
docker service ps chat_studio_postgres_chat_studio --format "{{.Node}}: {{.CurrentState}}"
```

### Vérifier l'espace disque

```bash
# Sur databases
df -h /data/docker/volumes/

# Sur host4
ssh host4.local "df -h /mnt/nfsdata/"

# NFS partagé
df -h /mnt/nfs-storage/
```

### Taille des volumes

```bash
docker system df -v | grep -A 20 "Local Volumes"
```

---

## 🎯 Recommandations par priorité

### PRIORITÉ 1 (URGENT) 🔴

1. **Redémarrer azychat_postgres** (contrainte host4)
2. **Installer les backups automatiques** (protection immédiate)

### PRIORITÉ 2 (IMPORTANT) 🟡

3. **Vérifier pourquoi host2/host3 ne peuvent pas accéder à host4**
   - Firewall ?
   - Routing ?
   - NFS non exporté correctement ?

4. **Documenter la procédure de restore** pour chaque service

### PRIORITÉ 3 (OPTIONNEL) 🟢

5. **Évaluer la migration vers NFS partagé** (192.168.1.4)
   - Avantages : Tous les nœuds peuvent accéder
   - Inconvénients : Légère perte de performance

6. **Considérer Patroni** si critique
   - Réplication Postgres automatique
   - Failover en 30 secondes

---

## 📈 Espace disque prévu

### Données actuelles (estimations)

```
chat_studio_postgres : ~500 MB
db3_postgres         : ~200 MB
azychat_postgres     : ~? MB (à vérifier)
azychat_redis        : ~50 MB
azychat_qdrant       : ~? MB (à vérifier)

Total estimé : ~1-2 GB
```

### Backups (avec rotation 30 jours)

```
Backups/jour         : ~500 MB (compressés)
30 jours d'historique: ~15 GB

Espace NFS disponible: 545 GB → Largement suffisant
```

---

## ✅ Conclusion

### Points forts

✅ Redémarrage automatique après reboot (installé)
✅ NFS partagé accessible (192.168.1.4)
✅ Scripts de backup prêts

### Points faibles

🔴 azychat_postgres DOWN (réseau host4)
⚠️ Dépendance forte à host4 pour azychat_*
⚠️ Pas de backups automatiques encore

### Action immédiate

```bash
# 1. Relancer azychat_postgres
docker service update --constraint-add 'node.hostname == host4' azychat_postgres

# 2. Installer les backups
cd /home/fsebb/data_proces/swarm-restart-service
sudo ./install-backups.sh
```

**Après ces 2 actions, vous êtes protégés ! 🎯**

# Guide complet : Registry Docker Privé

## 🎯 Objectif

Éliminer le SPOF (Single Point of Failure) en permettant aux services de tourner sur n'importe quel nœud du cluster.

## 📊 Avant / Après

### AVANT (situation actuelle)
```
databases tombe → ❌ celery_worker, celery_flower, postgres arrêtés
Raison : Images uniquement sur databases
        Contrainte : node.hostname == databases
```

### APRÈS (avec registry)
```
databases tombe → ✅ Swarm reschedule automatiquement sur host2/host3/host4
Raison : Images disponibles sur TOUS les nœuds via registry
        Plus de contrainte de placement
```

---

## 🚀 Procédure complète (30 minutes)

### Prérequis

- Accès au nœud databases
- Services celery actuellement fonctionnels
- 4 nœuds managers actifs

### ⚠️ IMPORTANT : Postgres

**Cette procédure concerne UNIQUEMENT celery_worker et celery_flower.**

Pour `chat_studio_postgres_chat_studio`, c'est plus complexe car il nécessite :
- Un volume partagé (NFS, GlusterFS) OU
- Une solution de cluster PostgreSQL (Patroni, Stolon)

Nous garderons Postgres sur databases pour le moment.

---

## Étape 1 : Créer le registry (5 min)

```bash
cd /home/fsebb/data_proces/swarm-restart-service
chmod +x setup-registry.sh
./setup-registry.sh
```

**Ce qui se passe :**
- Création d'un service Swarm nommé "registry"
- Écoute sur le port 5000
- Stockage des images dans un volume Docker persistent
- Service contraint au nœud databases (le registry peut rester là)

**Vérification :**
```bash
# Le service est-il actif ?
docker service ls | grep registry

# Le registry répond-il ?
curl http://localhost:5000/v2/_catalog
# Résultat attendu : {"repositories":[]}
```

---

## Étape 2 : Migrer les images vers le registry (10 min)

```bash
chmod +x migrate-images-to-registry.sh
./migrate-images-to-registry.sh
```

**Ce qui se passe :**
1. Tag de `celery_worker:latest` → `databases.local:5000/celery_worker:latest`
2. Push vers le registry
3. Tag de `celery_flower:latest` → `databases.local:5000/celery_flower:latest`
4. Push vers le registry

**Vérification :**
```bash
# Voir les images dans le registry
curl http://localhost:5000/v2/_catalog

# Résultat attendu :
# {
#   "repositories": [
#     "celery_flower",
#     "celery_worker"
#   ]
# }

# Voir les tags disponibles
curl http://localhost:5000/v2/celery_worker/tags/list
curl http://localhost:5000/v2/celery_flower/tags/list
```

---

## Étape 3 : Configuration des autres nœuds (5 min)

Les autres nœuds doivent pouvoir accéder au registry sans SSL.

**Sur CHAQUE nœud (host2, host3, host4) :**

```bash
# Se connecter au nœud
ssh host2.local

# Éditer la config Docker
sudo nano /etc/docker/daemon.json
```

Ajouter :
```json
{
  "insecure-registries": ["databases.local:5000"]
}
```

Si le fichier existe déjà et contient autre chose, ajoutez juste la ligne `"insecure-registries"`.

```bash
# Redémarrer Docker
sudo systemctl restart docker

# Tester l'accès au registry
curl http://databases.local:5000/v2/_catalog

# Sortir
exit
```

**Répéter sur host3.local et host4.local.**

---

## Étape 4 : Mettre à jour les services (10 min)

⚠️ **ATTENTION : Cette étape redémarre les services Celery !**

Assurez-vous qu'aucune tâche critique n'est en cours.

```bash
cd /home/fsebb/data_proces/swarm-restart-service
chmod +x update-services-to-registry.sh
./update-services-to-registry.sh
```

**Ce qui se passe :**
1. Les services passent de `celery_worker:latest` → `databases.local:5000/celery_worker:latest`
2. Les contraintes `node.hostname == databases` sont supprimées
3. Swarm peut maintenant placer les tâches sur n'importe quel nœud

**Vérification :**
```bash
# Voir l'état des services
docker service ls

# Voir où tournent les tâches
docker service ps celery_stack_celery_worker
docker service ps celery_stack_celery_flower

# Vérifier qu'il n'y a plus de contraintes
docker service inspect celery_stack_celery_worker \
  --format '{{json .Spec.TaskTemplate.Placement}}' | python3 -m json.tool

# Résultat attendu : {} ou null (pas de contraintes)
```

---

## ✅ Résultat final

### Ce qui a changé

1. **Registry privé actif**
   - Accessible sur `databases.local:5000`
   - Contient vos images Celery

2. **Services sans contrainte**
   - Peuvent tourner sur n'importe quel nœud
   - Swarm gère automatiquement le placement

3. **Haute disponibilité**
   - Si databases tombe, les services Celery migrent automatiquement
   - Seul Postgres reste bloqué (pour le moment)

### Test de basculement (optionnel)

Pour tester que ça fonctionne vraiment :

```bash
# Mettre le nœud databases en mode drain (plus de nouveaux conteneurs)
docker node update --availability drain databases

# Observer la migration
watch -n 1 'docker service ps celery_stack_celery_worker'

# Les tâches devraient migrer vers host2/host3/host4

# Remettre databases en actif
docker node update --availability active databases
```

---

## 📈 Workflow de mise à jour future

Quand vous modifiez le code de Celery :

```bash
# 1. Rebuilder l'image
docker build -t celery_worker:latest -f Dockerfile.celery .

# 2. Tag avec le registry
docker tag celery_worker:latest databases.local:5000/celery_worker:latest

# 3. Push vers le registry
docker push databases.local:5000/celery_worker:latest

# 4. Mettre à jour le service
docker service update --image databases.local:5000/celery_worker:latest \
  celery_stack_celery_worker

# Swarm va faire un rolling update automatique !
```

---

## 🔒 Sécurisation (optionnel, pour plus tard)

Le registry actuel est en HTTP (non sécurisé). Pour la production :

1. **Ajouter un certificat SSL/TLS**
2. **Ajouter une authentification** (basic auth ou token)
3. **Limiter l'accès réseau** (firewall)

Guide : https://docs.docker.com/registry/deploying/

---

## 🆘 Dépannage

### Le registry ne démarre pas

```bash
docker service logs registry
```

### Les nœuds ne peuvent pas pull depuis le registry

```bash
# Sur le nœud en question
curl http://databases.local:5000/v2/_catalog

# Si ça échoue, vérifier :
# 1. /etc/docker/daemon.json contient bien "insecure-registries"
# 2. Docker a été redémarré
# 3. Le nœud peut pinger databases.local
```

### Les services ne migrent pas

Les services ne migrent PAS automatiquement.
Ils migreront seulement si :
- Un nœud tombe
- Vous faites un `docker service update`
- Vous mettez un nœud en drain

---

## 📝 Notes importantes

1. **Le registry reste sur databases** - Ce n'est pas un problème car :
   - Les images sont déjà téléchargées sur les nœuds qui les utilisent
   - Si le registry tombe temporairement, les services continuent de tourner
   - Les images sont en cache local

2. **Postgres n'est PAS migré** - Nécessite un setup plus complexe avec volumes partagés

3. **Espace disque** - Le registry stocke les images. Surveillez l'espace sur databases :
   ```bash
   docker system df
   docker volume ls
   ```

4. **Backup du registry** - Le volume `registry-data` contient toutes vos images :
   ```bash
   # Backup
   docker run --rm -v registry-data:/data -v $(pwd):/backup \
     alpine tar czf /backup/registry-backup.tar.gz /data
   ```

---

## ❓ Questions fréquentes

**Q: Dois-je vraiment faire tout ça ?**
R: Non, c'est optionnel. Votre setup actuel fonctionne. Mais ça élimine le SPOF.

**Q: Ça va casser quelque chose ?**
R: Non, les services seront redémarrés mais avec les mêmes images. Risque minimal.

**Q: Combien d'espace disque faut-il ?**
R: ~2x la taille de vos images (une copie locale + une dans le registry)

**Q: Et si je veux revenir en arrière ?**
R: Facile :
```bash
docker service update --image celery_worker:latest \
  --constraint-add 'node.hostname == databases' \
  celery_stack_celery_worker
```

**Q: Le registry est-il sécurisé ?**
R: Pour un usage interne c'est OK. Pour exposer à l'extérieur, ajoutez SSL/auth.

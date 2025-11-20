# Index des fichiers - Docker Swarm Solutions

Ce dossier contient deux solutions pour améliorer la fiabilité de votre cluster Docker Swarm.

## 📁 Structure des fichiers

```
swarm-restart-service/
│
├── 🎯 PROBLÈME 1 : Services qui ne redémarrent pas au reboot
│   ├── README.md                           ← Documentation complète
│   ├── DEPLOIEMENT-RAPIDE.md              ← Guide rapide
│   ├── restart-swarm-services.sh          ← Script de redémarrage
│   ├── restart-swarm-services.service     ← Service systemd
│   ├── deploy-to-all-nodes.sh             ← Déploiement automatique
│   └── verify-deployment.sh               ← Vérification
│
└── 🎯 PROBLÈME 2 : Single Point of Failure (SPOF)
    ├── REGISTRY-SIMPLE.md                 ← Explication simple du concept
    ├── GUIDE-REGISTRY.md                  ← Guide complet étape par étape
    ├── setup-registry.sh                  ← 1. Créer le registry
    ├── migrate-images-to-registry.sh      ← 2. Migrer les images
    └── update-services-to-registry.sh     ← 3. Mettre à jour les services
```

---

## 🚨 PROBLÈME 1 : Services qui ne redémarrent pas au reboot

### Symptôme
```
Au reboot du serveur, ces services restent à 0/1 :
- celery_stack_celery_flower
- celery_stack_celery_worker
- chat_studio_postgres_chat_studio

Erreur : "cannot create a swarm scoped network when swarm is not active"
```

### Cause
Les services tentent de démarrer avant que Docker Swarm soit complètement stabilisé (cluster à 4 nœuds).

### Solution : ✅ DÉJÀ INSTALLÉE sur databases.local

Un service systemd attend 30 secondes après la stabilisation du Swarm puis redémarre les services en échec.

### Fichiers concernés
- `restart-swarm-services.sh` : Script de redémarrage intelligent
- `restart-swarm-services.service` : Service systemd
- `deploy-to-all-nodes.sh` : Pour déployer sur tous les nœuds
- `verify-deployment.sh` : Pour vérifier l'installation

### Documentation
- 📖 `README.md` : Documentation technique complète
- 📖 `DEPLOIEMENT-RAPIDE.md` : Guide de déploiement rapide

### Statut actuel
✅ **Installé sur** : databases.local, host2.local, host3.local, host4.local
✅ **Actif** : Le service se lancera au prochain reboot

---

## 🚨 PROBLÈME 2 : Single Point of Failure (SPOF)

### Symptôme
```
Si databases.local tombe → Tout s'arrête
- celery_worker : 0/2
- celery_flower : 0/1
- postgres : 0/1

Les services ont une contrainte : node.hostname == databases
```

### Cause
Les images Docker sont construites localement sur databases.local et ne sont pas disponibles sur les autres nœuds.

### Solution : Docker Registry Privé

Créer un "entrepôt centralisé" d'images Docker accessible par tous les nœuds du cluster.

### Avantages
- ✅ Les services peuvent tourner sur N'IMPORTE QUEL nœud
- ✅ Si databases tombe, Swarm reschedule automatiquement
- ✅ Élimine le SPOF
- ✅ Production-ready

### Fichiers concernés
- `setup-registry.sh` : Crée le registry
- `migrate-images-to-registry.sh` : Migre vos images
- `update-services-to-registry.sh` : Met à jour les services

### Documentation
- 📖 `REGISTRY-SIMPLE.md` : Explication simple et didactique ← **COMMENCER ICI**
- 📖 `GUIDE-REGISTRY.md` : Guide complet avec toutes les étapes

### Statut actuel
❌ **Non installé** : Optionnel, à faire si vous voulez éliminer le SPOF

### Durée d'installation
⏱️ ~30 minutes

---

## 🎯 Par où commencer ?

### Vous venez d'arriver ?
1. Lisez `README.md` pour comprendre le problème 1 (résolu)
2. Lisez `REGISTRY-SIMPLE.md` pour comprendre le problème 2

### Vous voulez installer le registry ?
1. Lisez `REGISTRY-SIMPLE.md` (concept)
2. Suivez `GUIDE-REGISTRY.md` (installation)
3. Lancez les scripts dans l'ordre :
   ```bash
   ./setup-registry.sh
   ./migrate-images-to-registry.sh
   ./update-services-to-registry.sh
   ```

### Vous voulez juste vérifier que tout va bien ?
```bash
# Problème 1 : Services au reboot
systemctl status restart-swarm-services.service
sudo cat /var/log/restart-swarm-services.log

# Problème 2 : SPOF
docker service ls
docker service ps celery_stack_celery_worker
```

---

## ❓ FAQ Rapide

**Q: Dois-je installer le registry ?**
R: Non, c'est optionnel. Le problème 1 est déjà résolu. Le registry élimine le SPOF.

**Q: Combien de temps ça prend ?**
R: Registry : ~30 min. Redémarrage auto : déjà installé.

**Q: C'est risqué ?**
R: Non, tout est réversible. Le registry est testé et documenté.

**Q: Et pour Postgres ?**
R: Postgres nécessite des volumes partagés (NFS/GlusterFS) ou un cluster Patroni. Plus complexe.

**Q: Ça va coûter cher en ressources ?**
R: Le registry prend ~100 Mo RAM + l'espace disque pour les images (~2x leur taille).

---

## 📞 Support

Tous les scripts sont commentés et documentés.

En cas de problème :
1. Vérifiez les logs : `docker service logs <service>`
2. Consultez la documentation : `GUIDE-REGISTRY.md`
3. Les scripts sont idempotents (relancer = pas de problème)

---

## 🔄 Mise à jour future

### Quand vous modifiez le code Celery :

**Sans registry (actuel) :**
```bash
docker build -t celery_worker:latest .
docker service update --force celery_stack_celery_worker
```

**Avec registry (après installation) :**
```bash
docker build -t celery_worker:latest .
docker tag celery_worker:latest databases.local:5000/celery_worker:latest
docker push databases.local:5000/celery_worker:latest
docker service update --image databases.local:5000/celery_worker:latest \
  celery_stack_celery_worker
```

Le rolling update est automatique sur tous les nœuds !

---

## ✅ Checklist complète

- [x] Services redémarrent automatiquement après reboot (FAIT)
- [ ] Registry Docker privé installé (OPTIONNEL)
- [ ] Images migrées vers le registry (OPTIONNEL)
- [ ] Services sans contrainte de placement (OPTIONNEL)
- [ ] Haute disponibilité pour Celery (OPTIONNEL)
- [ ] Haute disponibilité pour Postgres (FUTUR - complexe)

---

**Version du package** : 2025-11-20
**Testé sur** : Docker Swarm 29.0.2, Ubuntu/Raspberry Pi OS

# Guide de déploiement rapide

## Situation actuelle

✅ **Nœud "databases" : DÉJÀ INSTALLÉ ET TESTÉ**

Les autres nœuds (host2, host3, host4) n'ont pas encore le service.

## Qui a besoin du service ?

### Installation minimale (suffisante pour vos services actuels)
- **Nœud "databases" uniquement** ← DÉJÀ FAIT ✓

Tous vos services problématiques (celery_flower, celery_worker, postgres_chat_studio)
sont contraints au nœud "databases", donc celui-ci suffit pour le moment.

### Installation complète (recommandée pour l'avenir)
- **Tous les nœuds managers** : databases, host2, host3, host4

Utile si vous ajoutez des services sans contraintes de placement ou si vous modifiez
les contraintes existantes.

---

## OPTION 1 : Déploiement automatique sur tous les nœuds

### Étape 1 : Vérifier l'accès SSH

```bash
# Tester l'accès SSH vers chaque nœud
ssh host2 "hostname"
ssh host3 "hostname"
ssh host4 "hostname"
```

**Si ça ne fonctionne pas**, configurez SSH d'abord :

```bash
# Générer une clé SSH si vous n'en avez pas
ssh-keygen -t ed25519 -C "databases-swarm"

# Copier la clé vers les autres nœuds
ssh-copy-id fsebb@host2
ssh-copy-id fsebb@host3
ssh-copy-id fsebb@host4
```

### Étape 2 : Lancer le déploiement

```bash
cd /home/fsebb/data_proces/swarm-restart-service
./deploy-to-all-nodes.sh
```

### Étape 3 : Vérifier l'installation

```bash
./verify-deployment.sh
```

---

## OPTION 2 : Installation manuelle sur chaque nœud

Si vous n'avez pas SSH configuré ou préférez faire manuellement :

### Sur host2

```bash
# Se connecter à host2
ssh host2

# Installer
cd /home/fsebb/data_proces/swarm-restart-service
sudo cp restart-swarm-services.sh /usr/local/bin/
sudo chmod +x /usr/local/bin/restart-swarm-services.sh
sudo cp restart-swarm-services.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable restart-swarm-services.service

# Vérifier
systemctl status restart-swarm-services.service

# Sortir
exit
```

### Sur host3

Répéter les mêmes commandes en remplaçant `host2` par `host3`

### Sur host4

Répéter les mêmes commandes en remplaçant `host2` par `host4`

---

## Test après installation

Sur n'importe quel nœud où vous avez installé le service :

```bash
# Tester manuellement
sudo /usr/local/bin/restart-swarm-services.sh

# Voir les logs
sudo cat /var/log/restart-swarm-services.log
```

---

## Résumé de ce qui se passe au prochain reboot

1. Le serveur démarre
2. Docker démarre
3. Docker Swarm s'initialise
4. Les services tentent de démarrer (et échouent car Swarm pas stable)
5. ⏰ **30 secondes après la stabilisation du Swarm**
6. ✅ Le script redémarre automatiquement les services en échec

---

## Questions fréquentes

**Q: Est-ce que je DOIS installer sur tous les nœuds ?**
R: Non, pour vos services actuels, "databases" suffit (et c'est déjà fait). Les autres nœuds sont optionnels pour l'avenir.

**Q: Que se passe-t-il si je redémarre maintenant ?**
R: Le nœud "databases" redémarrera automatiquement les 3 services problématiques après 30 secondes de stabilisation du cluster.

**Q: Comment savoir si ça a fonctionné après un reboot ?**
R: `sudo cat /var/log/restart-swarm-services.log` et `docker service ls`

**Q: Je peux désactiver le service ?**
R: Oui : `sudo systemctl disable restart-swarm-services.service`

**Q: Ça va ralentir le démarrage ?**
R: Le script ajoute ~30-60 secondes après l'activation du Swarm, mais c'est nécessaire pour la stabilisation du cluster.

# Timeline : Qu'est-ce qui se passe et quand ?

## 🎬 Scénario complet avec timeline

### ⏰ T0 : État initial (AVANT registry)

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  databases   │  │    host2     │  │    host3     │  │    host4     │
│  ✅ UP       │  │  ✅ UP       │  │  ✅ UP       │  │  ✅ UP       │
├──────────────┤  ├──────────────┤  ├──────────────┤  ├──────────────┤
│ 📦 celery_   │  │              │  │              │  │              │
│    worker    │  │ ❌ PAS       │  │ ❌ PAS       │  │ ❌ PAS       │
│              │  │ D'IMAGE      │  │ D'IMAGE      │  │ D'IMAGE      │
│ 📦 celery_   │  │              │  │              │  │              │
│    flower    │  │              │  │              │  │              │
└──────────────┘  └──────────────┘  └──────────────┘  └──────────────┘

Services Celery :
  ✅ 2/2 workers RUNNING (sur databases uniquement)
  ✅ 1/1 flower RUNNING (sur databases uniquement)
```

---

### ⏰ T1 : Installation du registry (5 min)

```bash
./setup-registry.sh
```

**Que se passe-t-il ?**

```
┌──────────────┐
│  databases   │
│  ✅ UP       │
├──────────────┤
│ 📦 celery    │
│ 📦 flower    │
│              │
│ 🏛️ REGISTRY  │ ← NOUVEAU : Service registry créé
│   :5000      │    (écoute sur port 5000)
└──────────────┘

docker service ls montre maintenant :
  + registry  1/1
```

**Les services Celery ?** → ✅ Continuent de tourner normalement
**Les images ?** → Toujours uniquement sur databases

---

### ⏰ T2 : Push des images dans le registry (2 min)

```bash
./migrate-images-to-registry.sh
```

**Que se passe-t-il ?**

```
┌──────────────┐
│  databases   │
│              │
│ 📦 celery_worker:latest         ─────┐
│ 📦 celery_flower:latest         ─────┤
│                                      │ COPIE
│ 🏛️ REGISTRY                         │
│   ├─ 📦 celery_worker:latest  ◄─────┤
│   └─ 📦 celery_flower:latest  ◄─────┘
└──────────────┘

Les images sont maintenant DUPLIQUÉES :
  - Version originale locale sur databases
  - Copie dans le registry (également sur databases)
```

**Les services Celery ?** → ✅ Continuent de tourner normalement
**Les autres nœuds ?** → Peuvent maintenant télécharger depuis le registry

---

### ⏰ T3 : Configuration des autres nœuds (5 min)

**Sur host2, host3, host4 :**

```bash
# Ajouter dans /etc/docker/daemon.json
"insecure-registries": ["databases.local:5000"]

# Redémarrer Docker
sudo systemctl restart docker
```

**Les services Celery ?** → ✅ Continuent de tourner normalement
**Les autres nœuds ?** → Peuvent maintenant accéder au registry

---

### ⏰ T4 : Mise à jour des services (10 min)

```bash
./update-services-to-registry.sh
```

**Que se passe-t-il ? C'EST ICI QUE LA MAGIE OPÈRE !**

```
Avant l'update :
  celery_worker: image = celery_worker:latest
                 contrainte = node.hostname == databases

Après l'update :
  celery_worker: image = databases.local:5000/celery_worker:latest
                 contrainte = SUPPRIMÉE

Swarm va faire un ROLLING UPDATE :
  1. Arrêter worker.1 sur databases
  2. Le relancer (il peut maintenant aller n'importe où)
  3. Docker pull l'image depuis databases.local:5000
  4. Démarrer le nouveau conteneur
  5. Répéter pour worker.2, flower, etc.
```

**Distribution des images pendant l'update :**

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  databases   │  │    host2     │  │    host3     │  │    host4     │
│              │  │              │  │              │  │              │
│ 🏛️ REGISTRY  │  │              │  │              │  │              │
│   :5000      │  │              │  │              │  │              │
│              │  │              │  │              │  │              │
│ 📦 images    │══╪══► 📦 pull  │  │              │  │              │
│              │  │              │  │              │  │              │
│              │  │              │  │              │  │              │
└──────────────┘  └──────────────┘  └──────────────┘  └──────────────┘

Exemple : Si Swarm décide de placer worker.1 sur host2 :
  1. host2 fait : docker pull databases.local:5000/celery_worker:latest
  2. L'image est téléchargée DEPUIS le registry (sur databases)
  3. host2 stocke l'image en LOCAL (cache)
  4. host2 lance le conteneur
```

**Résultat après T4 :**

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  databases   │  │    host2     │  │    host3     │  │    host4     │
├──────────────┤  ├──────────────┤  ├──────────────┤  ├──────────────┤
│ 📦 celery    │  │ 📦 celery    │  │              │  │              │
│    worker    │  │    worker    │  │              │  │              │
│              │  │    (cache)   │  │              │  │              │
│ 📦 celery    │  │              │  │ 📦 celery    │  │              │
│    flower    │  │              │  │    flower    │  │              │
│              │  │              │  │    (cache)   │  │              │
│ 🏛️ REGISTRY  │  │              │  │              │  │              │
└──────────────┘  └──────────────┘  └──────────────┘  └──────────────┘

Les nœuds qui ont des conteneurs Celery ont maintenant les images !
```

**Les services Celery ?** → ✅ Redémarrés avec les images du registry
**Les contraintes ?** → ❌ Supprimées
**Haute dispo ?** → ✅ ACTIVE !

---

### ⏰ T5 : Utilisation normale (jours/semaines/mois)

**Tous les nœuds fonctionnent normalement.**

```
docker service ls montre :
  celery_worker  2/2  ← Peut être sur n'importe quel nœud
  celery_flower  1/1  ← Peut être sur n'importe quel nœud
```

**Exemple de répartition possible :**

```
databases : worker.1
host2     : worker.2
host3     : flower.1
host4     : (rien pour Celery)
```

---

### ⏰ T6 : PANNE ! databases tombe 💥

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  databases   │  │    host2     │  │    host3     │  │    host4     │
│  ❌ DOWN     │  │  ✅ UP       │  │  ✅ UP       │  │  ✅ UP       │
├──────────────┤  ├──────────────┤  ├──────────────┤  ├──────────────┤
│  💀 MORT     │  │ 📦 celery    │  │ 📦 celery    │  │              │
│              │  │    worker    │  │    flower    │  │              │
│              │  │    (cache)   │  │    (cache)   │  │              │
└──────────────┘  └──────────────┘  └──────────────┘  └──────────────┘

Swarm détecte que databases est down (~30 secondes)

Action automatique de Swarm :
  1. worker.1 était sur databases → reschedule sur host4
  2. host4 a-t-il l'image ?
     → NON, mais il peut la télécharger depuis...
     → ❌ PROBLÈME : le registry est sur databases (down)

⚠️  ATTENTION : On a un problème ici !
```

**STOP ! Problème identifié !**

Le registry est sur databases. Si databases tombe, le registry est inaccessible.

**Mais attendez...**

---

### ⏰ T6b : Ce qui SE PASSE VRAIMENT

```
Swarm essaie de reschedule :
  1. worker.1 → Essaie host4
  2. host4 n'a PAS l'image en cache
  3. host4 essaie de pull depuis databases.local:5000
  4. ❌ Échec (registry down)
  5. ✅ MAIS Swarm essaie host2 (qui a déjà l'image !)
  6. ✅ worker.1 démarre sur host2
```

**Résultat :**

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  databases   │  │    host2     │  │    host3     │  │    host4     │
│  ❌ DOWN     │  │  ✅ UP       │  │  ✅ UP       │  │  ✅ UP       │
├──────────────┤  ├──────────────┤  ├──────────────┤  ├──────────────┤
│              │  │ 📦 worker.1  │  │ 📦 flower.1  │  │              │
│              │  │ 📦 worker.2  │  │              │  │              │
└──────────────┘  └──────────────┘  └──────────────┘  └──────────────┘

Services Celery :
  ✅ 2/2 workers RUNNING (sur host2)
  ✅ 1/1 flower RUNNING (sur host3)
```

**Les services continuent de fonctionner !**

---

### ⏰ T7 : databases revient en ligne

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  databases   │  │    host2     │  │    host3     │  │    host4     │
│  ✅ UP       │  │  ✅ UP       │  │  ✅ UP       │  │  ✅ UP       │
├──────────────┤  ├──────────────┤  ├──────────────┤  ├──────────────┤
│ 🏛️ REGISTRY  │  │ 📦 worker.1  │  │ 📦 flower.1  │  │              │
│              │  │ 📦 worker.2  │  │              │  │              │
└──────────────┘  └──────────────┘  └──────────────┘  └──────────────┘

Swarm NE DÉPLACE PAS automatiquement les services.
Ils restent où ils sont (host2, host3) sauf si vous forcez.

Le registry redevient accessible pour de futures opérations.
```

---

## 📊 Résumé visuel

```
PHASE              QUI EST UP ?    OÙ SONT LES IMAGES ?
─────────────────────────────────────────────────────────
T0  Initial        databases       databases uniquement
T1  Registry       databases       databases + registry
T2  Push           databases       databases + registry
T3  Config         tous            registry
T4  Update         tous            registry + host2/3 (cache)
T5  Normal         tous            tous (selon placement)
T6  PANNE          host2/3/4       host2/3 (cache local)
T7  Retour         tous            tous
```

---

## ✅ Points clés

1. **Les images sont distribuées AVANT toute panne**
   - Pendant le rolling update (T4)
   - Via le registry (qui est accessible)

2. **Le cache local est permanent**
   - Une fois qu'un nœud a pull une image, elle reste
   - Même si le registry tombe temporairement

3. **Le registry peut tomber**
   - Pas grave, les images sont déjà distribuées
   - Seul problème : impossible de pull de NOUVELLES images
   - Les services existants continuent

4. **Pour distribuer sur TOUS les nœuds (même ceux sans services) :**
   ```bash
   # Sur host4 (qui n'a pas de Celery)
   docker pull databases.local:5000/celery_worker:latest
   docker pull databases.local:5000/celery_flower:latest

   # Maintenant host4 peut aussi prendre le relais si besoin
   ```

---

## 🎯 Conclusion

**NON, on n'attend PAS que databases tombe !**

**OUI, on distribue les images PENDANT que databases est UP !**

Ensuite, si databases tombe, les autres nœuds ont déjà tout ce qu'il faut.

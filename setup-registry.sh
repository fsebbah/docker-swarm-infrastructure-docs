#!/bin/bash
# Script pour mettre en place un Docker Registry privé dans le cluster Swarm

set -e

echo "=== Configuration du Docker Registry Privé ==="
echo ""

# 1. Créer le service registry
echo "1️⃣  Création du service registry..."
docker service create \
  --name registry \
  --publish published=5000,target=5000 \
  --constraint 'node.hostname == databases' \
  --mount type=volume,source=registry-data,destination=/var/lib/registry \
  --replicas 1 \
  registry:2

echo "✅ Registry créé sur databases.local:5000"
echo ""

# 2. Attendre que le service soit prêt
echo "2️⃣  Attente du démarrage du registry..."
sleep 10

# 3. Vérifier que le registry fonctionne
echo "3️⃣  Vérification..."
if curl -s http://localhost:5000/v2/_catalog >/dev/null 2>&1; then
    echo "✅ Registry accessible"
else
    echo "⚠️  Attention : le registry n'est peut-être pas encore prêt"
    echo "   Attendez quelques secondes et testez : curl http://localhost:5000/v2/_catalog"
fi

echo ""
echo "=== Registry configuré avec succès ! ==="
echo ""
echo "📍 Adresse du registry : databases.local:5000"
echo ""
echo "Prochaines étapes :"
echo "  1. Tag vos images : docker tag celery_worker:latest databases.local:5000/celery_worker:latest"
echo "  2. Push vers le registry : docker push databases.local:5000/celery_worker:latest"
echo "  3. Utilisez l'image depuis n'importe quel nœud !"
echo ""
echo "Pour voir les images dans le registry :"
echo "  curl http://databases.local:5000/v2/_catalog"

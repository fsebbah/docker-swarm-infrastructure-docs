#!/bin/bash
# Script pour migrer les images locales vers le registry privé

set -e

REGISTRY="databases.local:5000"

echo "=== Migration des images vers le registry privé ==="
echo ""
echo "Registry : $REGISTRY"
echo ""

# Liste des images à migrer
IMAGES=(
    "celery_worker:latest"
    "celery_flower:latest"
)

for IMAGE in "${IMAGES[@]}"; do
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "📦 Migration de : $IMAGE"
    echo ""

    # Vérifier que l'image existe localement
    if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
        echo "❌ Image $IMAGE non trouvée localement"
        echo "   Construisez-la d'abord avec : docker build -t $IMAGE ."
        continue
    fi

    # Tag avec le nom du registry
    REGISTRY_IMAGE="${REGISTRY}/${IMAGE}"
    echo "1️⃣  Tag : $IMAGE → $REGISTRY_IMAGE"
    docker tag "$IMAGE" "$REGISTRY_IMAGE"

    # Push vers le registry
    echo "2️⃣  Push vers le registry..."
    docker push "$REGISTRY_IMAGE"

    echo "✅ $IMAGE migré avec succès"
    echo ""
done

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "=== Migration terminée ! ==="
echo ""
echo "📋 Images disponibles dans le registry :"
curl -s "http://${REGISTRY}/v2/_catalog" | python3 -m json.tool
echo ""
echo "Pour chaque image, voir les tags :"
echo "  curl http://${REGISTRY}/v2/celery_worker/tags/list"
echo "  curl http://${REGISTRY}/v2/celery_flower/tags/list"

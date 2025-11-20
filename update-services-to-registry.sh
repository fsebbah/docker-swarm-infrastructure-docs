#!/bin/bash
# Script pour mettre à jour les services Swarm afin d'utiliser le registry privé

set -e

REGISTRY="databases.local:5000"

echo "=== Mise à jour des services pour utiliser le registry ==="
echo ""

# Liste des services à mettre à jour
declare -A SERVICES
SERVICES["celery_stack_celery_worker"]="celery_worker:latest"
SERVICES["celery_stack_celery_flower"]="celery_flower:latest"

for SERVICE in "${!SERVICES[@]}"; do
    IMAGE="${SERVICES[$SERVICE]}"
    REGISTRY_IMAGE="${REGISTRY}/${IMAGE}"

    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "🔄 Service : $SERVICE"
    echo "   Image actuelle : $IMAGE"
    echo "   Nouvelle image : $REGISTRY_IMAGE"
    echo ""

    # Vérifier que le service existe
    if ! docker service inspect "$SERVICE" >/dev/null 2>&1; then
        echo "❌ Service $SERVICE non trouvé"
        continue
    fi

    # Afficher l'état actuel
    echo "📊 État actuel :"
    docker service ps "$SERVICE" --format "   {{.Name}}\t{{.Node}}\t{{.CurrentState}}" | head -3

    echo ""
    echo "⚙️  Mise à jour en cours..."

    # Mise à jour du service
    # 1. Changer l'image vers le registry
    # 2. Supprimer la contrainte de placement
    docker service update \
      --image "$REGISTRY_IMAGE" \
      --constraint-rm 'node.hostname == databases' \
      "$SERVICE" \
      >/dev/null 2>&1

    echo "✅ Service $SERVICE mis à jour"
    echo ""
    echo "📊 Nouvel état (dans quelques secondes) :"
    sleep 3
    docker service ps "$SERVICE" --format "   {{.Name}}\t{{.Node}}\t{{.CurrentState}}" | head -3
    echo ""
done

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "=== Mise à jour terminée ! ==="
echo ""
echo "✅ Vos services utilisent maintenant le registry privé"
echo "✅ Les contraintes de placement ont été supprimées"
echo ""
echo "🎯 Avantages :"
echo "  • Les services peuvent maintenant tourner sur N'IMPORTE QUEL nœud"
echo "  • Si databases tombe, Swarm peut reschedule sur host2/host3/host4"
echo "  • Plus de SPOF (Single Point of Failure)"
echo ""
echo "Pour vérifier :"
echo "  docker service ls"
echo "  docker service ps celery_stack_celery_worker"
echo "  docker service ps celery_stack_celery_flower"

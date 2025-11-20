#!/bin/bash

# Script pour mettre à jour TOUS les services pour utiliser le registry privé
# Update all services to use private registry

set -e

REGISTRY="databases.local:5000"

echo "=========================================="
echo "MISE À JOUR DES SERVICES VERS LE REGISTRY"
echo "Registry: $REGISTRY"
echo "=========================================="
echo ""

# Fonction pour mettre à jour un service
update_service() {
    local SERVICE=$1
    local NEW_IMAGE=$2
    local REMOVE_CONSTRAINT=$3

    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "🔄 Service : $SERVICE"
    echo "   Nouvelle image : $NEW_IMAGE"

    if ! docker service inspect "$SERVICE" >/dev/null 2>&1; then
        echo "   ⚠️  Service non trouvé, ignoré"
        echo ""
        return
    fi

    echo "   📊 État actuel :"
    docker service ps "$SERVICE" --format "      {{.Name}}\t{{.Node}}\t{{.CurrentState}}" --filter "desired-state=running" | head -3
    echo ""

    echo "   ⚙️  Mise à jour en cours..."

    if [ "$REMOVE_CONSTRAINT" = "yes" ]; then
        echo "   → Suppression de la contrainte de placement"
        docker service update \
          --image "$NEW_IMAGE" \
          --constraint-rm 'node.hostname == databases' \
          "$SERVICE" \
          >/dev/null 2>&1
    else
        echo "   → Conservation de la contrainte de placement"
        docker service update \
          --image "$NEW_IMAGE" \
          "$SERVICE" \
          >/dev/null 2>&1
    fi

    echo "   ✅ Service $SERVICE mis à jour"
    echo ""

    sleep 3
    echo "   📊 Nouvel état :"
    docker service ps "$SERVICE" --format "      {{.Name}}\t{{.Node}}\t{{.CurrentState}}" --filter "desired-state=running" | head -3
    echo ""
}

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "1️⃣  SERVICES CELERY (stateless - suppression contraintes)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

update_service "celery_stack_celery_worker" "${REGISTRY}/celery_worker:latest" "yes"
update_service "celery_stack_celery_flower" "${REGISTRY}/celery_flower:latest" "yes"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "2️⃣  SERVICES POSTGRESQL (stateful - conservation contraintes)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

update_service "chat_studio_postgres_chat_studio" "${REGISTRY}/postgres:pg17" "no"
update_service "db3_postgres_db3" "${REGISTRY}/postgres:pg17" "no"
update_service "azychat_postgres" "${REGISTRY}/postgres:pg17" "no"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "3️⃣  SERVICES REDIS (stateful - conservation contraintes)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

update_service "azychat_redis" "${REGISTRY}/redis:alpine" "no"

echo "=========================================="
echo "✅ MISE À JOUR TERMINÉE"
echo "=========================================="
echo ""

echo "📊 État final de tous les services :"
docker service ls --format "table {{.Name}}\t{{.Mode}}\t{{.Replicas}}\t{{.Image}}"
echo ""

echo "🎯 Résumé des changements :"
echo "  ✅ Images Celery : Proviennent du registry + peuvent tourner sur n'importe quel nœud"
echo "  ✅ Images PostgreSQL : Proviennent du registry (données restent locales)"
echo "  ✅ Images Redis : Proviennent du registry (données restent locales)"
echo ""
echo "📁 Registry NFS : /mnt/nfs-storage/registry/"
echo "💾 Backups : /mnt/nfs-storage/hot-backups/ (toutes les 3h)"
echo ""

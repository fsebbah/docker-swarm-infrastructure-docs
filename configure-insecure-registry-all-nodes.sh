#!/bin/bash

# Configuration du registre non sécurisé sur tous les nœuds
# Configure insecure-registries on all cluster nodes

NODES=("host2.local" "host3.local" "host4.local")
REGISTRY="databases.local:5000"

echo "=========================================="
echo "Configuration du registre non sécurisé"
echo "Registry: $REGISTRY"
echo "=========================================="
echo ""

for NODE in "${NODES[@]}"; do
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "📡 Configuration de: $NODE"
    echo ""

    # Créer le fichier daemon.json temporaire
    cat > /tmp/daemon.json << 'EOF'
{
  "data-root": "/data/docker",
  "insecure-registries": ["databases.local:5000"]
}
EOF

    # Copier et appliquer sur le nœud distant
    echo "  → Copie de la configuration..."
    scp /tmp/daemon.json fsebb@${NODE}:/tmp/daemon.json

    if [ $? -eq 0 ]; then
        echo "  → Application de la configuration..."
        ssh fsebb@${NODE} "sudo cp /tmp/daemon.json /etc/docker/daemon.json && sudo systemctl restart docker"

        if [ $? -eq 0 ]; then
            echo "  ✅ $NODE configuré avec succès"

            # Vérification
            echo "  → Vérification..."
            ssh fsebb@${NODE} "docker info | grep -A 5 'Insecure Registries'" 2>/dev/null
        else
            echo "  ❌ Échec de la configuration de $NODE"
        fi
    else
        echo "  ❌ Échec de la copie vers $NODE"
    fi

    echo ""
done

echo "=========================================="
echo "Configuration terminée"
echo "=========================================="
echo ""
echo "Vérification de l'accès au registre depuis chaque nœud:"
echo ""

for NODE in "${NODES[@]}"; do
    echo "  → Test depuis $NODE..."
    ssh fsebb@${NODE} "timeout 5 curl -s http://databases.local:5000/v2/_catalog" 2>/dev/null
    if [ $? -eq 0 ]; then
        echo "    ✅ $NODE peut accéder au registre"
    else
        echo "    ⚠️  $NODE ne peut pas accéder au registre"
    fi
done

echo ""
echo "Configuration terminée!"

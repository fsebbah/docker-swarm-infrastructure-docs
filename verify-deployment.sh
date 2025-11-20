#!/bin/bash
# Script pour vérifier le déploiement du service de redémarrage Swarm sur tous les nœuds

set -e

# Couleurs pour l'affichage
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_check() {
    echo -e "${BLUE}[CHECK]${NC} $1"
}

# Vérifier qu'on est sur un nœud manager
if ! docker info 2>/dev/null | grep -q "Swarm: active"; then
    log_error "Ce script doit être exécuté depuis un nœud manager Docker Swarm"
    exit 1
fi

# Récupérer la liste des nœuds managers
log_info "Récupération de la liste des nœuds managers..."
MANAGERS=$(docker node ls --filter "role=manager" --format "{{.Hostname}}")

if [ -z "$MANAGERS" ]; then
    log_error "Aucun nœud manager trouvé"
    exit 1
fi

echo ""
log_info "=========================================="
log_info "Vérification du déploiement"
log_info "=========================================="
echo ""

# Compteurs
TOTAL=0
SUCCESS=0
PARTIAL=0
FAILED=0

# Pour chaque nœud manager
echo "$MANAGERS" | while read -r NODE; do
    TOTAL=$((TOTAL + 1))
    log_info "Nœud: $NODE"
    echo "  ----------------------------------------"

    NODE_SUCCESS=true

    # Fonction pour vérifier sur le nœud
    check_node() {
        local cmd=$1

        # Essayer SSH d'abord
        if ssh -o ConnectTimeout=5 -o BatchMode=yes "$NODE" "$cmd" 2>/dev/null; then
            return 0
        # Si SSH échoue et que c'est le nœud local, exécuter localement
        elif [ "$(hostname)" = "$NODE" ]; then
            eval "$cmd" 2>/dev/null
            return $?
        else
            return 1
        fi
    }

    # Vérifier le script
    log_check "Script de redémarrage..."
    if check_node "test -f /usr/local/bin/restart-swarm-services.sh && test -x /usr/local/bin/restart-swarm-services.sh"; then
        echo -e "    ${GREEN}✓${NC} Script présent et exécutable"
    else
        echo -e "    ${RED}✗${NC} Script manquant ou non exécutable"
        NODE_SUCCESS=false
    fi

    # Vérifier le service systemd
    log_check "Service systemd..."
    if check_node "test -f /etc/systemd/system/restart-swarm-services.service"; then
        echo -e "    ${GREEN}✓${NC} Service systemd présent"

        # Vérifier s'il est activé
        if check_node "systemctl is-enabled restart-swarm-services.service 2>/dev/null | grep -q enabled"; then
            echo -e "    ${GREEN}✓${NC} Service activé"
        else
            echo -e "    ${YELLOW}!${NC} Service présent mais non activé"
            NODE_SUCCESS=false
        fi
    else
        echo -e "    ${RED}✗${NC} Service systemd manquant"
        NODE_SUCCESS=false
    fi

    # Vérifier le fichier de log
    log_check "Fichier de log..."
    if check_node "test -f /var/log/restart-swarm-services.log"; then
        LOG_SIZE=$(check_node "stat -f%z /var/log/restart-swarm-services.log 2>/dev/null || stat -c%s /var/log/restart-swarm-services.log 2>/dev/null")
        echo -e "    ${GREEN}✓${NC} Log présent (${LOG_SIZE} bytes)"
    else
        echo -e "    ${YELLOW}!${NC} Log pas encore créé (normal si pas encore exécuté)"
    fi

    # Résumé pour ce nœud
    echo ""
    if [ "$NODE_SUCCESS" = true ]; then
        echo -e "  ${GREEN}✓ Nœud $NODE: Installation complète${NC}"
        SUCCESS=$((SUCCESS + 1))
    else
        echo -e "  ${RED}✗ Nœud $NODE: Installation incomplète${NC}"
        FAILED=$((FAILED + 1))
    fi
    echo ""
done

# Résumé global (hors de la boucle)
TOTAL=$(echo "$MANAGERS" | wc -l)

log_info "=========================================="
log_info "Résumé"
log_info "=========================================="
echo "Total de nœuds managers: $TOTAL"
echo -e "${GREEN}Nœuds OK: $SUCCESS${NC}"
echo -e "${RED}Nœuds en échec: $FAILED${NC}"
echo ""

if [ $FAILED -eq 0 ]; then
    log_info "✓ Tous les nœuds sont correctement configurés"
    exit 0
else
    log_warn "Certains nœuds nécessitent une attention"
    exit 1
fi

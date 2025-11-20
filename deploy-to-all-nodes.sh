#!/bin/bash
# Script pour déployer le service de redémarrage Swarm sur tous les nœuds

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Couleurs pour l'affichage
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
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

log_info "Nœuds managers trouvés:"
echo "$MANAGERS" | while read -r node; do
    echo "  - $node"
done
echo ""

# Pour chaque nœud manager
echo "$MANAGERS" | while read -r NODE; do
    log_info "=========================================="
    log_info "Déploiement sur le nœud: $NODE"
    log_info "=========================================="

    # Tester la connexion SSH
    if ! ssh -o ConnectTimeout=5 -o BatchMode=yes "$NODE" "echo test" >/dev/null 2>&1; then
        log_warn "Impossible de se connecter en SSH à $NODE (peut-être le nœud local?)"

        # Si c'est le nœud local, installer directement
        if [ "$(hostname)" = "$NODE" ]; then
            log_info "Installation locale sur $NODE..."

            # Copier le script
            sudo cp "$SCRIPT_DIR/restart-swarm-services.sh" /usr/local/bin/
            sudo chmod +x /usr/local/bin/restart-swarm-services.sh
            log_info "✓ Script copié"

            # Copier le service systemd
            sudo cp "$SCRIPT_DIR/restart-swarm-services.service" /etc/systemd/system/
            sudo systemctl daemon-reload
            sudo systemctl enable restart-swarm-services.service
            log_info "✓ Service systemd installé et activé"

            log_info "✓ Installation locale terminée"
        else
            log_error "✗ Impossible d'installer sur $NODE - connexion SSH refusée"
        fi
        continue
    fi

    # Déploiement via SSH
    log_info "Copie du script de redémarrage..."
    scp "$SCRIPT_DIR/restart-swarm-services.sh" "$NODE:/tmp/" >/dev/null 2>&1
    ssh "$NODE" "sudo cp /tmp/restart-swarm-services.sh /usr/local/bin/ && sudo chmod +x /usr/local/bin/restart-swarm-services.sh"
    log_info "✓ Script copié"

    log_info "Copie du service systemd..."
    scp "$SCRIPT_DIR/restart-swarm-services.service" "$NODE:/tmp/" >/dev/null 2>&1
    ssh "$NODE" "sudo cp /tmp/restart-swarm-services.service /etc/systemd/system/"
    log_info "✓ Service systemd copié"

    log_info "Activation du service..."
    ssh "$NODE" "sudo systemctl daemon-reload && sudo systemctl enable restart-swarm-services.service"
    log_info "✓ Service activé"

    log_info "Nettoyage..."
    ssh "$NODE" "rm /tmp/restart-swarm-services.sh /tmp/restart-swarm-services.service"

    log_info "✓ Déploiement terminé sur $NODE"
    echo ""
done

log_info "=========================================="
log_info "Déploiement terminé sur tous les nœuds"
log_info "=========================================="
echo ""
log_info "Pour vérifier l'installation sur chaque nœud:"
echo "  ./verify-deployment.sh"
echo ""
log_info "Le service se lancera automatiquement au prochain reboot"
log_info "Pour tester manuellement sur un nœud:"
echo "  ssh <node> 'sudo /usr/local/bin/restart-swarm-services.sh'"

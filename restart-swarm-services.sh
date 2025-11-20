#!/bin/bash
# Script pour redémarrer les services Docker Swarm après un reboot
# Ce script attend que le Swarm soit actif et stable avant de redémarrer les services

LOG_FILE="/var/log/restart-swarm-services.log"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log "=== Démarrage du script de redémarrage des services Swarm ==="

# Attendre que Docker soit complètement démarré
log "Attente du démarrage de Docker..."
for i in {1..30}; do
    if docker info >/dev/null 2>&1; then
        log "Docker est actif"
        break
    fi
    if [ $i -eq 30 ]; then
        log "ERREUR: Docker n'a pas démarré après 30 secondes"
        exit 1
    fi
    sleep 1
done

# Attendre que le Swarm soit actif
log "Attente de l'activation du Swarm..."
for i in {1..60}; do
    if docker info 2>/dev/null | grep -q "Swarm: active"; then
        log "Swarm est actif"
        break
    fi
    if [ $i -eq 60 ]; then
        log "ERREUR: Swarm n'est pas devenu actif après 60 secondes"
        exit 1
    fi
    sleep 1
done

# Attendre que le node soit connecté au cluster
log "Attente de la connexion au cluster..."
for i in {1..60}; do
    NODE_STATUS=$(docker node ls 2>/dev/null | grep -c "Ready")
    if [ "$NODE_STATUS" -ge 1 ]; then
        log "Node connecté au cluster ($NODE_STATUS nodes Ready)"
        break
    fi
    if [ $i -eq 60 ]; then
        log "AVERTISSEMENT: Cluster non stable après 60 secondes, continuation quand même..."
        break
    fi
    sleep 2
done

# Attendre un délai supplémentaire pour la stabilisation du cluster
log "Attente de la stabilisation du cluster (30 secondes)..."
sleep 30

# Redémarrer les services qui ont échoué
log "Redémarrage des services..."

SERVICES=(
    "celery_stack_celery_flower"
    "celery_stack_celery_worker"
    "chat_studio_postgres_chat_studio"
)

for SERVICE in "${SERVICES[@]}"; do
    log "Vérification du service $SERVICE..."

    # Vérifier si le service existe
    if docker service ls --format '{{.Name}}' | grep -q "^${SERVICE}$"; then
        # Vérifier le nombre de réplicas actifs
        REPLICAS=$(docker service ls --format '{{.Name}} {{.Replicas}}' | grep "^${SERVICE}" | awk '{print $2}')
        log "  État actuel: $REPLICAS"

        # Si des réplicas sont à 0, forcer la mise à jour du service
        if echo "$REPLICAS" | grep -q "^0/"; then
            log "  Redémarrage forcé de $SERVICE..."
            docker service update --force "$SERVICE" >> "$LOG_FILE" 2>&1
            if [ $? -eq 0 ]; then
                log "  ✓ $SERVICE redémarré avec succès"
            else
                log "  ✗ Échec du redémarrage de $SERVICE"
            fi
        else
            log "  ✓ $SERVICE est déjà actif"
        fi
    else
        log "  ✗ Service $SERVICE n'existe pas"
    fi
done

log "=== Script terminé ==="
log ""

# Afficher l'état final des services
docker service ls | grep -E "(celery_stack|chat_studio)" >> "$LOG_FILE" 2>&1

exit 0

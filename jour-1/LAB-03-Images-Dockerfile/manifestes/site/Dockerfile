# Image de base : nginx sur Alpine (légère)
FROM nginx:1.27-alpine

# Métadonnées (facultatives mais utiles)
LABEL maintainer="stagiaire@formation.local"
LABEL description="Mon premier site"

# On remplace la page par défaut par la nôtre
COPY index.html /usr/share/nginx/html/index.html

# Documentation : le conteneur écoute sur le port 80
EXPOSE 80

# ---- Image du frontend TaskFlow ----
FROM nginx:1.27-alpine

# On remplace la configuration par défaut de Nginx
COPY nginx.conf /etc/nginx/conf.d/default.conf

# On dépose la page web
COPY index.html /usr/share/nginx/html/index.html

EXPOSE 80

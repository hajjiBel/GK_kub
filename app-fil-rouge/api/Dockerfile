# ---- Image de l'API TaskFlow ----
# 1) On part d'une image Python officielle, légère
FROM python:3.12-slim

# 2) Dossier de travail dans le conteneur
WORKDIR /app

# 3) On copie d'abord les dépendances (meilleure utilisation du cache des couches)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 4) Puis le code (change souvent -> couche placée en dernier)
COPY app.py .

# 5) On ne tourne pas en root (bonne pratique de sécurité)
RUN useradd --create-home appuser
USER appuser

# 6) Documentation du port + version par défaut
EXPOSE 5000
ENV APP_VERSION=v1

# 7) Lancement avec un serveur de production (1 processus, 4 threads)
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "app:app"]

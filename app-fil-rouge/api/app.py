"""
TaskFlow API — application fil rouge de la formation Kubernetes.

Une petite API de liste de tâches :
  - PostgreSQL stocke les tâches (donnée "stateful")
  - Redis compte les visites (cache)
  - chaque réponse indique le nom du conteneur/pod et la version,
    ce qui permet de "voir" le load-balancing et les mises à jour.

Variables d'environnement :
  APP_VERSION   (défaut "v1")
  DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD
  REDIS_HOST, REDIS_PORT
"""
import os
import socket
import time

from flask import Flask, jsonify, request
from prometheus_client import Counter, generate_latest, CONTENT_TYPE_LATEST
import psycopg2
import redis

app = Flask(__name__)

VERSION = os.getenv("APP_VERSION", "v1")
HOSTNAME = socket.gethostname()
START_TIME = time.time()

DB_CONFIG = {
    "host": os.getenv("DB_HOST", "db"),
    "port": int(os.getenv("DB_PORT", "5432")),
    "dbname": os.getenv("DB_NAME", "taskflow"),
    "user": os.getenv("DB_USER", "taskflow"),
    "password": os.getenv("DB_PASSWORD", "taskflow"),
    "connect_timeout": 2,
}
cache = redis.Redis(
    host=os.getenv("REDIS_HOST", "cache"),
    port=int(os.getenv("REDIS_PORT", "6379")),
    socket_connect_timeout=2,
)

# Métrique Prometheus : nombre de requêtes par route
REQUESTS = Counter("taskflow_requests_total", "Nombre de requêtes HTTP", ["endpoint"])


def db():
    return psycopg2.connect(**DB_CONFIG)


def init_db():
    """Crée la table si elle n'existe pas encore."""
    with db() as conn, conn.cursor() as cur:
        cur.execute(
            "CREATE TABLE IF NOT EXISTS tasks ("
            " id SERIAL PRIMARY KEY,"
            " title TEXT NOT NULL,"
            " created_at TIMESTAMP DEFAULT NOW())"
        )


@app.get("/api/info")
def info():
    """Qui répond ? Quelle version ? (utile pour le scaling et les déploiements)"""
    REQUESTS.labels("info").inc()
    try:
        visits = cache.incr("visits")
    except redis.RedisError:
        visits = None
    return jsonify(
        app="taskflow-api",
        version=VERSION,
        hostname=HOSTNAME,
        visits=visits,
        uptime_s=int(time.time() - START_TIME),
    )


@app.get("/api/health")
def health():
    """Liveness : le processus répond-il ?"""
    return jsonify(status="ok")


@app.get("/api/ready")
def ready():
    """Readiness : les dépendances (PostgreSQL, Redis) sont-elles joignables ?"""
    try:
        init_db()
        cache.ping()
        return jsonify(status="ready")
    except Exception as exc:  # noqa: BLE001 — on veut renvoyer l'erreur au client
        return jsonify(status="not-ready", error=str(exc)), 503


@app.get("/api/tasks")
def list_tasks():
    REQUESTS.labels("tasks").inc()
    init_db()
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT id, title, created_at FROM tasks ORDER BY id")
        rows = cur.fetchall()
    return jsonify(
        served_by=HOSTNAME,
        tasks=[{"id": r[0], "title": r[1], "created_at": r[2].isoformat()} for r in rows],
    )


@app.post("/api/tasks")
def add_task():
    REQUESTS.labels("add_task").inc()
    title = (request.get_json(silent=True) or {}).get("title", "").strip()
    if not title:
        return jsonify(error="Le champ 'title' est obligatoire"), 400
    init_db()
    with db() as conn, conn.cursor() as cur:
        cur.execute("INSERT INTO tasks (title) VALUES (%s) RETURNING id", (title,))
        new_id = cur.fetchone()[0]
    return jsonify(id=new_id, title=title), 201


@app.delete("/api/tasks/<int:task_id>")
def delete_task(task_id):
    REQUESTS.labels("delete_task").inc()
    with db() as conn, conn.cursor() as cur:
        cur.execute("DELETE FROM tasks WHERE id = %s", (task_id,))
    return "", 204


@app.get("/api/stress")
def stress():
    """Consomme du CPU pendant ~0,5 s (sert à déclencher l'autoscaling HPA)."""
    end = time.time() + 0.5
    n = 0
    while time.time() < end:
        n += 1
    return jsonify(loops=n, hostname=HOSTNAME)


@app.get("/metrics")
def metrics():
    return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)

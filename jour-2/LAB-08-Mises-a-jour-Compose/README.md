# LAB-08 — Mettre à jour une application : versions, couches et stratégies de déploiement

> **Jour 2 · ⏱ 35 min (+ 20 min ⭐ bonus) · Niveau ★★☆**

## 🎯 Objectifs

- Publier une **version v2** de l'API et observer l'impact sur les **couches** de l'image.
- **Mesurer l'interruption de service** provoquée par une mise à jour « Recreate ».
- Revenir en arrière (**rollback**) en quelques secondes grâce aux versions.
- Comprendre les stratégies **Rolling update**, **Blue-Green** et **Canary** (mise en pratique ⭐ bonus, puis dans Kubernetes au LAB-16).

---

## 🧠 Le concept en 2 minutes

Mettre à jour = remplacer les conteneurs de la version N par ceux de la version N+1. **Comment** on fait ce remplacement
détermine s'il y a une coupure, et à quel point on prend des risques.

```mermaid
flowchart TB
    subgraph R["1️⃣ Recreate"]
        r1["v1 v1 v1"] --> r2["⛔ rien"] --> r3["v2 v2 v2"]
    end
    subgraph RU["2️⃣ Rolling update"]
        u1["v1 v1 v1"] --> u2["v2 v1 v1"] --> u3["v2 v2 v1"] --> u4["v2 v2 v2"]
    end
    subgraph BG["3️⃣ Blue-Green"]
        b1["🔵 v1 (actif) + 🟢 v2 (prêt)"] --> b2["bascule du routeur"] --> b3["🟢 v2 (actif)"]
    end
    subgraph CA["4️⃣ Canary"]
        c1["v1 100 %"] --> c2["v1 90 % / v2 10 %"] --> c3["v1 50 % / v2 50 %"] --> c4["v2 100 %"]
    end
```

| Stratégie | Coupure | Ressources en plus | Retour arrière | Risque |
|---|---|---|---|---|
| **Recreate** | ❌ oui | aucune | lent (redéploiement) | tous les utilisateurs touchés |
| **Rolling update** | ✅ non | +1 instance environ | moyen | v1 et v2 cohabitent pendant la transition |
| **Blue-Green** | ✅ non | **×2** (deux environnements) | **instantané** (re-bascule) | faible |
| **Canary** | ✅ non | faible | rapide | **minimal** : seuls quelques % d'utilisateurs testent v2 |

> 🍽️ **Analogie** : changer la carte d'un restaurant.
> *Recreate* : on ferme le restaurant le temps de changer. *Rolling* : on change les tables une par une.
> *Blue-Green* : on prépare une deuxième salle et on y envoie tous les clients d'un coup. *Canary* : on fait goûter le nouveau plat à une table sur dix.

> [!NOTE]
> Docker Compose ne sait faire nativement que du **Recreate**. Kubernetes fait du **Rolling update** par défaut
> et permet Blue-Green et Canary avec des labels. Voilà une raison de plus de passer à un orchestrateur.

---

## 01 · Préparer la version v2 — ⏱ 8 min

On repart de la stack du LAB-07.

**🖥️ Terminal**

```bash
cd ~/labs/lab07
docker compose up -d
docker compose ps
```

Ajoutons une nouveauté visible dans le code de l'API :

```bash
sed -i 's/app="taskflow-api",/app="taskflow-api", message="Nouveauté de la v2 !",/' api/app.py
grep -n "Nouveauté" api/app.py
```

**✅ Résultat attendu** : une ligne `app="taskflow-api", message="Nouveauté de la v2 !",`

Construisez l'image v2 **sans encore la déployer** :

```bash
sed -i 's/^APP_VERSION=.*/APP_VERSION=v2/' .env
docker compose build api
docker images taskflow-api
```

**✅ Résultat attendu** : deux images, `v1` et `v2`, avec des **IMAGE ID différents**.

### Que contient vraiment la v2 ?

```bash
docker history taskflow-api:v1 --format "{{.ID}}  {{.Size}}\t{{.CreatedBy}}" | head -6
docker history taskflow-api:v2 --format "{{.ID}}  {{.Size}}\t{{.CreatedBy}}" | head -6
```

**✅ Résultat attendu** : seules les couches **à partir de `COPY app.py`** diffèrent. Les couches lourdes
(Python, `pip install` ≈ 150 Mo) sont **partagées** : la v2 ne coûte que quelques Ko de plus sur le disque et sur le réseau.

> [!TIP]
> C'est tout l'intérêt du **layering** : un bon ordre des instructions du Dockerfile rend les mises à jour
> rapides à construire, à pousser et à télécharger sur les serveurs.

---

## 02 · Mise à jour « Recreate » et mesure de la coupure — ⏱ 10 min

Ouvrez **un second terminal** et lancez une sonde qui interroge l'application 5 fois par seconde :

**🖥️ Terminal 2 — la sonde**

```bash
while true; do
  printf "%s " "$(curl -s -o /dev/null -w '%{http_code}' localhost:8080/api/info)"
  sleep 0.2
done
```

**✅ Résultat attendu** : une suite de `200 200 200 …`

**🖥️ Terminal 1 — le déploiement**

```bash
docker compose up -d api
```

Observez le terminal 2 pendant le redéploiement.

**✅ Résultat attendu** : une série de **`502`** (Nginx n'a plus d'API derrière lui) pendant quelques secondes, puis à nouveau `200`.

```text
200 200 200 200 502 502 502 502 502 502 502 502 200 200 200
                └──────── coupure de service ────────┘
```

```bash
curl -s localhost:8080/api/info ; echo
```

**✅ Résultat attendu** : `"version":"v2"` et `"message":"Nouveauté de la v2 !"`

> [!IMPORTANT]
> **🏁 Checkpoint** — Comptez les `502` : combien de temps a duré la coupure (1 code = 0,2 s) ?
> Pour un site de e-commerce, est-ce acceptable ?

---

## 03 · Rollback : revenir à la v1 — ⏱ 5 min

Une anomalie est signalée en v2 ! Retour à la version précédente, **sans rien reconstruire** :

**🖥️ Terminal 1**

```bash
sed -i 's/^APP_VERSION=.*/APP_VERSION=v1/' .env
docker compose up -d api
curl -s localhost:8080/api/info ; echo
```

**✅ Résultat attendu** : `"version":"v1"` en quelques secondes, sans le champ `message`.

> [!WARNING]
> Ce rollback n'est possible **que parce que l'image `taskflow-api:v1` existe encore**. Si l'on avait tout tagué `latest`,
> la v1 aurait été écrasée. Conservez toujours les versions précédentes dans votre registry.

> [!NOTE]
> Le rollback ne concerne que le **code**. Si la v2 avait modifié le **schéma de la base** (nouvelle colonne…), revenir
> en v1 pourrait casser. Les migrations de données doivent rester compatibles avec la version précédente.

Arrêtez la sonde (`Ctrl+C` dans le terminal 2).

---

## 04 · Versionner proprement : la règle du jeu — ⏱ 5 min

| Bonne pratique | Pourquoi |
|---|---|
| Un tag **immuable** par version (`1.4.2`, `v2`, hash Git `a3f9c1e`) | savoir exactement ce qui tourne |
| Ne **jamais** réécrire un tag existant | un rollback doit redonner *exactement* l'ancienne version |
| Le tag est piloté par **une variable** (`.env`, pipeline CI) | la même description sert pour tous les environnements |
| Les versions des **dépendances** sont figées (`requirements.txt`, `FROM python:3.12-slim`) | un build d'aujourd'hui = un build de demain |

> [!IMPORTANT]
> **🏁 Checkpoint** — Dans ce lab, quelles sont les **trois** choses qui ont permis un rollback en quelques secondes ?

---

## ⭐ 05 · Bonus — Blue-Green avec un routeur Nginx — ⏱ 20 min

On fait tourner **les deux versions en même temps** ; un routeur Nginx envoie le trafic vers l'une ou l'autre.
La bascule est un simple changement de configuration du routeur.

```mermaid
flowchart LR
    U([sonde curl]) -->|":8090"| R[router<br/>Nginx]
    R ==>|"actif"| B["🔵 api-blue<br/>v1"]
    R -.->|"en attente"| G["🟢 api-green<br/>v2"]
    B & G --> D[(db)] & C[(cache)]
```

**🖥️ Terminal 1**

```bash
cd ~/labs/lab07 && docker compose down
mkdir -p ~/labs/lab08/router && cd ~/labs/lab08
```

**📄 Fichier : `router/default.conf`**

```nginx
upstream actif {
    server api-blue:5000;      # ← la couleur active
}
server {
    listen 80;
    location / {
        proxy_pass http://actif;
    }
}
```

**📄 Fichier : `compose.yaml`**

```yaml
name: bluegreen

x-api-env: &api-env            # bloc réutilisable (ancre YAML)
  DB_HOST: db
  DB_NAME: taskflow
  DB_USER: taskflow
  DB_PASSWORD: taskflow
  REDIS_HOST: cache

services:
  router:
    image: nginx:1.27-alpine
    ports:
      - "8090:80"
    volumes:
      - ./router:/etc/nginx/conf.d:ro     # on monte le DOSSIER (voir l'encadré Attention)
    depends_on: [api-blue, api-green]

  api-blue:
    image: taskflow-api:v1
    environment:
      <<: *api-env
      APP_VERSION: v1-blue

  api-green:
    image: taskflow-api:v2
    environment:
      <<: *api-env
      APP_VERSION: v2-green

  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: taskflow
      POSTGRES_USER: taskflow
      POSTGRES_PASSWORD: taskflow

  cache:
    image: redis:7-alpine
```

**🖥️ Terminal 1**

```bash
docker compose up -d
sleep 8
curl -s localhost:8090/api/info ; echo
```

**✅ Résultat attendu** : `"version":"v1-blue"`

Relancez la sonde dans le **terminal 2**, sur le port 8090, en affichant la version :

```bash
while true; do
  printf "%s " "$(curl -s localhost:8090/api/info | grep -o 'v[12]-[a-z]*')"
  sleep 0.3
done
```

**Bascule vers green** (terminal 1) :

```bash
sed -i 's/api-blue:5000/api-green:5000/' router/default.conf
docker compose exec router nginx -s reload
```

**✅ Résultat attendu** dans la sonde : `v1-blue v1-blue v1-blue v2-green v2-green …` — **aucune erreur**, bascule instantanée.

**Retour arrière** tout aussi instantané :

```bash
sed -i 's/api-green:5000/api-blue:5000/' router/default.conf
docker compose exec router nginx -s reload
```

> [!WARNING]
> On monte le **dossier** `router/` et non le **fichier** `default.conf` : `sed -i` remplace le fichier par un nouveau.
> Avec un montage de fichier unique, le conteneur continuerait à voir l'ancien fichier.

### Variante Canary (2 minutes)

Envoyez 1 requête sur 5 vers la v2 grâce aux **poids** Nginx :

```bash
cat > router/default.conf <<'EOF'
upstream actif {
    server api-blue:5000  weight=4;
    server api-green:5000 weight=1;
}
server { listen 80; location / { proxy_pass http://actif; } }
EOF
docker compose exec router nginx -s reload
```

**✅ Résultat attendu** dans la sonde : environ une `v2-green` toutes les cinq réponses.

```bash
# Ctrl+C dans le terminal 2, puis :
docker compose down
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Construisez une version `v3` (modifiez le message), déployez-la puis faites un rollback vers `v2`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Poussez `taskflow-api:v2` dans le registry local du LAB-03 et vérifiez la liste des tags.
Combien de couches sont réellement envoyées ?

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Une mise à jour = changer le **tag** de l'image utilisée ; grâce aux **couches**, seule la partie modifiée est reconstruite.
- **Recreate** (Compose) provoque une **coupure** ; **Rolling**, **Blue-Green** et **Canary** l'évitent.
- Un **rollback** rapide exige des **tags immuables** et la conservation des anciennes versions.
- Blue-Green = deux versions + bascule du routeur ; Canary = un petit pourcentage de trafic vers la nouvelle version.
- Kubernetes automatise tout cela (LAB-16).

<h1 align="center">LAB 16 — Stratégies de déploiement : Rolling Update, rollback, Recreate, Blue-Green et Canary</h1>

<p align="center"><em>Livrer la v2 de TaskFlow sans qu'aucun utilisateur ne voie d'erreur, et revenir en arrière en une commande.</em></p>

<p align="center"><b>Jour 3</b> · ⏱ 35 min (+ lecture ⭐ bonus) · Niveau ★★★</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- réaliser une **mise à jour progressive** (Rolling Update) **sans coupure** et régler `maxSurge` / `maxUnavailable` ;
- suivre et **annuler** un déploiement (`rollout status`, `history`, `undo`), y compris un déploiement **raté** ;
- comparer avec la stratégie **Recreate** ;
- construire un **Blue-Green** et un **Canary** avec des labels et des Services.

---

## 1. Mise en situation

Au LAB 08, la mise à jour avec Compose provoquait une série d'erreurs `502`. Le responsable produit exige désormais :
**aucune erreur visible** pendant une mise à jour, un **retour arrière immédiat** en cas de problème, et la possibilité
de **tester** la v2 sur une petite partie des utilisateurs.

| Exigence | Mécanisme Kubernetes |
|---|---|
| Zéro coupure | RollingUpdate + readiness probe |
| Retour arrière immédiat | `kubectl rollout undo` (ancien ReplicaSet conservé) |
| Basculer d'un coup après validation | Blue-Green : sélecteur du Service |
| Tester sur quelques utilisateurs | Canary : proportion de Pods |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube ; images `taskflow-api:v1` et `v2` chargées dans les nœuds (LAB 14) ; Service `api-demo` du LAB 14.
Travaillez dans `~/labs/lab16` avec **deux terminaux**.

---

## 2. Notions théoriques

### 2.1 Le Rolling Update

Lors d'une mise à jour, le Deployment crée un **nouveau ReplicaSet** et transfère progressivement les Pods de l'ancien
vers le nouveau. Il ne retire un ancien Pod que lorsqu'un nouveau est **prêt** (readiness probe) : le service n'est
jamais interrompu.

![Déroulement d'un Rolling Update](img/lab16-rolling.svg)

| Paramètre | Signification | Valeur ici |
|---|---|---|
| `maxSurge` | Pods **en plus** du nombre voulu pendant la mise à jour | `1` → jusqu'à 5 Pods |
| `maxUnavailable` | Pods **en moins** tolérés pendant la mise à jour | `0` → jamais moins de 4 Pods prêts |
| `minReadySeconds` | durée pendant laquelle un nouveau Pod doit rester prêt avant d'être compté | `5` s (pour observer) |
| `revisionHistoryLimit` | anciens ReplicaSets conservés pour le rollback | `10` par défaut |
| `progressDeadlineSeconds` | délai après lequel un rollout bloqué est marqué en échec | `600` s par défaut |

### 2.2 Blue-Green et Canary avec Kubernetes

Ces deux stratégies ne sont pas des options du Deployment : on les construit avec **deux Deployments** et un **Service**,
en jouant sur les **labels**.

![Blue-Green et Canary](img/lab16-bluegreen-canary.svg)

| Stratégie | Construction | Basculer / ajuster | Revenir en arrière |
|---|---|---|---|
| Blue-Green | le Service sélectionne `version: blue` **ou** `version: green` | modifier le sélecteur du Service | remettre l'ancien sélecteur |
| Canary | les deux Deployments partagent le label sélectionné | modifier le nombre de Pods de chaque version | réduire le canary à 0 |

---

## 3. Énoncé

1. Déployez l'API en 4 replicas avec une stratégie RollingUpdate, et lancez une sonde.
2. Mettez à jour vers la v2 en observant la sonde.
3. Revenez en arrière, puis vers une révision précise.
4. Déployez une version inexistante et constatez que la production n'est pas affectée.
5. Comparez avec la stratégie Recreate.
6. Construisez un Blue-Green et basculez.
7. Construisez un Canary et faites varier la proportion de trafic.
8. (Lecture) Automatisez avec un pipeline CI/CD.

---

## 4. Réalisation pas à pas

### Étape 1 — Préparer : 4 replicas et une sonde

Le Deployment `api-demo` du LAB 14 est réappliqué avec 4 replicas, une stratégie **RollingUpdate** explicite et une
annotation `kubernetes.io/change-cause` qui documente chaque version dans l'historique. Une **sonde** interroge le
Service deux fois par seconde : une ligne `❌ ERREUR` signalerait une requête perdue.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`deployment-api-rolling.yaml`](manifestes/deployment-api-rolling.yaml)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-demo
  labels:
    app: api-demo
  annotations:
    kubernetes.io/change-cause: "v1 : version initiale"   # affiché par rollout history
spec:
  replicas: 4
  minReadySeconds: 5               # un nouveau Pod doit rester prêt 5 s
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1                  # au plus 1 Pod en plus
      maxUnavailable: 0            # jamais moins de 4 Pods prêts
  selector:
    matchLabels:
      app: api-demo
  template:
    metadata:
      labels:
        app: api-demo
    spec:
      containers:
        - name: api
          image: taskflow-api:v1
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: 5000
          env:
            - name: APP_VERSION
              value: "v1"
          resources:
            requests: { cpu: 100m, memory: 64Mi }
            limits: { cpu: 500m, memory: 256Mi }
          readinessProbe:          # condition pour recevoir du trafic
            httpGet: { path: /api/health, port: 5000 }
            periodSeconds: 2
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab16 && cd ~/labs/lab16
cp ~/k8s-debutant/jour-3/LAB-16-Strategies-deploiement/manifestes/*.yaml .
kubectl apply -f deployment-api-rolling.yaml
kubectl rollout status deployment api-demo

# Terminal 2 : la sonde (laisser tourner tout le lab)
kubectl run sonde --image=busybox:1.36 -- sh -c \
  'while true; do wget -qO- -T 2 http://api-demo:5000/api/info | grep -o "\"version\":\"[^\"]*\"" || echo "❌ ERREUR"; sleep 0.5; done'
kubectl logs -f sonde
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
deployment "api-demo" successfully rolled out
"version":"v1"
"version":"v1"
…
```

### Étape 2 — Rolling Update vers la v2

On modifie le **modèle** de Pod (image et variable `APP_VERSION`) : c'est ce changement qui déclenche une mise à jour.
`kubectl rollout status` suit sa progression Pod par Pod.

> [!IMPORTANT]
> 🔮 **Prédiction** — Pendant la mise à jour, combien de Pods existeront au maximum ? La sonde affichera-t-elle des
> erreurs ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/taskflow-api:v1/taskflow-api:v2/; s/value: "v1"/value: "v2"/; s/v1 : version initiale/v2 : nouveau message/' deployment-api-rolling.yaml
kubectl apply -f deployment-api-rolling.yaml
kubectl rollout status deployment api-demo
kubectl get rs -l app=api-demo
kubectl rollout history deployment api-demo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Waiting for deployment "api-demo" rollout to finish: 1 out of 4 new replicas have been updated...
Waiting for deployment "api-demo" rollout to finish: 2 out of 4 new replicas have been updated...
…
deployment "api-demo" successfully rolled out
NAME                  DESIRED   CURRENT   READY
api-demo-6d8f7b9c5d   0         0         0       ← v1, conservé pour le rollback
api-demo-84c9f6d7b8   4         4         4       ← v2
REVISION  CHANGE-CAUSE
1         v1 : version initiale
2         v2 : nouveau message
```

🔍 **Lecture du résultat**

- ✅ Dans la sonde : un **mélange** de `v1` et `v2` pendant la transition, puis uniquement `v2`, **sans aucun** `❌ ERREUR`.
- ✅ L'ancien ReplicaSet est gardé à 0 replica : c'est lui qui rend le rollback instantané.

### Étape 3 — Rollback

`kubectl rollout undo` revient à la révision précédente : c'est un rolling update vers l'**ancien** ReplicaSet. On peut
aussi viser une révision précise avec `--to-revision`. Chaque retour arrière crée une **nouvelle** révision.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl rollout undo deployment api-demo
kubectl rollout status deployment api-demo
kubectl rollout history deployment api-demo
kubectl rollout undo deployment api-demo --to-revision=2
kubectl rollout status deployment api-demo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
deployment.apps/api-demo rolled back
deployment "api-demo" successfully rolled out
REVISION  CHANGE-CAUSE
2         v2 : nouveau message
3         v1 : version initiale       ← l'ancienne révision 1 devient la 3
deployment.apps/api-demo rolled back
```

🔍 **Lecture du résultat**

- ✅ La sonde repasse en `v1`, puis en `v2`, toujours sans erreur.

### Étape 4 — Un déploiement raté… sans impact

Que se passe-t-il si l'on déploie une image qui n'existe pas ? Le premier nouveau Pod ne démarre jamais, donc n'est
jamais **prêt**. Avec `maxUnavailable: 0`, le Deployment ne retire aucun ancien Pod tant qu'un nouveau n'est pas prêt :
le déploiement **se bloque**, mais la production continue de tourner.

> [!IMPORTANT]
> 🔮 **Prédiction** — Avec une image `taskflow-api:v9` inexistante, la sonde affichera-t-elle des erreurs ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl set image deployment/api-demo api=taskflow-api:v9
kubectl annotate deployment api-demo kubernetes.io/change-cause="v9 : version cassée" --overwrite
kubectl rollout status deployment api-demo --timeout=30s
kubectl get pods -l app=api-demo
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : déploiement bloqué (voulu)}}$

```text
error: timed out waiting for the condition
NAME                        READY   STATUS             RESTARTS   AGE
api-demo-84c9f6d7b8-2kx9q   1/1     Running            0          3m
api-demo-84c9f6d7b8-8kz7w   1/1     Running            0          3m
api-demo-84c9f6d7b8-tn5v1   1/1     Running            0          3m
api-demo-84c9f6d7b8-vh7mn   1/1     Running            0          3m
api-demo-5f9d7c6b4-zz1xq    0/1     ErrImagePull       0          30s
```

🔍 **Lecture du résultat**

- ❌ Le nouveau Pod ne démarre pas ; le rollout est bloqué.
- ✅ Les 4 Pods v2 continuent de servir : la sonde n'affiche **aucune** erreur.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl rollout undo deployment api-demo
kubectl get pods -l app=api-demo
```

> [!TIP]
> Un pipeline CI/CD détecte l'échec de `rollout status` (code de retour non nul) et déclenche lui-même le rollback.

### Étape 5 — Pour comparer : la stratégie Recreate

La stratégie **Recreate** supprime **tous** les anciens Pods avant de créer les nouveaux : c'est le comportement de
Compose. Elle reste utile quand deux versions ne peuvent pas cohabiter (schéma de base incompatible).

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl patch deployment api-demo -p '{"spec":{"strategy":{"type":"Recreate","rollingUpdate":null}}}'
kubectl set image deployment/api-demo api=taskflow-api:v1
kubectl get pods -l app=api-demo -w          # Ctrl+C après quelques secondes
kubectl apply -f deployment-api-rolling.yaml # retour à la stratégie RollingUpdate (v2)
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : coupure (voulue)}}$

```text
api-demo-84c9f6d7b8-2kx9q   1/1   Terminating   …
api-demo-84c9f6d7b8-8kz7w   1/1   Terminating   …
…                                                ← dans la sonde : une série de ❌ ERREUR
api-demo-6d8f7b9c5d-k2p9x   0/1   ContainerCreating   …
```

### Étape 6 — Blue-Green : basculer d'un coup

Deux Deployments complets tournent en parallèle : `api-blue` (v1, label `version: blue`) et `api-green` (v2, label
`version: green`). Le Service `api-bg` sélectionne `version: blue`. Basculer consiste à **changer le sélecteur** du
Service : tout le trafic passe instantanément sur green.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`blue-green.yaml`](manifestes/blue-green.yaml)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-blue
spec:
  replicas: 2
  selector:
    matchLabels: { app: api-bg, version: blue }
  template:
    metadata:
      labels: { app: api-bg, version: blue }
    spec:
      containers:
        - name: api
          image: taskflow-api:v1
          env: [{ name: APP_VERSION, value: "v1-blue" }]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-green
spec:
  replicas: 2
  selector:
    matchLabels: { app: api-bg, version: green }
  template:
    metadata:
      labels: { app: api-bg, version: green }
    spec:
      containers:
        - name: api
          image: taskflow-api:v2
          env: [{ name: APP_VERSION, value: "v2-green" }]
---
apiVersion: v1
kind: Service
metadata:
  name: api-bg
spec:
  selector:
    app: api-bg
    version: blue            # l'aiguillage
  ports:
    - port: 5000
      targetPort: 5000
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f blue-green.yaml
kubectl rollout status deployment api-green
kubectl run test-bg --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4; do wget -qO- http://api-bg:5000/api/info | grep -o "v[12]-[a-z]*"; done'
kubectl patch service api-bg -p '{"spec":{"selector":{"app":"api-bg","version":"green"}}}'
kubectl run test-bg --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4; do wget -qO- http://api-bg:5000/api/info | grep -o "v[12]-[a-z]*"; done'
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
v1-blue
v1-blue
v1-blue
v1-blue
service/api-bg patched
v2-green
v2-green
v2-green
v2-green
```

🔍 **Lecture du résultat**

- ✅ Green tournait déjà et pouvait être testée en interne ; la bascule est **instantanée**, le retour aussi.
- ⚠️ Pendant ce temps, on paie **deux fois** les ressources.

### Étape 7 — Canary : quelques pour cent du trafic

Les deux Deployments portent le **même** label `app: api-canary`, que le Service sélectionne. Le trafic se répartit
donc selon le **nombre de Pods** : 3 stables et 1 canary ≈ 25 % vers la v2. On augmente ensuite le canary à mesure que
la confiance grandit.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`canary.yaml`](manifestes/canary.yaml)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-stable
spec:
  replicas: 3
  selector:
    matchLabels: { app: api-canary, track: stable }
  template:
    metadata:
      labels: { app: api-canary, track: stable }
    spec:
      containers:
        - name: api
          image: taskflow-api:v1
          env: [{ name: APP_VERSION, value: "v1-stable" }]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-canary
spec:
  replicas: 1
  selector:
    matchLabels: { app: api-canary, track: canary }
  template:
    metadata:
      labels: { app: api-canary, track: canary }
    spec:
      containers:
        - name: api
          image: taskflow-api:v2
          env: [{ name: APP_VERSION, value: "v2-canary" }]
---
apiVersion: v1
kind: Service
metadata:
  name: api-canary
spec:
  selector:
    app: api-canary          # les DEUX tracks sont sélectionnés
  ports:
    - port: 5000
      targetPort: 5000
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Sur 40 requêtes, combien iront à peu près vers la v2 ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f canary.yaml
kubectl rollout status deployment api-stable
kubectl run test-canary --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in $(seq 40); do wget -qO- http://api-canary:5000/api/info | grep -o "v[12]-[a-z]*"; done' | sort | uniq -c
kubectl scale deployment api-canary --replicas=3 && kubectl scale deployment api-stable --replicas=1
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
     30 v1-stable
     10 v2-canary
```

> [!NOTE]
> Ce canary « par nombre de Pods » est simple mais grossier (1 Pod sur 10 = 10 % minimum). Les contrôleurs Ingress,
> les service meshes (Istio, Linkerd) et **Argo Rollouts** permettent un pourcentage précis et une analyse automatique.

### ⭐ Étape 8 — (Lecture) Automatiser avec un pipeline CI/CD

En entreprise, personne ne tape `kubectl set image` à la main : un **pipeline** construit l'image, la teste, la pousse
avec un tag unique (le hash du commit), met à jour le Deployment, puis surveille le rollout et annule en cas d'échec.
Avec l'approche **GitOps** (Argo CD, Flux), le pipeline met seulement à jour les manifestes dans Git et un agent du
cluster les applique.

📄 Exemple de pipeline GitHub Actions (illustration, non exécuté)

```yaml
name: deploy-api
on:
  push:
    branches: [main]
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Construire et pousser l'image
        run: |
          docker build -t registry.exemple.com/taskflow-api:${GITHUB_SHA::7} app-fil-rouge/api
          docker push registry.exemple.com/taskflow-api:${GITHUB_SHA::7}
      - name: Déployer, ou annuler en cas d'échec
        run: |
          kubectl set image deployment/api api=registry.exemple.com/taskflow-api:${GITHUB_SHA::7}
          kubectl rollout status deployment/api --timeout=120s || kubectl rollout undo deployment/api
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

Deux incidents de mise en production. Pour le premier, déployez d'abord la version saine, puis la mise à jour.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f mission-v1.yaml && kubectl rollout status deployment mission-app
kubectl apply -f mission-v2.yaml          # incident I1 : « la mise en production ne se termine jamais »
kubectl apply -f mission-bg.yaml          # incident I2 : « depuis la bascule vers green, plus rien ne répond »
```

| Incident | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| I1 `mission-app` | | | | | |
| I2 `mission-bg` | | | | | |

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Refaites la mise à jour v1 → v2 avec `maxSurge: 4` : qu'observez-vous ? avantage et inconvénient ? |
| E2 | Mettez un rollout **en pause** au milieu, observez le mélange de versions, puis reprenez-le |
| E3 | Après la bascule Blue-Green, libérez les ressources de blue **tout en gardant** un retour arrière possible |

**Questions**

1. Avec `maxSurge: 1` et `maxUnavailable: 0` sur 4 replicas : combien de Pods au maximum ? au minimum prêts ?
2. Pourquoi un déploiement raté n'a-t-il pas affecté la production à l'étape 4 ?
3. Dans quel cas la stratégie Recreate est-elle justifiée ?
4. Citez un avantage et un inconvénient du Blue-Green, puis du Canary.

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete pod sonde --ignore-not-found
kubectl delete -f blue-green.yaml -f canary.yaml --ignore-not-found
kubectl delete -f mission-v1.yaml -f mission-bg.yaml --ignore-not-found
kubectl delete deployment whoami --ignore-not-found && kubectl delete svc whoami --ignore-not-found
kubectl delete ingress formation --ignore-not-found
# On GARDE api-demo pour le LAB 17
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| RollingUpdate | `maxSurge` / `maxUnavailable` + readiness probe = **zéro coupure** |
| Rollout | `status`, `history`, `undo [--to-revision]`, `pause`, `resume` ; `change-cause` documente |
| Déploiement raté | avec `maxUnavailable: 0`, il **se bloque** sans toucher la production |
| Recreate | coupure ; réservé aux versions incompatibles |
| Blue-Green | deux Deployments + changement du **sélecteur** du Service |
| Canary | même label sélectionné ; proportion de trafic = proportion de Pods |

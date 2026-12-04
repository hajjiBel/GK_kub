# LAB-16 — Stratégies de déploiement : Rolling Update, rollback, Recreate, Blue-Green, Canary

> **Jour 3 · ⏱ 35 min (+ lecture ⭐ bonus) · Niveau ★★★**

## 🎯 Objectifs

- Réaliser une **mise à jour progressive** (Rolling Update) **sans coupure** et régler `maxSurge` / `maxUnavailable`.
- Suivre et **annuler** un déploiement (`rollout status`, `history`, `undo`), y compris un déploiement **raté**.
- Comparer avec la stratégie **Recreate**.
- Mettre en œuvre **Blue-Green** et **Canary** avec des labels et des Services.

---

## 🧠 Le concept en 3 minutes

Au LAB-08, Compose provoquait une **coupure** à chaque mise à jour. Le Deployment de Kubernetes remplace les pods **progressivement**,
en ne retirant un ancien pod que lorsqu'un nouveau est **prêt** (readiness probe).

```mermaid
sequenceDiagram
    participant D as Deployment
    participant RSv1 as ReplicaSet v1
    participant RSv2 as ReplicaSet v2
    Note over RSv1: 4 pods v1
    D->>RSv2: crée 1 pod v2 (maxSurge = 1)
    RSv2-->>D: pod v2 prêt ✅
    D->>RSv1: supprime 1 pod v1 (3 restants)
    D->>RSv2: crée 1 pod v2…
    Note over D: … et ainsi de suite jusqu'à 4 pods v2 / 0 pod v1
    Note over RSv1: gardé à 0 replica → rollback possible
```

| Paramètre | Signification | Ici |
|---|---|---|
| `maxSurge` | combien de pods **en plus** du nombre voulu pendant la mise à jour | `1` → jusqu'à 5 pods |
| `maxUnavailable` | combien de pods **en moins** acceptés pendant la mise à jour | `0` → jamais moins de 4 pods prêts |
| `minReadySeconds` | durée pendant laquelle un nouveau pod doit rester prêt avant d'être compté | `5` s (ralentit pour qu'on observe) |
| `revisionHistoryLimit` | nombre d'anciens ReplicaSets conservés pour le rollback | `10` par défaut |

> 🚂 **Analogie** : changer les wagons d'un train **en marche**, un par un : on accroche un wagon neuf (*surge*), on vérifie qu'il roule
> bien (*readiness*), puis on décroche un ancien. Le train ne s'arrête jamais.

Blue-Green et Canary ne sont pas des options du Deployment : on les construit avec **deux Deployments** et un **Service** dont on joue sur le **sélecteur**.

---

## 01 · Préparer : 4 replicas et une sonde — ⏱ 5 min

On reprend le Deployment `api-demo` du LAB-14 (images `taskflow-api:v1` et `v2` déjà chargées dans Minikube).

**📄 Fichier : `deployment-api-rolling.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-demo
  labels:
    app: api-demo
  annotations:
    kubernetes.io/change-cause: "v1 : version initiale"
spec:
  replicas: 4
  minReadySeconds: 5
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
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
          readinessProbe:
            httpGet: { path: /api/health, port: 5000 }
            periodSeconds: 2
```

**🖥️ Terminal 1**

```bash
mkdir -p ~/labs/lab16 && cd ~/labs/lab16
nano deployment-api-rolling.yaml
kubectl apply -f deployment-api-rolling.yaml
kubectl rollout status deployment api-demo
```

**🖥️ Terminal 2** — une sonde qui interroge le Service `api-demo` deux fois par seconde :

```bash
kubectl run sonde --image=busybox:1.36 -- sh -c \
  'while true; do wget -qO- -T 2 http://api-demo:5000/api/info | grep -o "\"version\":\"[^\"]*\"" || echo "❌ ERREUR"; sleep 0.5; done'
kubectl logs -f sonde
```

**✅ Résultat attendu** : `"version":"v1"` en boucle.

---

## 02 · Rolling Update vers la v2 — ⏱ 8 min

Modifiez le fichier : image **`taskflow-api:v2`**, `APP_VERSION` à **`"v2"`**, et l'annotation `change-cause` à **`"v2 : nouveau message"`**.

**🖥️ Terminal 1**

```bash
sed -i 's/taskflow-api:v1/taskflow-api:v2/; s/value: "v1"/value: "v2"/; s/v1 : version initiale/v2 : nouveau message/' deployment-api-rolling.yaml
kubectl apply -f deployment-api-rolling.yaml
kubectl rollout status deployment api-demo
```

**✅ Résultat attendu (terminal 1)**

```text
Waiting for deployment "api-demo" rollout to finish: 1 out of 4 new replicas have been updated...
Waiting for deployment "api-demo" rollout to finish: 2 out of 4 new replicas have been updated...
...
deployment "api-demo" successfully rolled out
```

**✅ Résultat attendu (terminal 2)** : un **mélange** v1/v2 pendant la transition, puis uniquement v2 — **et aucune ligne `❌ ERREUR`**.

```text
"version":"v1"
"version":"v2"
"version":"v1"
"version":"v2"
"version":"v2"
```

Observez ce qui reste :

```bash
kubectl get rs -l app=api-demo
kubectl rollout history deployment api-demo
```

**✅ Résultat attendu** : l'ancien ReplicaSet est conservé avec **0** replica ; l'historique montre 2 révisions avec leur `change-cause`.

```text
NAME                  DESIRED   CURRENT   READY
api-demo-6d8f7b9c5d   0         0         0       ← v1
api-demo-84c9f6d7b8   4         4         4       ← v2

REVISION  CHANGE-CAUSE
1         v1 : version initiale
2         v2 : nouveau message
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Avec `maxSurge: 1` et `maxUnavailable: 0`, quel est le nombre **maximal** de pods pendant la mise à jour ?
> Et le nombre **minimal** de pods prêts ?

---

## 03 · Rollback — ⏱ 4 min

```bash
kubectl rollout undo deployment api-demo
kubectl rollout status deployment api-demo
```

**✅ Résultat attendu** : la sonde repasse progressivement en `v1`, toujours sans erreur. Le rollback est… un rolling update vers l'ancien ReplicaSet.

```bash
kubectl rollout history deployment api-demo
kubectl rollout undo deployment api-demo --to-revision=2     # revenir à une révision précise : ici la v2
kubectl rollout status deployment api-demo
```

> [!NOTE]
> Après un `undo`, la révision restaurée prend un **nouveau numéro** : la révision 1 (v1) est devenue la 3, puis la 2 (v2)
> devient la 4. L'historique ne contient jamais deux fois la même version. C'est normal.

---

## 04 · Un déploiement raté… sans impact — ⏱ 5 min

Simulons une erreur : on déploie une version `v9` qui **n'existe pas**.

```bash
kubectl set image deployment/api-demo api=taskflow-api:v9
kubectl annotate deployment api-demo kubernetes.io/change-cause="v9 : version cassée" --overwrite
kubectl rollout status deployment api-demo --timeout=30s
kubectl get pods -l app=api-demo
```

**✅ Résultat attendu**

```text
error: timed out waiting for the condition
NAME                        READY   STATUS             RESTARTS   AGE
api-demo-84c9f6d7b8-2kx9q   1/1     Running            0          3m
api-demo-84c9f6d7b8-8kz7w   1/1     Running            0          3m
api-demo-84c9f6d7b8-tn5v1   1/1     Running            0          3m
api-demo-84c9f6d7b8-vh7mn   1/1     Running            0          3m
api-demo-5f9d7c6b4-zz1xq    0/1     ErrImagePull       0          30s
```

Regardez la sonde : **aucune erreur**. Grâce à `maxUnavailable: 0`, les 4 anciens pods continuent de servir ; le nouveau pod,
jamais prêt, ne reçoit pas de trafic et bloque la suite du déploiement. Annulez :

```bash
kubectl rollout undo deployment api-demo
kubectl get pods -l app=api-demo
```

> [!TIP]
> En production, le champ `progressDeadlineSeconds` (600 s par défaut) marque automatiquement un rollout bloqué comme **échoué**,
> ce qu'un pipeline CI/CD peut détecter pour déclencher le rollback.

---

## 05 · Pour comparer : la stratégie Recreate — ⏱ 4 min

```bash
kubectl patch deployment api-demo -p '{"spec":{"strategy":{"type":"Recreate","rollingUpdate":null}}}'
kubectl set image deployment/api-demo api=taskflow-api:v1
kubectl get pods -l app=api-demo -w        # Ctrl+C après quelques secondes
```

**✅ Résultat attendu** : **tous** les pods passent en `Terminating` **avant** que les nouveaux soient créés ; la sonde affiche
une série de `❌ ERREUR` — exactement comme avec Docker Compose au LAB-08.

> [!NOTE]
> Recreate reste utile quand deux versions **ne peuvent pas cohabiter** (changement de schéma de base incompatible, application
> qui verrouille un fichier…). Remettez la stratégie par défaut :

```bash
kubectl apply -f deployment-api-rolling.yaml
```

---

## 06 · Blue-Green : basculer d'un coup — ⏱ 5 min

Deux Deployments complets (`blue` = v1, `green` = v2) ; le Service pointe vers l'un **ou** l'autre grâce au label `version`.

```mermaid
flowchart LR
    S["Service api-bg<br/>selector: app=api-bg, version=blue"] ==> B["🔵 api-blue × 2<br/>version=blue (v1)"]
    S -.->|"après bascule"| G["🟢 api-green × 2<br/>version=green (v2)"]
```

**📄 Fichier : `blue-green.yaml`**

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
    version: blue            # ← l'aiguillage
  ports:
    - port: 5000
      targetPort: 5000
```

**🖥️ Terminal 1**

```bash
kubectl apply -f blue-green.yaml
kubectl rollout status deployment api-green
kubectl run test-bg --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4; do wget -qO- http://api-bg:5000/api/info | grep -o "v[12]-[a-z]*"; done'
```

**✅ Résultat attendu** : `v1-blue` × 4. La version green tourne déjà, **testée en interne**, mais ne reçoit aucun trafic.

**La bascule** — une seule commande :

```bash
kubectl patch service api-bg -p '{"spec":{"selector":{"app":"api-bg","version":"green"}}}'
kubectl run test-bg --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4; do wget -qO- http://api-bg:5000/api/info | grep -o "v[12]-[a-z]*"; done'
```

**✅ Résultat attendu** : `v2-green` × 4. Le retour arrière est la même commande avec `version: blue` → **instantané**.

---

## 07 · Canary : quelques % du trafic sur la nouvelle version — ⏱ 4 min

Les deux Deployments portent le **même** label `app: api-canary` ; le Service sélectionne seulement `app`.
La proportion de trafic suit la proportion de pods : **3 stables + 1 canary ≈ 25 %** vers v2.

**📄 Fichier : `canary.yaml`**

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

```bash
kubectl apply -f canary.yaml
kubectl rollout status deployment api-stable
kubectl run test-canary --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in $(seq 40); do wget -qO- http://api-canary:5000/api/info | grep -o "v[12]-[a-z]*"; done' | sort | uniq -c
```

**✅ Résultat attendu** : environ 30 `v1-stable` et 10 `v2-canary`.

La v2 se comporte bien ? On augmente progressivement :

```bash
kubectl scale deployment api-canary --replicas=3
kubectl scale deployment api-stable --replicas=1
```

> [!NOTE]
> Ce canary « par nombre de pods » est simple mais grossier (1 pod sur 10 minimum = 10 %). Les contrôleurs Ingress, les service meshes
> (Istio, Linkerd) et des outils comme **Argo Rollouts** permettent un pourcentage précis et une **analyse automatique** des métriques.

> [!IMPORTANT]
> **🏁 Checkpoint** — Pour chacune des stratégies vues aujourd'hui, citez **un avantage** et **un inconvénient**.

---

## ⭐ 08 · Bonus (lecture) — Automatiser avec un pipeline CI/CD

En entreprise, personne ne tape `kubectl set image` à la main : un **pipeline** construit, teste, pousse l'image puis met à jour le Deployment.

```mermaid
flowchart LR
    G["git push"] --> B["build image<br/>tag = hash du commit"] --> T["tests"] --> P["push registry"] --> D["kubectl set image<br/>+ rollout status"] --> OK{"succès ?"}
    OK -->|non| U["rollout undo"]
```

Exemple de pipeline **GitHub Actions** (à titre d'illustration) :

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
      - name: Déployer (rolling update) ou annuler
        run: |
          kubectl set image deployment/api api=registry.exemple.com/taskflow-api:${GITHUB_SHA::7}
          kubectl rollout status deployment/api --timeout=120s || kubectl rollout undo deployment/api
```

> [!NOTE]
> L'approche **GitOps** (Argo CD, Flux) va plus loin : le pipeline ne touche plus au cluster, il met à jour les manifestes dans Git,
> et un agent **dans** le cluster applique ce qui est dans Git.

---

## 🧹 Nettoyage

```bash
kubectl delete pod sonde
kubectl delete -f blue-green.yaml -f canary.yaml
kubectl delete deployment whoami && kubectl delete svc whoami
kubectl delete ingress formation
# On GARDE api-demo pour le LAB-17
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Refaites le rolling update v1 → v2 avec `maxSurge: 4` et `maxUnavailable: 0`. Qu'observez-vous ? Avantage, inconvénient ?

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Mettez en pause un rollout au milieu, inspectez, puis reprenez-le.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Après la bascule Blue-Green, comment libérer les ressources de l'ancienne version tout en gardant un rollback possible ?

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- **RollingUpdate** (défaut) : `maxSurge` / `maxUnavailable` + **readiness probe** = **zéro coupure**.
- `rollout status | history | undo [--to-revision] | pause | resume` ; annotation `kubernetes.io/change-cause` pour l'historique.
- Un déploiement raté avec `maxUnavailable: 0` **ne casse pas** la production : il se bloque.
- **Recreate** = coupure, à réserver aux versions incompatibles.
- **Blue-Green** = deux Deployments + changement du **sélecteur** du Service ; **Canary** = même label, proportion de pods.

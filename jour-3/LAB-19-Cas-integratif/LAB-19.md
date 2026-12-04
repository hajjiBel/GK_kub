<h1 align="center">LAB 19 — Cas pratique intégratif : TaskFlow en production sur Kubernetes</h1>

<p align="center"><em>Assembler tout ce que vous avez appris pour déployer, exposer, sécuriser, faire évoluer et superviser l'application complète.</em></p>

<p align="center"><b>Jour 3</b> · ⏱ 40 min · Niveau ★★★ · Évalué (grille dans <code>evaluations/</code>)</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- assembler les objets Kubernetes d'une application réelle à quatre composants ;
- ordonner leur déploiement selon leurs dépendances ;
- compléter des manifestes en justifiant chaque choix ;
- **prouver** par des tests la persistance, l'auto-réparation, la répartition, la readiness et les mises à jour sans coupure.

---

## 1. Mise en situation

C'est le jour J : TaskFlow part en production sur Kubernetes. L'équipe a préparé les manifestes, mais ils contiennent
**sept trous** (`___TODO_n___`) laissés volontairement : chacun porte sur une notion clé de la formation. Vous devez les
compléter, déployer l'application dans le bon ordre, puis **démontrer** au responsable produit qu'elle tient ses
promesses.

| Besoin | Objet Kubernetes | Vu au |
|---|---|---|
| Isoler l'application | Namespace | LAB 10 |
| Configuration et mots de passe | ConfigMap, Secret | LAB 13 |
| Données persistantes de la base | PersistentVolumeClaim | LAB 13 |
| Faire tourner les quatre composants | Deployments | LAB 14 |
| Santé et ressources | sondes, requests et limits | LAB 12 |
| Communication interne | Services ClusterIP et DNS | LAB 15 |
| Accès depuis l'extérieur | Ingress | LAB 15 |
| Segmentation réseau | NetworkPolicy | LAB 15 |
| Montée en charge | HorizontalPodAutoscaler | LAB 14 |
| Mises à jour sans coupure | RollingUpdate | LAB 16 |
| Supervision (optionnel) | ServiceMonitor | LAB 17 |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube avec les addons ingress et metrics-server, CNI Calico ; images `taskflow-api:v1`, `v2` et
`taskflow-frontend:v1` construites aux jours 1 et 2. Travaillez dans `~/labs/lab19`.

---

## 2. Notions théoriques

### 2.1 L'architecture cible

Le navigateur entre par l'**Ingress**, qui envoie tout vers le **frontend** ; celui-ci relaie `/api/` vers le Service
`api`. L'API, mise à l'échelle par un HPA, joint PostgreSQL et Redis par leurs Services. Une **NetworkPolicy** n'autorise
que l'API à joindre la base et le cache.

![Architecture de TaskFlow sur Kubernetes](img/lab19-architecture.svg)

### 2.2 L'ordre de déploiement

Les objets se référencent par leur **nom** : un Pod qui utilise un Secret absent ne démarre pas, et le frontend nginx
refuse de démarrer si le nom `api` n'existe pas encore. On déploie donc des fondations vers la surface.

| Ordre | Fichiers | Pourquoi à ce moment |
|---|---|---|
| 1 | `00-namespace`, `01-config` | tout le reste en dépend |
| 2 | `02-db`, `03-cache` | dépendances de l'API |
| 3 | `04-api` | dépendance du frontend |
| 4 | `05-frontend`, `06-ingress` | la surface exposée |
| 5 | `07-hpa`, `08-networkpolicy`, `09-servicemonitor` | exploitation : charge, sécurité, supervision |

### 2.3 Stateless et stateful dans le même namespace

| Composant | Nature | Objet | Particularité |
|---|---|---|---|
| frontend | stateless | Deployment ×2 | readiness HTTP |
| api | stateless | Deployment ×2…5 + HPA | readiness sur `/api/ready`, liveness sur `/api/health` |
| db | stateful | Deployment ×1, stratégie **Recreate**, PVC | jamais deux PostgreSQL sur le même volume |
| cache | stateful (reconstructible) | Deployment ×1 | readiness TCP |

---

## 3. Énoncé

1. Préparez l'espace de travail et chargez les images dans les nœuds.
2. Créez le namespace, la configuration et les secrets (TODO 1).
3. Déployez la base de données et son volume (TODO 2).
4. Déployez le cache.
5. Déployez l'API (TODO 3, 4 et 5).
6. Déployez le frontend et l'Ingress (TODO 6).
7. Ajoutez l'autoscaling et la segmentation réseau (TODO 7).
8. Réalisez les six tests de résilience.
9. (Bonus) Activez la supervision de l'API.

---

## 4. Réalisation pas à pas

### Étape 1 — Préparer l'espace de travail

Les manifestes à compléter sont numérotés dans l'ordre d'application. Les images de l'application doivent être
présentes dans les **nœuds** (LAB 14). On libère aussi la mémoire occupée par l'API de démonstration des labs précédents.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab19 && cd ~/labs/lab19
cp ~/k8s-debutant/jour-3/LAB-19-Cas-integratif/manifestes/*.yaml .
minikube image load taskflow-frontend:v1
minikube image ls | grep taskflow
kubectl delete deployment api-demo --ignore-not-found && kubectl delete svc api-demo --ignore-not-found
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
docker.io/library/taskflow-frontend:v1
docker.io/library/taskflow-api:v2
docker.io/library/taskflow-api:v1
```

> [!TIP]
> Il manque `taskflow-frontend:v1` ? `cd ~/labs/lab07 && docker compose build frontend`.

### Étape 2 — Namespace, configuration et secrets

Le namespace `taskflow` isole l'application. Le **Secret** porte les identifiants de la base ; `stringData` permet de
les écrire en clair dans le fichier, Kubernetes les encode lui-même. La **ConfigMap** porte les paramètres non
sensibles de l'API, dont le nom DNS de la base : c'est le **TODO 1**.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`00-namespace.yaml`](manifestes/00-namespace.yaml)

```yaml
# TaskFlow sur Kubernetes — 00 : un namespace dédié à l'application
apiVersion: v1
kind: Namespace
metadata:
  name: taskflow
  labels:
    app.kubernetes.io/part-of: taskflow
```

📄 $\color{#8250df}{\textsf{Fichier}}$ [`01-config.yaml`](manifestes/01-config.yaml)

```yaml
# [VERSION À COMPLÉTER] TaskFlow — 01 : configuration (ConfigMap) et secrets (Secret)
apiVersion: v1
kind: Secret
metadata:
  name: db-secret
  namespace: taskflow
type: Opaque
stringData:                     # stringData : en clair ici, encodé en base64 par Kubernetes
  POSTGRES_DB: taskflow
  POSTGRES_USER: taskflow
  POSTGRES_PASSWORD: "Ch@ngeMe-2026"
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: api-config
  namespace: taskflow
data:
  APP_VERSION: "v1"
  DB_HOST: "___TODO_1___"       # TODO 1 : nom du Service PostgreSQL
  DB_NAME: "taskflow"
  REDIS_HOST: "cache"           # nom du Service Redis
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano 01-config.yaml                                       # complétez le TODO 1
kubectl apply -f 00-namespace.yaml -f 01-config.yaml
kubectl config set-context --current --namespace=taskflow
kubectl get configmap,secret
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
namespace/taskflow created
secret/db-secret created
configmap/api-config created
NAME                         DATA   AGE
configmap/api-config         4      5s
configmap/kube-root-ca.crt   1      6s
NAME               TYPE     DATA   AGE
secret/db-secret   Opaque   3      5s
```

### Étape 3 — La base de données

PostgreSQL réclame 1 Gi avec un **PVC** et le monte sur son dossier de données. La stratégie **Recreate** garantit qu'il
n'y aura jamais deux instances sur le même volume, et le `nodeSelector` place la base sur le nœud qui héberge le
stockage local de Minikube (LAB 13). Le **TODO 2** relie le volume du Pod au bon PVC.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`02-db.yaml`](manifestes/02-db.yaml)

```yaml
# [VERSION À COMPLÉTER] TaskFlow — 02 : base de données PostgreSQL (stateful)
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: db-data
  namespace: taskflow
spec:
  accessModes: ["ReadWriteOnce"]
  storageClassName: standard
  resources:
    requests:
      storage: 1Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: db
  namespace: taskflow
  labels: { app: db, tier: back }
spec:
  replicas: 1                   # une base = une seule instance (pas de réplication ici)
  strategy:
    type: Recreate              # jamais deux PostgreSQL sur le même volume
  selector:
    matchLabels: { app: db }
  template:
    metadata:
      labels: { app: db, tier: back }
    spec:
      nodeSelector:
        kubernetes.io/hostname: minikube   # stockage hostPath de Minikube (voir LAB-13)
      containers:
        - name: postgres
          image: postgres:16-alpine
          envFrom:
            - secretRef:
                name: db-secret
          env:
            - name: PGDATA
              value: /var/lib/postgresql/data/pgdata
          ports:
            - containerPort: 5432
          readinessProbe:
            exec:
              command: ["sh", "-c", "pg_isready -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\""]
            periodSeconds: 5
          resources:
            requests: { cpu: 100m, memory: 128Mi }
            limits:   { memory: 512Mi }
          volumeMounts:
            - name: data
              mountPath: /var/lib/postgresql/data
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: ___TODO_2___        # TODO 2 : quel PVC monter ?
---
apiVersion: v1
kind: Service
metadata:
  name: db
  namespace: taskflow
spec:
  selector: { app: db }
  ports:
    - port: 5432
      targetPort: 5432
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Pourquoi la stratégie de mise à jour de la base est-elle `Recreate` et non `RollingUpdate` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano 02-db.yaml                                           # complétez le TODO 2
kubectl apply -f 02-db.yaml
kubectl get pvc,pods -l app=db -w                         # Ctrl+C quand le Pod est 1/1
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                            STATUS   VOLUME          CAPACITY   ACCESS MODES   STORAGECLASS
persistentvolumeclaim/db-data   Bound    pvc-5d2e…       1Gi        RWO            standard
NAME                      READY   STATUS    RESTARTS   AGE
pod/db-6c9d8f7b5-k2x9q    1/1     Running   0          25s
```

### Étape 4 — Le cache

Redis n'a pas de volume : son contenu (le compteur de visites) est reconstructible. Sa readiness est un simple test
**TCP** : le port 6379 accepte-t-il les connexions ? Ce fichier ne contient pas de TODO.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`03-cache.yaml`](manifestes/03-cache.yaml)

```yaml
# TaskFlow — 03 : cache Redis
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cache
  namespace: taskflow
  labels: { app: cache, tier: back }
spec:
  replicas: 1
  selector:
    matchLabels: { app: cache }
  template:
    metadata:
      labels: { app: cache, tier: back }
    spec:
      containers:
        - name: redis
          image: redis:7-alpine
          ports:
            - containerPort: 6379
          readinessProbe:
            tcpSocket: { port: 6379 }
            periodSeconds: 5
          resources:
            requests: { cpu: 50m, memory: 32Mi }
            limits:   { memory: 128Mi }
---
apiVersion: v1
kind: Service
metadata:
  name: cache
  namespace: taskflow
spec:
  selector: { app: cache }
  ports:
    - port: 6379
      targetPort: 6379
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f 03-cache.yaml
kubectl get pods -l app=cache
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                     READY   STATUS    RESTARTS   AGE
cache-7b8c9d6f5-p8zt4    1/1     Running   0          8s
```

### Étape 5 — L'API

L'API reçoit sa configuration de la ConfigMap (`envFrom`) et ses identifiants du Secret (`secretKeyRef`, **TODO 3**).
Sa **readiness** vérifie ses dépendances (**TODO 4**) et sa liveness le seul processus. Le Service `api` doit cibler ses
Pods par leur label (**TODO 5**) : c'est ce nom, `api`, que le frontend appelle.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`04-api.yaml`](manifestes/04-api.yaml)

```yaml
# [VERSION À COMPLÉTER] TaskFlow — 04 : API Flask (stateless, 2 replicas, sondes, ressources)
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: taskflow
  labels: { app: api, tier: back }
spec:
  replicas: 2
  strategy:
    type: RollingUpdate
    rollingUpdate: { maxSurge: 1, maxUnavailable: 0 }
  selector:
    matchLabels: { app: api }
  template:
    metadata:
      labels: { app: api, tier: back }
    spec:
      containers:
        - name: api
          image: taskflow-api:v1
          imagePullPolicy: IfNotPresent
          ports:
            - name: http
              containerPort: 5000
          envFrom:
            - configMapRef:
                name: api-config          # APP_VERSION, DB_HOST, DB_NAME, REDIS_HOST
          env:
            - name: DB_USER
              valueFrom:
                secretKeyRef: { name: db-secret, key: POSTGRES_USER }
            - name: DB_PASSWORD
              valueFrom:
                secretKeyRef: { name: db-secret, key: ___TODO_3___ }   # TODO 3 : quelle clé du Secret ?
          livenessProbe:                  # le processus répond-il ?
            httpGet: { path: /api/health, port: http }
            initialDelaySeconds: 5
            periodSeconds: 10
          readinessProbe:                 # la base et le cache sont-ils joignables ?
            httpGet: { path: ___TODO_4___, port: http }   # TODO 4 : quelle route pour la readiness ?
            periodSeconds: 5
          resources:
            requests: { cpu: 100m, memory: 64Mi }
            limits:   { cpu: 500m, memory: 256Mi }
---
apiVersion: v1
kind: Service
metadata:
  name: api                       # ⚠️ le frontend appelle http://api:5000
  namespace: taskflow
  labels: { app: api, monitoring: "oui" }
spec:
  selector: { app: ___TODO_5___ }   # TODO 5 : quels pods ce Service cible-t-il ?
  ports:
    - name: http
      port: 5000
      targetPort: http
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano 04-api.yaml                                          # complétez les TODO 3, 4 et 5
kubectl apply -f 04-api.yaml
kubectl rollout status deployment api
kubectl get endpointslices -l kubernetes.io/service-name=api
kubectl run test --rm -i --image=busybox:1.36 --restart=Never -- wget -qO- http://api:5000/api/ready
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
deployment "api" successfully rolled out
NAME        ADDRESSTYPE   PORTS   ENDPOINTS
api-x7k2p   IPv4          5000    10.244.1.31,10.244.2.24
{"status":"ready"}
```

> [!WARNING]
> Pods `api` en `0/1` ? C'est la readiness : l'API ne joint pas la base ou le cache. Vérifiez les TODO 1 et 3 avec
> `kubectl describe pod` et `kubectl logs` — c'est exactement la démarche du LAB 18.

### Étape 6 — Le frontend et l'Ingress

Le frontend nginx sert la page web et relaie `/api/` vers `http://api:5000`. L'**Ingress** publie l'ensemble sous le nom
`taskflow.local` ; il doit envoyer le trafic vers le bon Service (**TODO 6**).

📄 $\color{#8250df}{\textsf{Fichier}}$ [`05-frontend.yaml`](manifestes/05-frontend.yaml)

```yaml
# TaskFlow — 05 : frontend Nginx
apiVersion: apps/v1
kind: Deployment
metadata:
  name: frontend
  namespace: taskflow
  labels: { app: frontend, tier: front }
spec:
  replicas: 2
  selector:
    matchLabels: { app: frontend }
  template:
    metadata:
      labels: { app: frontend, tier: front }
    spec:
      containers:
        - name: nginx
          image: taskflow-frontend:v1
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: 80
          readinessProbe:
            httpGet: { path: /, port: 80 }
            periodSeconds: 5
          resources:
            requests: { cpu: 50m, memory: 32Mi }
            limits:   { memory: 64Mi }
---
apiVersion: v1
kind: Service
metadata:
  name: frontend
  namespace: taskflow
spec:
  selector: { app: frontend }
  ports:
    - port: 80
      targetPort: 80
```

📄 $\color{#8250df}{\textsf{Fichier}}$ [`06-ingress.yaml`](manifestes/06-ingress.yaml)

```yaml
# [VERSION À COMPLÉTER] TaskFlow — 06 : point d'entrée HTTP
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: taskflow
  namespace: taskflow
spec:
  ingressClassName: nginx
  rules:
    - host: taskflow.local
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: ___TODO_6___          # TODO 6 : vers quel Service ?
                port:
                  number: 80
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano 06-ingress.yaml                                      # complétez le TODO 6
kubectl apply -f 05-frontend.yaml -f 06-ingress.yaml
kubectl get pods -l app=frontend
kubectl get ingress taskflow                              # attendez l'ADDRESS
grep -q taskflow.local /etc/hosts || echo "$(minikube ip) taskflow.local" | sudo tee -a /etc/hosts
curl -s http://taskflow.local | grep "<title>"
curl -s http://taskflow.local/api/info ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                        READY   STATUS    RESTARTS   AGE
frontend-5f7c8d9b6-2kx9q    1/1     Running   0          10s
frontend-5f7c8d9b6-vh7mn    1/1     Running   0          10s
NAME       CLASS   HOSTS            ADDRESS        PORTS   AGE
taskflow   nginx   taskflow.local   192.168.49.2   80      30s
<title>TaskFlow</title>
{"app":"taskflow-api","hostname":"api-6d8f7b9c5d-x2k9l","uptime_s":95,"version":"v1","visits":1}
```

> [!TIP]
> Ouvrez `http://taskflow.local` dans un navigateur (ajoutez `IP-de-minikube taskflow.local` au fichier hosts **de votre
> poste**, ou passez par un tunnel SSH) et créez trois tâches.

### Étape 7 — Autoscaling et segmentation

Le **HPA** maintient l'API entre 2 et 5 Pods pour une cible de 70 % de CPU ; il doit viser le bon Deployment
(**TODO 7**). La **NetworkPolicy** protège la base et le cache : seuls les Pods `app=api` peuvent les joindre.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`07-hpa.yaml`](manifestes/07-hpa.yaml)

```yaml
# [VERSION À COMPLÉTER] TaskFlow — 07 : autoscaling de l'API
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: api
  namespace: taskflow
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: ___TODO_7___               # TODO 7 : quel Deployment mettre à l'échelle ?
  minReplicas: 2
  maxReplicas: 5
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 60
```

📄 $\color{#8250df}{\textsf{Fichier}}$ [`08-networkpolicy.yaml`](manifestes/08-networkpolicy.yaml)

```yaml
# TaskFlow — 08 : segmentation réseau (seule l'API peut joindre la base et le cache)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: back-accessible-par-api
  namespace: taskflow
spec:
  podSelector:
    matchExpressions:
      - { key: app, operator: In, values: [db, cache] }
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - podSelector:
            matchLabels: { app: api }
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Après la NetworkPolicy, un Pod quelconque pourra-t-il ouvrir une connexion vers `db:5432` ?
> L'application fonctionnera-t-elle toujours ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano 07-hpa.yaml                                          # complétez le TODO 7
kubectl apply -f 07-hpa.yaml -f 08-networkpolicy.yaml
kubectl get hpa api
kubectl run intrus --rm -i --image=busybox:1.36 --restart=Never -- nc -zv -w 3 db 5432
curl -s http://taskflow.local/api/tasks | head -c 100 ; echo
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : l'intrus est bloqué (voulu)}}$

```text
NAME   REFERENCE        TARGETS       MINPODS   MAXPODS   REPLICAS
api    Deployment/api   cpu: 2%/70%   2         5         2
nc: db (10.103.44.17:5432): Connection timed out
{"served_by":"api-6d8f7b9c5d-x2k9l","tasks":[{"created_at":"…","id":1,"title":"…
```

🔍 **Lecture du résultat**

- ✅ Le HPA voit la consommation CPU de l'API.
- ❌ L'intrus ne joint pas la base ; ✅ l'application, elle, fonctionne toujours.

### Étape 8 — Les tests de résilience

Une mise en production n'est terminée que lorsqu'elle est **vérifiée**. Chaque test ci-dessous démontre une promesse
faite au responsable produit ; notez le résultat obtenu, c'est ce que vérifiera le formateur.

| # | Promesse | Commande | Résultat attendu |
|---|---|---|---|
| T1 | Les données survivent | `kubectl delete pod -l app=db`, attendre le nouveau Pod, puis `curl -s http://taskflow.local/api/tasks` | ✅ les tâches sont toujours là |
| T2 | L'application se répare seule | `kubectl delete pod -l app=api` puis `kubectl get pods -l app=api` | ✅ deux nouveaux Pods en quelques secondes |
| T3 | La charge est répartie | `for i in 1 2 3 4 5 6; do curl -s http://taskflow.local/api/info; echo; done` | ✅ plusieurs `hostname` différents |
| T4 | Une dépendance en panne retire l'API du trafic sans la tuer | `kubectl scale deployment cache --replicas=0` puis `kubectl get pods -l app=api` ; remettre `--replicas=1` | ⚠️ Pods api en `0/1`, `RESTARTS` inchangé |
| T5 | Mise à jour sans coupure | 2ᵉ terminal : `while true; do curl -s -o /dev/null -w '%{http_code} ' http://taskflow.local/api/info; sleep 0.3; done` ; puis `kubectl set image deployment/api api=taskflow-api:v2` | ✅ uniquement des `200` ; `/api/info` contient le champ `message` de la v2 |
| T6 | Retour arrière immédiat | `kubectl rollout undo deployment/api` puis `curl -s http://taskflow.local/api/info` | ✅ le champ `message` a disparu |

> [!NOTE]
> Après T5, `"version"` affiche toujours `v1` : cette valeur vient de la **ConfigMap** `api-config`, pas de l'image. Pour
> la changer : `kubectl patch configmap api-config -p '{"data":{"APP_VERSION":"v2"}}'` **puis**
> `kubectl rollout restart deployment/api` (les variables sont lues au démarrage, LAB 13).

### ⭐ Étape 9 — (Bonus) Superviser l'API

Si la pile Prometheus du LAB 17 est installée, un ServiceMonitor suffit : il sélectionne le Service `api` par son
label `monitoring: "oui"` et collecte `/metrics` sur le port nommé `http`.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`09-servicemonitor.yaml`](manifestes/09-servicemonitor.yaml)

```yaml
# TaskFlow — 09 (optionnel, nécessite le LAB-17) : supervision de l'API par Prometheus
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: api
  namespace: taskflow
spec:
  selector:
    matchLabels:
      monitoring: "oui"
  endpoints:
    - port: http
      path: /metrics
      interval: 15s
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f 09-servicemonitor.yaml
# Prometheus : sum by (pod) (rate(taskflow_requests_total{namespace="taskflow"}[1m]))
# Grafana : Kubernetes / Compute Resources / Namespace (Pods) → namespace taskflow
```

---

## 5. Exercice

### 5.1 Analyse (en groupe)

Répondez en deux ou trois phrases à chaque question ; le rapporteur présente vos réponses.

1. Quels composants sont **stateless** et peuvent être multipliés ? Lesquels sont **stateful** ? Quelle est la limite de
   notre base de données ?
2. Que faudrait-il changer pour passer en production sur AKS, EKS ou GKE ? (stockage, images, secrets, TLS, sauvegardes)
3. Comparez avec la version Docker Compose du LAB 07 : qu'apporte Kubernetes ? qu'est-ce qui est plus complexe ?

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | L'Ingress répond aussi en **HTTPS** avec un certificat auto-signé (LAB 15) |
| E2 | Pendant une mise à jour de l'API, **jamais** moins de Pods prêts que le nombre voulu, et **au plus 2** Pods supplémentaires |
| E3 | Un **quota** limite le namespace `taskflow` à 2 CPU et 2 Gi de mémoire réservés |

---

## 6. Nettoyage

> [!CAUTION]
> Supprime l'application et ses données.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace taskflow
# Tout remettre à zéro (fin de formation) : bash ~/k8s-debutant/setup/cleanup.sh
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Assemblage | une application réelle = des objets simples reliés par des **noms** et des **labels** |
| Ordre | namespace → configuration → données → back-end → front-end → exposition → exploitation |
| Stateful | Recreate, PVC, une seule instance (ou une base managée / un opérateur en production) |
| Vérification | persistance, auto-réparation, répartition, readiness, mise à jour et retour arrière se **testent** |

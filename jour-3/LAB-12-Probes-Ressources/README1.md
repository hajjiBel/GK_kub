# LAB-12 — Maintenir TaskFlow disponible : sondes, ressources et arrêt propre

> **Jour 3 · ⏱ 80 min (parcours complet) ou 35 min (parcours court) · Niveau ★★☆**

## 🏢 Le scénario

> TaskFlow tourne en production sur Kubernetes. Depuis la mise en ligne, l'équipe reçoit des tickets :
>
> | # | Ticket | Mécanisme Kubernetes en jeu |
> |---|---|---|
> | 1 | « L'API répond parfois *503* quand PostgreSQL redémarre. » | **readinessProbe** + Service |
> | 2 | « L'API se fige de temps en temps, il faut la relancer à la main. » | **livenessProbe** |
> | 3 | « Au démarrage, l'application est tuée avant d'avoir fini de charger. » | **startupProbe** |
> | 4 | « Un nouveau pod reste bloqué en *Pending* ; un autre est tué sans raison apparente. » | **requests / limits**, QoS, OOMKilled |
> | 5 | « Pendant les mises à jour, des requêtes sont perdues. » | **preStop**, SIGTERM, délai de grâce |
>
> Votre mission : comprendre chaque mécanisme, puis résoudre seul(e) des incidents réels (séquence 6).

## 🎯 Objectifs

À la fin du lab, vous saurez **expliquer et diagnostiquer** :

- pourquoi un pod `Running` peut ne recevoir **aucun trafic** (readiness) ;
- pourquoi un conteneur **redémarre** (liveness, startup, OOMKilled) ;
- pourquoi un pod reste **Pending** (requests et scheduler) ;
- comment un pod s'**arrête proprement** (preStop, SIGTERM, délai de grâce).

## 🧭 Comment travailler dans ce lab

Chaque séquence suit toujours les mêmes étapes :

| Étape | Ce que vous faites |
|---|---|
| 🎯 **Objectif** | ce que vous allez apprendre |
| 🏢 **Situation** | le ticket à traiter |
| 🔮 **Prédiction** | vous **écrivez** ce qui va se passer, **avant** de taper la commande |
| 🛠️ **Manipulation** | commandes et YAML commentés |
| ✅ **Résultat attendu** | ce que vous devez observer |
| 🔍 **Analyse** | vous expliquez **pourquoi** (réponses en correction collective) |
| 📌 **À retenir** | l'essentiel en 3 lignes |

> [!NOTE]
> Les sorties « Résultat attendu » sont **représentatives** : les IP, heures, noms de pods et chiffres exacts varient d'un poste à l'autre.

> [!IMPORTANT]
> Une prédiction fausse n'est **pas** une erreur : c'est le moment où l'on apprend le plus. Notez-la, puis comparez.

### Deux parcours selon le temps disponible

| Séquence | Contenu | Complet | Court (planning 3 j) |
|---|---|---|---|
| 00 | Préparation du socle TaskFlow | 5 min | 5 min |
| 1 | Readiness et Service | 12 min | 10 min |
| 2 | Liveness et Startup | 12 min | 5 min *(liveness seule)* |
| 3 | Requests, limits, QoS, Pending | 15 min | 5 min *(Pending seul)* |
| 4 | OOMKilled et diagnostic | 10 min | 5 min |
| 5 | Cycle de vie et arrêt gracieux | 10 min | démo formateur |
| 6 | 🚨 Mission DevOps : 4 incidents | 15 min | 5 min *(incidents 1 et 3)* |
| 7 | 🏁 Défi final en autonomie | 10 min (évaluation) | travail personnel |

---

## 🧠 Le concept en 3 minutes

### Les trois sondes

```mermaid
flowchart LR
    K["kubelet<br/>(sur chaque nœud)"] -->|"1"| S["🚀 startupProbe<br/>a-t-il fini de démarrer ?"]
    S -->|"réussie : active les deux autres"| L["❤️ livenessProbe<br/>est-il encore vivant ?"]
    S -->|"réussie"| R["✅ readinessProbe<br/>peut-il servir des requêtes ?"]
    L -->|"échec"| L2["🔁 le conteneur est REDÉMARRÉ<br/>(le pod reste le même)"]
    R -->|"échec"| R2["🚫 le pod est RETIRÉ des endpoints du Service<br/>(aucun redémarrage)"]
    S -->|"échec après le délai"| L2
```

> 🏥 **Analogie** : la **startup** vérifie que le patient s'est **réveillé de l'anesthésie** ; la **liveness** qu'il a un **pouls**
> (sinon : réanimation = redémarrage) ; la **readiness** qu'il est **en état de recevoir des visites** (sinon : porte fermée, mais il reste là).

### Requests, limits et QoS

```mermaid
flowchart LR
    REQ["📋 requests = RÉSERVATION<br/>lue par le SCHEDULER<br/>pour choisir un nœud"] --> N["🖥️ Nœud"]
    LIM["🚧 limits = PLAFOND<br/>appliqué par le NOYAU (cgroups)<br/>CPU : ralentie · mémoire : OOMKilled"] --> N
```

| Classe QoS | Condition | Sous pression mémoire, le nœud… |
|---|---|---|
| **Guaranteed** | requests = limits, CPU **et** mémoire, pour chaque conteneur | l'expulse en **dernier** |
| **Burstable** | au moins une request ou limit, sans être Guaranteed | entre les deux |
| **BestEffort** | aucune request, aucune limit | l'expulse en **premier** |

---

## 00 · Préparer le socle TaskFlow — ⏱ 5 min

On déploie dans un namespace dédié `lab12` : PostgreSQL, Redis et un pod `client` qui servira à tester.

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab12 && cd ~/labs/lab12
cp ~/k8s-debutant/jour-3/LAB-12-Probes-Ressources/manifestes/*.yaml .
minikube image load taskflow-api:v1                 # l'image construite au jour 1
kubectl apply -f 00-socle.yaml
kubectl config set-context --current --namespace=lab12
kubectl get pods -w                                 # Ctrl+C quand db, cache et client sont 1/1
```

Une petite fonction pour afficher les **endpoints** d'un Service et leur état (on s'en servira tout le lab) :

```bash
ep() {
  kubectl get endpointslices -l kubernetes.io/service-name="$1" \
    -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}  ready={.conditions.ready}  terminating={.conditions.terminating}{"\n"}{end}'
}
```

> [!NOTE]
> On utilise les **EndpointSlices**, qui remplacent l'ancien objet `Endpoints` (marqué *deprecated* depuis Kubernetes 1.33 :
> `kubectl get endpoints` affiche désormais un avertissement).

---

## Séquence 1 · Readiness : « l'API répond 503 quand PostgreSQL redémarre » — ⏱ 12 min

### 🎯 Objectif
Relier la **readinessProbe** à la **disponibilité réelle** d'un Service.

### 🏢 Situation
L'API TaskFlow a besoin de PostgreSQL et de Redis. Quand la base redémarre, l'API ne peut plus servir correctement les requêtes.
On veut que Kubernetes **arrête de lui envoyer du trafic** pendant ce temps… sans la tuer.

### 🛠️ Manipulation (1/2) — déployer l'API avec une readinessProbe

**📄 Fichier : `01-api-readiness.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: api
  labels:
    app: api
spec:
  containers:
    - name: api
      image: taskflow-api:v1
      imagePullPolicy: IfNotPresent
      ports:
        - containerPort: 5000
      env:
        - { name: DB_HOST, value: "db" }          # nom du Service PostgreSQL
        - { name: DB_NAME, value: "taskflow" }
        - { name: REDIS_HOST, value: "cache" }    # nom du Service Redis
        - name: DB_USER
          valueFrom: { secretKeyRef: { name: db-secret, key: POSTGRES_USER } }
        - name: DB_PASSWORD
          valueFrom: { secretKeyRef: { name: db-secret, key: POSTGRES_PASSWORD } }
      readinessProbe:
        httpGet:
          path: /api/ready        # renvoie 200 si PostgreSQL ET Redis répondent, 503 sinon
          port: 5000
        periodSeconds: 5          # tester toutes les 5 s
        timeoutSeconds: 3         # la requête peut prendre jusqu'à 3 s
        failureThreshold: 2       # 2 échecs consécutifs → « non prêt »
---
apiVersion: v1
kind: Service
metadata:
  name: api
spec:
  selector:
    app: api                      # cible les pods portant ce label
  ports:
    - port: 5000
      targetPort: 5000
```

**🖥️ Terminal**

```bash
kubectl apply -f 01-api-readiness.yaml
kubectl get pod api -w                    # Ctrl+C quand READY = 1/1
ep api
kubectl exec client -- wget -qO- -T 3 http://api:5000/api/info ; echo
```

**✅ Résultat attendu**

```text
NAME   READY   STATUS    RESTARTS   AGE
api    1/1     Running   0          8s

10.244.2.14  ready=true  terminating=false
{"app":"taskflow-api","hostname":"api","uptime_s":9,"version":"v1","visits":1}
```

### 🔮 Prédiction

> On va **arrêter PostgreSQL**. Répondez avant de continuer :
> 1. Le pod `api` va-t-il être **redémarré** ? ……………
> 2. Son statut sera-t-il `Running`, `CrashLoopBackOff` ou autre ? Et la colonne `READY` ? ……………
> 3. Le pod `client` pourra-t-il encore joindre `http://api:5000` ? ……………

### 🛠️ Manipulation (2/2) — l'incident

**🖥️ Terminal 2** — observation en continu :

```bash
kubectl get pod api -w
```

**🖥️ Terminal 1** — on coupe la base :

```bash
kubectl scale deployment db --replicas=0
sleep 15
ep api
kubectl exec client -- wget -qO- -T 3 http://api:5000/api/info ; echo
kubectl describe pod api | grep -A6 Events
kubectl exec api -- python -c "import urllib.request as u; print(u.urlopen('http://localhost:5000/api/ready').read())"
```

**✅ Résultat attendu**

```text
# terminal 2
api    1/1     Running   0          2m
api    0/1     Running   0          2m10s        ← non prêt, mais PAS redémarré

# terminal 1
10.244.2.14  ready=false  terminating=false      ← toujours listé, mais marqué non prêt
wget: can't connect to remote host (10.96.x.x): Connection refused

Warning  Unhealthy  …  Readiness probe failed: HTTP probe failed with statuscode: 503

urllib.error.HTTPError: HTTP Error 503: SERVICE UNAVAILABLE
```

Rétablissez la base et observez le retour **automatique** :

```bash
kubectl scale deployment db --replicas=1
sleep 20
kubectl get pod api
ep api
kubectl exec client -- wget -qO- -T 3 http://api:5000/api/info ; echo
```

**✅ Résultat attendu** : `READY 1/1`, `ready=true`, la requête du client aboutit. **RESTARTS est resté à 0** pendant tout l'incident.

### 🔍 Analyse

1. Pourquoi l'adresse du pod est-elle marquée `ready=true` **uniquement** quand la readinessProbe réussit ?
2. Le client a reçu `Connection refused` : qui a refusé la connexion, le pod ou le Service ? *(Indice : kube-proxy.)*
3. Que se serait-il passé avec **deux** pods `api`, dont un seul en échec de readiness ?
4. Pourquoi serait-ce une **erreur** de tester PostgreSQL dans une **livenessProbe** ?

### 📌 À retenir
- Readiness en échec → **retrait du trafic**, pas de redémarrage.
- Le Service n'envoie du trafic qu'aux endpoints **`ready=true`**.
- La readiness teste les **dépendances** ; la liveness, **jamais**.

---

## Séquence 2 · Liveness et Startup : « l'API se fige » et « elle est tuée au démarrage » — ⏱ 12 min

### 🎯 Objectif
Comprendre le **redémarrage de conteneur** déclenché par la liveness, et la **protection des démarrages lents** par la startupProbe.

### 🏢 Situation
Un module de l'application se bloque parfois (*deadlock*) : le processus tourne mais ne répond plus. On simule ce comportement avec un petit script.

### 2A — La liveness

**📄 Fichier : `02-liveness.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: fige
spec:
  terminationGracePeriodSeconds: 5     # accélère le redémarrage (voir Analyse, question 4)
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          echo "$(date +%T) démarrage de l'application"
          touch /tmp/healthy
          sleep 20
          echo "$(date +%T) ⚠️ blocage simulé : l'application ne répond plus"
          rm /tmp/healthy
          sleep 3600
      livenessProbe:
        exec:
          command: ["cat", "/tmp/healthy"]   # succès tant que le fichier existe
        initialDelaySeconds: 5
        periodSeconds: 5
        failureThreshold: 2                  # 2 échecs → redémarrage
```

### 🔮 Prédiction

> 1. Vers quelle seconde le conteneur sera-t-il redémarré ? ……………
> 2. Après le redémarrage, le pod aura-t-il le **même nom** ? la **même IP** ? ……………
> 3. `kubectl logs fige` affichera-t-il le message « blocage simulé » ? ……………

**🖥️ Terminal**

```bash
kubectl apply -f 02-liveness.yaml
kubectl get pod fige -o wide          # notez le NOM et l'IP
kubectl get pod fige -w               # attendez RESTARTS = 1 (~40 s), puis Ctrl+C
```

Puis, **après le premier redémarrage** :

```bash
kubectl get pod fige -o wide          # même nom ? même IP ?
kubectl describe pod fige | grep -E -A4 "Last State"
kubectl describe pod fige | grep -E "Unhealthy|Killing"
kubectl logs fige                     # le conteneur ACTUEL
kubectl logs fige --previous          # le conteneur PRÉCÉDENT (celui qui a été tué)
```

**✅ Résultat attendu**

```text
NAME   READY   STATUS    RESTARTS      AGE   IP
fige   1/1     Running   1 (5s ago)    45s   10.244.1.9       ← même nom, même IP

    Last State:     Terminated
      Reason:       Error
      Exit Code:    137
Warning  Unhealthy  …  Liveness probe failed: cat: can't open '/tmp/healthy': No such file or directory
Normal   Killing    …  Container app failed liveness probe, will be restarted

# logs (actuel)
10:41:12 démarrage de l'application
# logs --previous
10:40:31 démarrage de l'application
10:40:51 ⚠️ blocage simulé : l'application ne répond plus
```

### 🔍 Analyse

1. Pourquoi le compteur `RESTARTS` augmente-t-il alors que le pod n'a jamais été supprimé ?
2. Pourquoi le pod conserve-t-il son **nom** et son **IP** ?
3. Quelle différence entre ce **redémarrage de conteneur** et la **recréation d'un pod** par un Deployment (LAB-09, LAB-14) ?
4. Code de sortie **137** = 128 + 9 (SIGKILL). Pourquoi le conteneur n'a-t-il pas quitté sur le SIGTERM ?
   *(Indice : `sh` est le processus n°1 du conteneur et n'a pas de gestionnaire de signal.)*

### 2B — La startupProbe : avec ou sans ?

L'application met **30 s** à charger son cache. La liveness (2 échecs × 5 s) la jugera morte au bout de 10 s.

**📄 Fichier : `03-startup.yaml`**

```yaml
# ❌ Version SANS startupProbe
apiVersion: v1
kind: Pod
metadata:
  name: lent-sans-startup
  labels: { demo: startup }
spec:
  terminationGracePeriodSeconds: 2
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          echo "$(date +%T) chargement du cache (30 s)…"
          sleep 30
          touch /tmp/started
          echo "$(date +%T) application prête"
          sleep 3600
      livenessProbe:
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 2
---
# ✅ Version AVEC startupProbe
apiVersion: v1
kind: Pod
metadata:
  name: lent-avec-startup
  labels: { demo: startup }
spec:
  terminationGracePeriodSeconds: 2
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          echo "$(date +%T) chargement du cache (30 s)…"
          sleep 30
          touch /tmp/started
          echo "$(date +%T) application prête"
          sleep 3600
      startupProbe:                      # jusqu'à 12 × 5 s = 60 s pour démarrer
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 12
      livenessProbe:                     # ne commence QU'APRÈS la réussite de la startupProbe
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 2
```

### 🔮 Prédiction

> Dans 90 secondes, combien de `RESTARTS` pour chacun des deux pods ? Lequel sera `1/1` ? ……………

**🖥️ Terminal**

```bash
kubectl apply -f 03-startup.yaml
kubectl get pods -l demo=startup -w        # observez 90 s, puis Ctrl+C
```

**✅ Résultat attendu**

```text
NAME                READY   STATUS             RESTARTS      AGE
lent-avec-startup   1/1     Running            0             90s
lent-sans-startup   0/1     CrashLoopBackOff   4 (15s ago)   90s
```

Le pod sans startupProbe ne finit **jamais** de démarrer : il est tué toutes les ~10 s, puis Kubernetes espace les tentatives
(*back-off* : 10 s, 20 s, 40 s… jusqu'à 5 min) → `CrashLoopBackOff`.

### 📌 À retenir
- Liveness en échec → **redémarrage du conteneur** dans le **même pod** (même nom, même IP) ; `logs --previous` montre le conteneur tué.
- La startupProbe **suspend** liveness et readiness pendant le démarrage.
- `CrashLoopBackOff` n'est pas toujours un bug de l'application : ce peut être une sonde mal réglée.

```bash
kubectl delete -f 02-liveness.yaml -f 03-startup.yaml
```

---

## Séquence 3 · Requests, limits, QoS : « un nouveau pod reste Pending » — ⏱ 15 min

### 🎯 Objectif
Comprendre que les **requests** servent au **scheduler**, les **limits** au **noyau**, et que leur combinaison donne la **classe QoS**.

### 🏢 Situation
Un développeur a déployé un service de rapports « gourmand » : son pod ne démarre jamais.

### 3A — Le pod impossible

**📄 Fichier : `04-pod-impossible.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-impossible
spec:
  containers:
    - name: app
      image: nginx:1.27-alpine
      resources:
        requests:
          memory: 10Gi       # chaque nœud Minikube n'a que ~2 Gi
```

### 🔮 Prédiction

> Le pod va-t-il : (a) démarrer puis être tué par manque de mémoire, (b) rester en attente, (c) être refusé par `kubectl apply` ? ……………

**🖥️ Terminal**

```bash
kubectl apply -f 04-pod-impossible.yaml
kubectl get pod pod-impossible
kubectl describe pod pod-impossible | grep -A3 Events
kubectl get nodes -o custom-columns=NOEUD:.metadata.name,RAM_ALLOUABLE:.status.allocatable.memory
```

**✅ Résultat attendu**

```text
NAME             READY   STATUS    RESTARTS   AGE
pod-impossible   0/1     Pending   0          10s

Warning  FailedScheduling  …  0/3 nodes are available: 3 Insufficient memory. preemption: 0/3 nodes are available: 3 No preemption victims found for incoming pod.

NOEUD          RAM_ALLOUABLE
minikube       1940036Ki
minikube-m02   1940036Ki
minikube-m03   1940036Ki
```

Corrigez : les resources d'un pod ne se modifient pas avec `apply` → on supprime et on recrée.

```bash
sed -i 's/memory: 10Gi .*/memory: 128Mi/' 04-pod-impossible.yaml
kubectl delete pod pod-impossible
kubectl apply -f 04-pod-impossible.yaml
kubectl get pod pod-impossible
```

**✅ Résultat attendu** : `Running`.

### 3B — Les trois classes QoS

**📄 Fichier : `05-qos.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: qos-besteffort
  labels: { demo: qos }
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine           # aucune ressource déclarée
---
apiVersion: v1
kind: Pod
metadata:
  name: qos-burstable
  labels: { demo: qos }
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
      resources:
        requests: { cpu: 100m, memory: 64Mi }   # réservé
        limits:   { cpu: 500m, memory: 128Mi }  # plafond plus haut
---
apiVersion: v1
kind: Pod
metadata:
  name: qos-guaranteed
  labels: { demo: qos }
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
      resources:
        requests: { cpu: 200m, memory: 128Mi }  # requests…
        limits:   { cpu: 200m, memory: 128Mi }  # … = limits
```

### 🔮 Prédiction

> Si le nœud manque de mémoire, dans quel **ordre** ces trois pods risquent-ils d'être expulsés ? ……………

**🖥️ Terminal**

```bash
kubectl apply -f 05-qos.yaml
kubectl get pods -l demo=qos -o custom-columns=NOM:.metadata.name,QOS:.status.qosClass,NOEUD:.spec.nodeName
NODE=$(kubectl get pod qos-guaranteed -o jsonpath='{.spec.nodeName}')
kubectl describe node $NODE | grep -A8 "Allocated resources"
kubectl top pods -l demo=qos
```

**✅ Résultat attendu**

```text
NOM              QOS          NOEUD
qos-besteffort   BestEffort   minikube-m03
qos-burstable    Burstable    minikube-m02
qos-guaranteed   Guaranteed   minikube

  Resource           Requests     Limits
  cpu                1050m (52%)  700m (35%)
  memory             398Mi (21%)  468Mi (24%)

NAME             CPU(cores)   MEMORY(bytes)
qos-besteffort   0m           3Mi
...
```

### 🔍 Analyse

1. Pourquoi le pod impossible reste-t-il `Pending` au lieu de démarrer ? Quel composant prend la décision ?
2. Que signifie `Insufficient memory` : la mémoire **consommée** ou la mémoire **réservée** du nœud ?
3. `Allocated resources` et `kubectl top` montrent-ils la même chose ? Pourquoi les chiffres diffèrent-ils ?
4. Quelle classe QoS choisiriez-vous pour PostgreSQL ? pour un traitement par lots non urgent ?

> [!NOTE]
> Sous pression mémoire, le kubelet classe les pods à expulser selon : 1) leur consommation **dépasse-t-elle** leurs requests ?
> 2) leur **priorité** ; 3) l'écart entre consommation et requests. En pratique, un BestEffort part avant un Burstable, et un Guaranteed en dernier.

### 📌 À retenir
- **requests** → décision du **scheduler** (placement) ; trop élevées → `Pending` + `Insufficient …`.
- **limits** → appliquées par le **noyau** : CPU ralentie, mémoire → **OOMKilled** (séquence 4).
- QoS : **Guaranteed** > **Burstable** > **BestEffort**.

```bash
kubectl delete -f 04-pod-impossible.yaml -f 05-qos.yaml
```

---

## Séquence 4 · OOMKilled : « un pod est tué sans raison apparente » — ⏱ 10 min

### 🎯 Objectif
Reconnaître un **OOMKilled** et savoir le **prouver** (statut, code de sortie, `describe`).

### 🏢 Situation
Un traitement d'export charge des données en mémoire de façon progressive. Sa limite est de 64 Mi.

**📄 Fichier : `06-pod-oom.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: gourmand
spec:
  restartPolicy: Never                   # pour observer UN SEUL arrêt
  containers:
    - name: app
      image: python:3.12-alpine
      command: ["python", "-u", "-c"]    # -u : affichage immédiat des print()
      args:
        - |
          import time
          blocs = []
          while True:
              blocs.append(bytearray(1024 * 1024))   # +1 Mo réellement alloué
              print(f"{len(blocs)} Mo alloués")
              time.sleep(0.05)
      resources:
        requests: { memory: 32Mi }
        limits:   { memory: 64Mi }
```

### 🔮 Prédiction

> 1. Le dernier message affiché sera-t-il « 64 Mo alloués », plus, ou moins ? Pourquoi ? ……………
> 2. Quel code de sortie attendez-vous ? *(Souvenez-vous du LAB-02.)* ……………

**🖥️ Terminal**

```bash
kubectl apply -f 06-pod-oom.yaml
kubectl get pod gourmand -w                 # Ctrl+C quand le statut ne bouge plus
kubectl logs gourmand | tail -3
kubectl describe pod gourmand | grep -A5 "State:"
kubectl get pod gourmand -o jsonpath='{.status.containerStatuses[0].state.terminated.reason}{"\n"}'
```

**✅ Résultat attendu**

```text
NAME       READY   STATUS              RESTARTS   AGE
gourmand   0/1     ContainerCreating   0          1s
gourmand   1/1     Running             0          3s
gourmand   0/1     OOMKilled           0          6s

52 Mo alloués
53 Mo alloués
54 Mo alloués

    State:          Terminated
      Reason:       OOMKilled
      Exit Code:    137
OOMKilled
```

### 🔍 Analyse

1. Pourquoi le processus est-il tué **avant** 64 Mo de données ?
2. Le message `OOMKilled` n'apparaît pas dans les **logs** de l'application. Pourquoi ? Où le trouve-t-on ?
3. Dans un **Deployment** (`restartPolicy: Always`), quel statut verriez-vous après plusieurs arrêts ? Comment reconnaître alors un OOM ?
4. Deux corrections sont possibles : lesquelles ? Laquelle choisir, et comment décider ?

> [!TIP]
> Au LAB-02, on avait provoqué le même phénomène avec `tail /dev/zero`. Ici, le script Python rend la montée en mémoire **visible**
> et **contrôlée** (1 Mo toutes les 50 ms).

### 📌 À retenir
- Dépasser la **limite mémoire** → le noyau tue le processus : `OOMKilled`, **code 137**.
- Preuve : `describe` (State / Last State) ou `jsonpath …terminated.reason`, pas les logs.
- Dans un Deployment : `CrashLoopBackOff` + `Last State: OOMKilled`.

```bash
kubectl delete -f 06-pod-oom.yaml
```

---

## Séquence 5 · Cycle de vie : « des requêtes sont perdues pendant les mises à jour » — ⏱ 10 min

### 🎯 Objectif
Observer la **séquence de terminaison** d'un pod et configurer un **arrêt gracieux**.

### 🏢 Situation
À chaque mise à jour, Kubernetes supprime les anciens pods. Si l'application s'arrête net, les requêtes en cours sont perdues.

```mermaid
sequenceDiagram
    participant U as kubectl delete
    participant K as Kubernetes
    participant E as Endpoints du Service
    participant C as Conteneur
    U->>K: suppression demandée (le délai de grâce démarre)
    par en parallèle
        K->>E: pod marqué terminating → retiré du trafic
    and
        K->>C: 1️⃣ exécution du hook preStop
    end
    K->>C: 2️⃣ SIGTERM (« termine proprement »)
    Note over C: 3️⃣ l'application finit ses requêtes et quitte
    K-->>C: ⏱️ si toujours vivant à la fin du délai de grâce : SIGKILL
```

> [!WARNING]
> Le retrait des endpoints et le hook `preStop` se déroulent **en parallèle** : rien ne garantit que les répartiteurs de charge
> aient fini de retirer le pod quand l'application reçoit SIGTERM. C'est pourquoi on ajoute souvent un court `sleep` dans le `preStop`.

**📄 Fichier : `07-arret-gracieux.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: gracieux
  labels: { app: gracieux }
spec:
  terminationGracePeriodSeconds: 20      # délai total accordé avant SIGKILL
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          # Gestionnaire de SIGTERM : on simule 5 s de requêtes à terminer
          trap 'echo "$(date +%T) 2️⃣ SIGTERM reçu : je termine les requêtes en cours (5 s)…"; sleep 5; echo "$(date +%T) 3️⃣ arrêt propre ✅"; exit 0' TERM
          echo "$(date +%T) application démarrée"
          while true; do sleep 1; done
      lifecycle:
        preStop:
          exec:
            # /proc/1/fd/1 = la sortie standard du processus principal → visible dans kubectl logs
            command: ["sh", "-c", "echo \"$(date +%T) 1️⃣ preStop : pause de 3 s pour laisser le trafic se retirer\" > /proc/1/fd/1; sleep 3"]
      readinessProbe:
        exec: { command: ["true"] }      # toujours prêt : pour voir l'endpoint passer de ready à terminating
        periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: gracieux
spec:
  selector: { app: gracieux }
  ports:
    - port: 80
      targetPort: 80
```

### 🔮 Prédiction

> 1. Dans quel **ordre** apparaîtront les messages 1️⃣, 2️⃣ et 3️⃣ ? ……………
> 2. Combien de temps prendra `kubectl delete` : ~0 s, ~8 s ou 20 s ? ……………

**🖥️ Terminal 1**

```bash
kubectl apply -f 07-arret-gracieux.yaml
kubectl wait --for=condition=Ready pod/gracieux
ep gracieux
```

**🖥️ Terminal 2** — les logs en direct :

```bash
kubectl logs -f gracieux
```

**🖥️ Terminal 3** — l'endpoint en direct :

```bash
kubectl get endpointslices -l kubernetes.io/service-name=gracieux -w \
  -o jsonpath='{range .endpoints[*]}{.addresses[0]} ready={.conditions.ready} terminating={.conditions.terminating}{"\n"}{end}'
```

**🖥️ Terminal 1** — la suppression (comme lors d'une mise à jour) :

```bash
time kubectl delete pod gracieux
```

**✅ Résultat attendu**

```text
# terminal 2 (logs)
10:52:00 application démarrée
10:52:31 1️⃣ preStop : pause de 3 s pour laisser le trafic se retirer
10:52:34 2️⃣ SIGTERM reçu : je termine les requêtes en cours (5 s)…
10:52:39 3️⃣ arrêt propre ✅

# terminal 3 (endpoint)
10.244.1.12 ready=true terminating=false
10.244.1.12 ready=false terminating=true      ← retiré du trafic dès le début de la suppression

# terminal 1
pod "gracieux" deleted
real    0m9.4s
```

### Variante : un délai de grâce trop court

Remplacez `terminationGracePeriodSeconds: 20` par **`4`**, réappliquez, et recommencez (terminaux 2 et 1).

```bash
sed -i 's/terminationGracePeriodSeconds: 20 .*/terminationGracePeriodSeconds: 4/' 07-arret-gracieux.yaml
kubectl apply -f 07-arret-gracieux.yaml && kubectl wait --for=condition=Ready pod/gracieux
# terminal 2 : kubectl logs -f gracieux
time kubectl delete pod gracieux
```

**✅ Résultat attendu** : `1️⃣` puis `2️⃣`… et **jamais** `3️⃣`. Suppression en ~4 s : le conteneur a été **tué** (SIGKILL)
au milieu de ses requêtes.

### 🔍 Analyse

1. Le délai de grâce est-il compté **après** le preStop, ou **inclut-il** le preStop ? Justifiez avec la variante.
2. Pourquoi l'endpoint passe-t-il à `terminating=true` **avant** la fin de l'arrêt ?
3. Que faut-il vérifier dans le **code** de l'application pour que l'arrêt soit vraiment gracieux ?

### 📌 À retenir
- Ordre : suppression → (retrait des endpoints ∥ **preStop**) → **SIGTERM** → … → **SIGKILL** à la fin du délai de grâce.
- `terminationGracePeriodSeconds` couvre **preStop + arrêt** de l'application.
- L'application doit **gérer SIGTERM** ; le `sleep` du preStop absorbe le délai de propagation du retrait.

```bash
kubectl delete -f 07-arret-gracieux.yaml --ignore-not-found
```

---

## Séquence 6 · 🚨 Mission DevOps — 4 incidents à résoudre — ⏱ 15 min

### 🏢 Situation

> 🎫 *L'équipe de développement a livré quatre nouveaux composants. Le support signale :*
> - **Incident 1** — `mission-api` : « l'API ne répond à aucune requête, pourtant le pod est *Running*. »
> - **Incident 2** — `mission-web` : « le site redémarre sans arrêt. »
> - **Incident 3** — `mission-export` : « l'export plante systématiquement. »
> - **Incident 4** — `mission-paiement` : « à chaque mise à jour, des transactions en cours sont perdues. »

```bash
kubectl apply -f 08-mission.yaml
```

> [!WARNING]
> Ne lisez **pas** `08-mission.yaml` avant d'avoir observé les symptômes : en production, on part toujours de **ce que l'on voit**.

### La démarche imposée (pour **chaque** incident)

| Étape | Question | Outils |
|---|---|---|
| 1. Observer | Quel est le symptôme exact ? | `kubectl get pods`, `ep <service>` |
| 2. Diagnostiquer | Que disent Kubernetes et l'application ? | `describe` (Events, Last State), `logs [--previous]`, `get events` |
| 3. Expliquer | Quelle est la **cause** ? | votre raisonnement |
| 4. Corriger | Quelle modification, **sur quel champ** ? | `kubectl edit`, `kubectl patch`, ou le fichier + `apply` |
| 5. Vérifier | Le symptôme a-t-il disparu ? | les mêmes commandes qu'à l'étape 1 |

### Feuille d'incident (à remplir)

| Incident | 1. Symptôme | 2. Commande décisive | 3. Cause | 4. Correction | 5. Preuve de résolution |
|---|---|---|---|---|---|
| 1 `mission-api` | | | | | |
| 2 `mission-web` | | | | | |
| 3 `mission-export` | | | | | |
| 4 `mission-paiement` | | | | | |

> [!TIP]
> Pour l'incident 4, simulez une mise à jour **pendant** que vous suivez les logs de l'ancien pod :
> terminal 2 : `kubectl logs -f deployment/mission-paiement` · terminal 1 : `kubectl rollout restart deployment/mission-paiement`.

> [!TIP]
> `export KUBE_EDITOR=nano` pour utiliser nano avec `kubectl edit`.

---

## Séquence 7 · 🏁 Défi final en autonomie — ⏱ 10 min (évalué, sans aide)

Écrivez **seul(e)** le fichier `defi-api.yaml` : un **Deployment** `api-prod` de l'image `taskflow-api:v1` (même configuration
d'environnement que la séquence 1) qui respecte ce cahier des charges :

1. **2 replicas**, classe QoS **Guaranteed** avec 250m de CPU et 256 Mi de mémoire ;
2. l'application peut mettre **jusqu'à 60 s** à démarrer sans être tuée ;
3. elle est **redémarrée** si `/api/health` ne répond plus ;
4. elle est **retirée du trafic** si `/api/ready` échoue ;
5. à l'arrêt, elle dispose de **5 s** pour se retirer du trafic avant SIGTERM, et de **30 s** au total.

Puis **prouvez** chaque point avec une commande (`qosClass`, `describe`, `ep`…). Livrable : le fichier + vos 5 commandes de preuve.

---

## 🧹 Nettoyage

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace lab12
```

---

## 🧾 Fiche de synthèse — les commandes du diagnostic

| Je veux… | Commande |
|---|---|
| voir l'état des pods (READY, STATUS, RESTARTS) | `kubectl get pods [-o wide] [-w]` |
| lire les événements d'un pod (sondes, scheduling, kill) | `kubectl describe pod <pod>` → section *Events* |
| lire les événements du namespace | `kubectl get events --sort-by=.lastTimestamp` |
| savoir pourquoi le conteneur précédent s'est arrêté | `kubectl describe pod <pod>` → *Last State* (Reason, Exit Code) |
| lire les logs du conteneur actuel / précédent | `kubectl logs <pod>` / `kubectl logs <pod> --previous` |
| savoir si un Service a des pods prêts | `kubectl get endpointslices -l kubernetes.io/service-name=<svc>` |
| voir la classe QoS | `kubectl get pod <pod> -o jsonpath='{.status.qosClass}'` |
| voir la consommation réelle | `kubectl top pods` |
| voir les réservations d'un nœud | `kubectl describe node <nœud>` → *Allocated resources* |
| tester depuis l'intérieur du cluster | `kubectl exec client -- wget -qO- -T 3 http://<svc>:<port>/…` |

| Symptôme | Cause la plus probable |
|---|---|
| `Running` mais `0/1` | readinessProbe en échec (dépendance, chemin, port) |
| `RESTARTS` qui augmente, `Last State: Error`, code 137 | livenessProbe en échec |
| `CrashLoopBackOff` au démarrage, application lente | startupProbe absente ou trop courte |
| `Pending` + `Insufficient memory/cpu` | requests trop élevées |
| `OOMKilled`, code 137 | limite mémoire dépassée |
| logs coupés net à l'arrêt | délai de grâce trop court ou SIGTERM non géré |

---

## 📊 Grille d'évaluation du lab (/20)

| Critère | Où l'observer | Points |
|---|---|---|
| Compréhension des sondes (readiness / liveness / startup) | séquences 1–2 : prédictions et analyses | 3 |
| Configuration des ressources (requests, limits, Pending) | séquence 3 | 3 |
| Compréhension QoS et OOMKilled | séquences 3–4 | 3 |
| Cycle de vie et arrêt gracieux | séquence 5 | 2 |
| Diagnostic des incidents (démarche en 5 étapes) | séquence 6 : feuille d'incident | 4 |
| Justification et interprétation des résultats | analyses écrites / orales | 3 |
| Autonomie et bonnes pratiques | séquence 7 (défi final) | 2 |
| **Total** | | **20** |

---

## 📝 À retenir

- **Readiness** → trafic (endpoints) · **Liveness** → redémarrage du conteneur · **Startup** → protège le démarrage.
- **requests** → scheduler (`Pending`) · **limits** → noyau (CPU ralentie, mémoire `OOMKilled` 137) · QoS en découle.
- Arrêt : (retrait des endpoints ∥ preStop) → SIGTERM → délai de grâce → SIGKILL.
- Diagnostiquer = **observer → describe/logs → expliquer → corriger → vérifier**.

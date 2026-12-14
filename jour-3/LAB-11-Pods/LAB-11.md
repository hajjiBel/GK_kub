<h1 align="center">LAB 11 — Les Pods en YAML : créer, organiser, déboguer</h1>

<p align="center"><em>Le Pod est la brique de base de Kubernetes. Décrivez-le en YAML, étiquetez-le pour l'organiser, et apprenez à lire ses pannes.</em></p>

<p align="center"><b>Belgacem Hajji</b> · Consultant-formateur DevOps &amp; Cloud</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- écrire le **manifeste YAML** d'un Pod et l'appliquer avec `kubectl apply` ;
- organiser des objets avec des **labels**, des **sélecteurs** et des **annotations** ;
- créer un Pod **multi-conteneurs** (sidecar) et un **initContainer** ;
- diagnostiquer les trois pannes les plus fréquentes : `Pending`, `ImagePullBackOff`, `CrashLoopBackOff`.

---

## 1. Mise en situation

Pour déployer TaskFlow sur Kubernetes, l'équipe veut abandonner les commandes impératives (`kubectl run`) au profit
de **fichiers YAML** versionnés dans Git. Elle a aussi besoin d'une règle d'étiquetage commune (application,
environnement, couche) et de savoir réagir aux premiers Pods en échec.

| Besoin | Mécanisme Kubernetes |
|---|---|
| Une description versionnée et relue | manifeste YAML + `kubectl apply` |
| Retrouver et manipuler des groupes d'objets | labels et sélecteurs |
| Ajouter un collecteur de journaux à une application | Pod multi-conteneurs (sidecar) |
| Préparer des fichiers avant le démarrage | initContainer |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube démarré, contexte `minikube`, namespace `default`. Travaillez dans `~/labs/lab11` :
`cp ~/Kub_participant/jour-3/LAB-11-Pods/manifestes/*.yaml ~/labs/lab11/`.

---

## 2. Notions théoriques

### 2.1 Le Pod

Kubernetes ne lance jamais un conteneur seul : il lance des **Pods**. Un Pod est une enveloppe autour d'un ou plusieurs
conteneurs qui partagent **la même adresse IP** (ils se parlent par `localhost`) et peuvent partager des **volumes**.
Dans la grande majorité des cas, un Pod contient un seul conteneur.

![Un Pod à deux conteneurs](img/lab11-pod.svg)

> [!NOTE]
> C'est le principe vu au LAB 02 (exercice E1) : deux conteneurs qui partagent un namespace réseau.

### 2.2 Le manifeste YAML

Tout objet Kubernetes se décrit avec quatre rubriques.

| Rubrique | Question | Exemple |
|---|---|---|
| `apiVersion` | quelle version de l'API ? | `v1`, `apps/v1` |
| `kind` | quel type d'objet ? | `Pod`, `Deployment` |
| `metadata` | quel nom ? quels labels ? | `name: web`, `labels: {app: web}` |
| `spec` | quel **état voulu** ? | les conteneurs, leurs images, leurs ports |

`kubectl apply -f fichier.yaml` crée l'objet s'il n'existe pas, ou le **met à jour** s'il existe.

### 2.3 Labels, sélecteurs et annotations

Les objets ne se relient pas par leur nom, mais par leurs **labels** : un Deployment, un ReplicaSet ou un Service
**sélectionne** les Pods dont les labels correspondent à son sélecteur.

![Les objets se relient par les labels](img/lab11-labels.svg)

| | Labels | Annotations |
|---|---|---|
| Rôle | identifier et **sélectionner** | **documenter**, informer des outils |
| Utilisés par les sélecteurs | ✅ oui | ❌ non |
| Exemples | `app: taskflow`, `env: prod`, `tier: back` | `owner: equipe-web`, `description: …` |

### 2.4 Lire les pannes d'un Pod

La colonne `STATUS` de `kubectl get pods` oriente le diagnostic vers la bonne commande.

![Du statut à la commande de diagnostic](img/lab11-diagnostic.svg)

---

## 3. Énoncé

1. Écrivez et appliquez le manifeste d'un Pod nginx étiqueté.
2. Modifiez-le avec `apply` et identifiez les champs non modifiables.
3. Créez quatre Pods étiquetés et sélectionnez-les de plusieurs façons.
4. Créez un Pod à deux conteneurs qui partagent un volume.
5. Préparez une page web avec un initContainer.
6. Diagnostiquez et corrigez trois Pods en panne.

---

## 4. Réalisation pas à pas

### Étape 1 — Mon premier Pod en YAML

Le manifeste décrit un Pod `web` avec deux labels (`app`, `env`), une annotation et un conteneur nginx. Le YAML est
sensible à l'**indentation** : deux espaces par niveau, jamais de tabulation ; le tiret `-` marque un élément de liste.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-web.yaml`](manifestes/pod-web.yaml)

```yaml
# Premier Pod écrit en YAML : un conteneur Nginx, avec des labels et une annotation.
# Tout manifeste comporte quatre parties : apiVersion, kind, metadata et spec.

apiVersion: v1
kind: Pod

metadata:
  name: web
  # Labels : étiquettes clé/valeur utilisées par les sélecteurs (Services, ReplicaSets…).
  labels:
    app: web
    env: dev
  # Annotations : informations libres pour les humains et les outils, non sélectionnables.
  annotations:
    description: "Mon premier pod écrit en YAML"

# spec décrit l'état voulu : ici, le conteneur à exécuter.
spec:
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      ports:
        # Documente le port d'écoute ; ne l'ouvre pas et ne le publie pas.
        - containerPort: 80
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Préparer le dossier du lab et copier les manifestes
mkdir -p ~/labs/lab11 && cd ~/labs/lab11
cp ~/Kub_participant/jour-3/LAB-11-Pods/manifestes/*.yaml .

# 2. Créer le Pod à partir de son manifeste
kubectl apply -f pod-web.yaml

# 3. Afficher le Pod avec ses labels
kubectl get pods --show-labels

# 4. Extraire le nom, le nœud, l'IP, les labels et les annotations
kubectl describe pod web | grep -E "^(Name|Node|IP|Labels|Annotations):"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
pod/web created
NAME   READY   STATUS    RESTARTS   AGE   LABELS
web    1/1     Running   0          5s    app=web,env=dev
Name:         web
Node:         minikube-m02/192.168.49.3
Labels:       app=web
Annotations:  description: Mon premier pod écrit en YAML
IP:           10.244.1.7
```

> [!TIP]
> `kubectl apply --dry-run=server -f fichier.yaml` fait valider le fichier par l'API sans rien créer.

### Étape 2 — `apply` : modifier un objet existant

`apply` compare le fichier et l'objet existant, et n'envoie que les différences. Mais la plupart des champs d'un Pod
sont **immuables** : un Pod n'est pas fait pour être modifié, il est fait pour être **remplacé**.

> [!IMPORTANT]
> 🔮 **Prédiction** — On change le label `env` en `test`, puis le `containerPort` en `8080`. Les deux modifications
> seront-elles acceptées ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Changer le label env, puis appliquer
sed -i 's/env: dev/env: test/' pod-web.yaml
kubectl apply -f pod-web.yaml

# 2. Changer le containerPort, puis appliquer
sed -i 's/containerPort: 80$/containerPort: 8080/' pod-web.yaml
kubectl apply -f pod-web.yaml
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
pod/web configured
The Pod "web" is invalid: spec: Forbidden: pod updates may not change fields other than `spec.containers[*].image`, …
```

🔍 **Lecture du résultat**

- ✅ Le label (dans `metadata`) est modifiable.
- ❌ Le port (dans `spec`) ne l'est pas : il faudrait supprimer et recréer le Pod. C'est le travail des
  **Deployments** (LAB 14), qui recréent les Pods pour vous.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Rétablir le port 80 dans le manifeste
sed -i 's/containerPort: 8080$/containerPort: 80/' pod-web.yaml

# Supprimer le Pod
kubectl delete pod web
```

### Étape 3 — Labels et sélecteurs

Quatre Pods, décrits dans **un seul fichier** (documents séparés par `---`), portent trois labels : application,
couche (`tier`) et environnement. Les **sélecteurs** (`-l`) permettent ensuite de filtrer par égalité, différence ou
appartenance à un ensemble, et d'agir sur un groupe entier.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pods-labels.yaml`](manifestes/pods-labels.yaml)

```yaml
# Quatre Pods d'une même application « shop », étiquetés selon deux axes :
# le rôle (tier : front ou back) et l'environnement (env : dev ou prod).
# Ils servent à s'entraîner aux sélecteurs, par exemple : -l tier=front,env=prod

# Pods de la partie front : Nginx.
apiVersion: v1
kind: Pod
metadata:
  name: front-dev
  # Forme compacte du YAML : { clé: valeur, … } sur une seule ligne.
  labels: { app: shop, tier: front, env: dev }
spec:
  containers: [{ name: c, image: nginx:1.27-alpine }]
---
apiVersion: v1
kind: Pod
metadata:
  name: front-prod
  labels: { app: shop, tier: front, env: prod }
spec:
  containers: [{ name: c, image: nginx:1.27-alpine }]
---
# Pods de la partie back : Redis.
apiVersion: v1
kind: Pod
metadata:
  name: back-dev
  labels: { app: shop, tier: back, env: dev }
spec:
  containers: [{ name: c, image: redis:7-alpine }]
---
apiVersion: v1
kind: Pod
metadata:
  name: back-prod
  labels: { app: shop, tier: back, env: prod }
spec:
  containers: [{ name: c, image: redis:7-alpine }]
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer les quatre Pods
kubectl apply -f pods-labels.yaml

# 2. Afficher les labels tier et env en colonnes
kubectl get pods -L tier,env

# 3. Filtrer par égalité
kubectl get pods -l env=prod

# 4. Combiner deux conditions (ET logique)
kubectl get pods -l tier=front,env=dev

# 5. Filtrer sur un ensemble de valeurs
kubectl get pods -l 'env in (dev,test)'

# 6. Ajouter un label, puis une annotation
kubectl label pod front-dev version=v1
kubectl annotate pod back-prod owner="equipe-data"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME         READY   STATUS    AGE   TIER    ENV
back-dev     1/1     Running   8s    back    dev
back-prod    1/1     Running   8s    back    prod
front-dev    1/1     Running   8s    front   dev
front-prod   1/1     Running   8s    front   prod
NAME         READY   STATUS    RESTARTS   AGE
back-prod    1/1     Running   0          9s
front-prod   1/1     Running   0          9s
NAME        READY   STATUS    RESTARTS   AGE
front-dev   1/1     Running   0          9s
…
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Que supprimera exactement `kubectl delete pods -l env=dev` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer les Pods sélectionnés par env=dev, puis lister les Pods
kubectl delete pods -l env=dev
kubectl get pods

# Supprimer les Pods restants du fichier
kubectl delete -f pods-labels.yaml --ignore-not-found
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
pod "back-dev" deleted
pod "front-dev" deleted
NAME         READY   STATUS    RESTARTS   AGE
back-prod    1/1     Running   0          40s
front-prod   1/1     Running   0          40s
```

> [!CAUTION]
> Une commande `delete -l` agit sur **tous** les objets qui correspondent : vérifiez d'abord avec `get -l`.

### Étape 4 — Un Pod multi-conteneurs (sidecar)

Le pattern **sidecar** ajoute à l'application un conteneur auxiliaire dans le même Pod. Ici, nginx écrit son journal
d'accès dans un volume `emptyDir` (un dossier vide créé avec le Pod) ; le sidecar lit ce journal et l'affiche. Comme
les deux conteneurs partagent le réseau, le sidecar joint nginx par `localhost`.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-sidecar.yaml`](manifestes/pod-sidecar.yaml)

```yaml
# Pod composé de deux conteneurs : Nginx et Sidecar.
# Les deux conteneurs partagent un volume pour accéder aux journaux Web.

apiVersion: v1
kind: Pod

metadata:
  name: web-sidecar

spec:
  # Volume temporaire partagé entre les conteneurs.
  # Son contenu est conservé pendant toute la durée de vie du Pod.
  volumes:
    - name: logs
      emptyDir: {}

  containers:
    # Conteneur principal : héberge le serveur Web Nginx.
    - name: nginx
      image: nginx:1.27-alpine
      volumeMounts:
        # Nginx écrit ses journaux dans le volume partagé.
        - name: logs
          mountPath: /var/log/nginx

    # Conteneur auxiliaire : surveille les journaux de Nginx.
    - name: sidecar
      image: busybox:1.36

      # Crée le fichier de journalisation puis affiche son contenu en continu.
      command: ["sh", "-c", "touch /logs/access.log; tail -f /logs/access.log"]

      volumeMounts:
        # Le même volume est monté ici sous /logs.
        # Les fichiers sont donc accessibles aux deux conteneurs.
        - name: logs
          mountPath: /logs
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Que vaudra la colonne `READY` de ce Pod ? Où apparaîtront les requêtes envoyées à nginx ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Pod à deux conteneurs et attendre qu'il soit prêt
kubectl apply -f pod-sidecar.yaml
kubectl wait --for=condition=Ready pod/web-sidecar

# 2. Afficher la colonne READY
kubectl get pod web-sidecar

# 3. Envoyer deux requêtes à nginx depuis le sidecar : page existante, puis absente
kubectl exec web-sidecar -c sidecar -- wget -qO- http://localhost:80 > /dev/null
kubectl exec web-sidecar -c sidecar -- wget -qO- http://localhost:80/absente 2>/dev/null

# 4. Lire les journaux du conteneur sidecar
kubectl logs web-sidecar -c sidecar
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME          READY   STATUS    RESTARTS   AGE
web-sidecar   2/2     Running   0          8s
127.0.0.1 - - [04/Dec/2026:10:12:01 +0000] "GET / HTTP/1.1" 200 615 "-" "Wget" "-"
127.0.0.1 - - [04/Dec/2026:10:12:03 +0000] "GET /absente HTTP/1.1" 404 153 "-" "Wget" "-"
```

🔍 **Lecture du résultat**

- ✅ `2/2` : deux conteneurs prêts dans le même Pod.
- ✅ Les requêtes envoyées à nginx apparaissent dans les journaux **du sidecar** : le volume est partagé.

> [!TIP]
> Dans un Pod à plusieurs conteneurs, précisez toujours le conteneur avec `-c <nom>` pour `logs` et `exec`.

### Étape 5 — Préparer un Pod avec un initContainer

Un **initContainer** s'exécute **jusqu'au bout, avant** les conteneurs principaux ; s'il échoue, l'application ne
démarre pas. On l'utilise pour préparer des fichiers ou attendre une dépendance. Ici, il écrit la page d'accueil dans un
volume que nginx sert ensuite.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-init.yaml`](manifestes/pod-init.yaml)

```yaml
# Pod avec un initContainer : il prépare la page Web AVANT le démarrage de Nginx.
# Les deux conteneurs se transmettent le fichier par un volume partagé.

apiVersion: v1
kind: Pod

metadata:
  name: web-init

spec:
  # Volume temporaire partagé, créé avec le Pod.
  volumes:
    - name: html
      emptyDir: {}

  # Exécutés AVANT les conteneurs principaux, un par un et dans l'ordre.
  # Chacun doit se terminer avec succès pour que la suite démarre.
  initContainers:
    - name: prepare
      image: busybox:1.36
      # Attend 5 s (le temps d'observer l'état Init:0/1), puis écrit index.html dans le volume.
      command: ["sh", "-c", "sleep 5; echo '<h1>Page préparée par un initContainer</h1>' > /html/index.html"]
      volumeMounts:
        - name: html
          mountPath: /html

  containers:
    # Nginx sert la page préparée : le volume remplace son dossier html par défaut.
    - name: nginx
      image: nginx:1.27-alpine
      volumeMounts:
        - name: html
          mountPath: /usr/share/nginx/html
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Pod avec son init container
kubectl apply -f pod-init.yaml

# 2. Suivre son démarrage (Ctrl+C quand le Pod est Running)
kubectl get pod web-init -w

# 3. Afficher la page préparée par l'init container
kubectl exec web-init -- wget -qO- localhost
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME       READY   STATUS            RESTARTS   AGE
web-init   0/1     Init:0/1          0          1s
web-init   0/1     PodInitializing   0          7s
web-init   1/1     Running           0          8s
<h1>Page préparée par un initContainer</h1>
```

🔍 **Lecture du résultat**

- ✅ `Init:0/1` pendant 5 s : nginx attend la fin de l'initContainer.

### Étape 6 — Diagnostiquer des Pods en panne

Trois Pods livrés par un collègue sont en échec. On applique la méthode : lire le `STATUS`, puis lancer la commande
adaptée. Les **événements** (`describe`) racontent ce que le scheduler et le kubelet ont tenté ; les **journaux**
(`logs --previous`) racontent ce que l'application a dit avant de s'arrêter.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pods-casses.yaml`](manifestes/pods-casses.yaml)

```yaml
# Trois Pods livrés par un collègue, tous en échec : chacun illustre un STATUS différent.
# Méthode : lire d'abord le STATUS, puis choisir la commande de diagnostic adaptée.

# Pod 1 : un serveur Web Nginx.
apiVersion: v1
kind: Pod
metadata:
  name: panne-1
spec:
  containers:
    - name: web
      image: nginx:1.27-alpien
---
# Pod 2 : une application qui lit son fichier de configuration au démarrage.
apiVersion: v1
kind: Pod
metadata:
  name: panne-2
spec:
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c", "echo 'Démarrage…'; echo 'ERREUR : /config/app.conf introuvable'; exit 1"]
---
# Pod 3 : un serveur Web qui réserve des ressources CPU sur son nœud.
apiVersion: v1
kind: Pod
metadata:
  name: panne-3
spec:
  containers:
    - name: gourmand
      image: nginx:1.27-alpine
      resources:
        requests:
          cpu: "50"
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer les trois Pods en panne
kubectl apply -f pods-casses.yaml

# 2. Lister les Pods sans label app, 20 s plus tard
sleep 20 && kubectl get pods -l '!app'

# 3. panne-1 : lire les événements d'échec
kubectl describe pod panne-1 | grep -E "Failed|Back-off" | tail -2

# 4. panne-2 : lire le journal du conteneur précédent
kubectl logs panne-2 --previous

# 5. panne-3 : lire l'échec de planification
kubectl describe pod panne-3 | grep FailedScheduling
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : trois pannes (voulues)}}$

```text
NAME      READY   STATUS             RESTARTS      AGE
panne-1   0/1     ImagePullBackOff   0             20s
panne-2   0/1     CrashLoopBackOff   2 (15s ago)   20s
panne-3   0/1     Pending            0             20s
Warning  Failed   …  Failed to pull image "nginx:1.27-alpien": … not found
Normal   BackOff  …  Back-off pulling image "nginx:1.27-alpien"
Démarrage…
ERREUR : /config/app.conf introuvable
Warning  FailedScheduling  …  0/3 nodes are available: 3 Insufficient cpu. …
```

🔍 **Lecture du résultat**

- ❌ `panne-1` : l'image n'existe pas ; Kubernetes réessaie avec un délai croissant (*back-off*).
- ❌ `panne-2` : l'application **démarre puis plante** (code 1) ; Kubernetes la relance en boucle. C'est un problème
  **applicatif** : il lui faut son fichier de configuration (ConfigMap, LAB 13).
- ❌ `panne-3` : aucun nœud ne possède 50 CPU ; le scheduler ne peut pas placer le Pod.

Corrigez les deux pannes réparables :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. panne-1 : corriger l'image en place (un des rares champs modifiables)
kubectl set image pod/panne-1 web=nginx:1.27-alpine

# 2. panne-3 : réduire la request CPU, puis recréer le Pod
sed -i 's/cpu: "50"$/cpu: "100m"/' pods-casses.yaml
kubectl delete pod panne-3 && kubectl apply -f pods-casses.yaml

# 3. Vérifier l'état des deux Pods
sleep 10 && kubectl get pods panne-1 panne-3
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME      READY   STATUS    RESTARTS   AGE
panne-1   1/1     Running   0          2m
panne-3   1/1     Running   0          10s
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

Le fichier [`mission-pods.yaml`](manifestes/mission-pods.yaml) contient trois Pods livrés par un autre collègue.
N'ouvrez pas le fichier avant d'avoir observé les symptômes.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Déployer les Pods de la mission, puis observer les symptômes
kubectl apply -f mission-pods.yaml
kubectl get pods -l mission=lab11
```

| Pod | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| `mission-1` | | | | | |
| `mission-2` | | | | | |
| `mission-3` | | | | | |

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Générez avec `--dry-run=client -o yaml` le manifeste d'un Pod `redis`, ajoutez-lui les labels `app: cache` et `tier: back`, appliquez-le |
| E2 | Ajoutez au Pod `web` une variable d'environnement `MESSAGE=bonjour` et vérifiez-la avec `kubectl exec … -- env` |
| E3 | Un Pod à deux conteneurs : un busybox écrit la date dans `/data/index.html` toutes les 5 s, un nginx sert ce fichier |

**Questions**

1. Qu'est-ce que deux conteneurs d'un même Pod partagent ?
2. Quelle différence entre un label et une annotation ?
3. Pour `Pending`, `ImagePullBackOff` et `CrashLoopBackOff` : quelle est la première commande à taper ?
4. Pourquoi ne modifie-t-on presque jamais un Pod en place ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer les Pods du lab, puis ceux de la mission
kubectl delete pod web web-sidecar web-init redis panne-1 panne-2 panne-3 --ignore-not-found
kubectl delete -f mission-pods.yaml --ignore-not-found
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Pod | un ou plusieurs conteneurs partageant **IP** et **volumes** ; le plus souvent un seul |
| Manifeste | `apiVersion`, `kind`, `metadata`, `spec` ; `kubectl apply -f` crée ou met à jour |
| Labels | relient les objets (`-l`, `-L`, `--show-labels`) ; les annotations documentent |
| Multi-conteneurs | sidecar (auxiliaire) · initContainer (préparation) ; toujours `-c` pour `logs`/`exec` |

| Statut | Première commande |
|---|---|
| `Pending` | `kubectl describe pod` → *FailedScheduling* |
| `ImagePullBackOff` | `kubectl describe pod` → *Failed to pull image* |
| `CrashLoopBackOff` | `kubectl logs <pod> --previous` |

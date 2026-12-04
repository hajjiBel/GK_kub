<h1 align="center">LAB 11 — Les Pods en YAML : créer, organiser, déboguer</h1>

<p align="center"><em>Le Pod est la brique de base de Kubernetes. Décrivez-le en YAML, étiquetez-le pour l'organiser, et apprenez à lire ses pannes.</em></p>

<p align="center"><b>Jour 3</b> · ⏱ 45 min · Niveau ★★☆</p>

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
`cp ~/k8s-debutant/jour-3/LAB-11-Pods/manifestes/*.yaml ~/labs/lab11/`.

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
apiVersion: v1
kind: Pod
metadata:
  name: web
  labels:                         # étiquettes : servent aux sélecteurs
    app: web
    env: dev
  annotations:                    # informations libres, non sélectionnables
    description: "Mon premier pod écrit en YAML"
spec:
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      ports:
        - containerPort: 80       # documentation du port d'écoute
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab11 && cd ~/labs/lab11
cp ~/k8s-debutant/jour-3/LAB-11-Pods/manifestes/*.yaml .
kubectl apply -f pod-web.yaml
kubectl get pods --show-labels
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
sed -i 's/env: dev/env: test/' pod-web.yaml
kubectl apply -f pod-web.yaml
sed -i 's/containerPort: 80 /containerPort: 8080 /' pod-web.yaml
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
sed -i 's/containerPort: 8080 /containerPort: 80 /' pod-web.yaml
kubectl delete pod web
```

### Étape 3 — Labels et sélecteurs

Quatre Pods, décrits dans **un seul fichier** (documents séparés par `---`), portent trois labels : application,
couche (`tier`) et environnement. Les **sélecteurs** (`-l`) permettent ensuite de filtrer par égalité, différence ou
appartenance à un ensemble, et d'agir sur un groupe entier.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pods-labels.yaml`](manifestes/pods-labels.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: front-dev
  labels: { app: shop, tier: front, env: dev }      # forme compacte du YAML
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
kubectl apply -f pods-labels.yaml
kubectl get pods -L tier,env                  # labels affichés en colonnes
kubectl get pods -l env=prod                  # égalité
kubectl get pods -l tier=front,env=dev        # ET logique
kubectl get pods -l 'env in (dev,test)'       # ensemble
kubectl label pod front-dev version=v1        # ajouter un label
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
kubectl delete pods -l env=dev
kubectl get pods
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
apiVersion: v1
kind: Pod
metadata:
  name: web-sidecar
spec:
  volumes:
    - name: logs
      emptyDir: {}                      # vit aussi longtemps que le Pod
  containers:
    - name: nginx                       # conteneur principal
      image: nginx:1.27-alpine
      volumeMounts:
        - name: logs
          mountPath: /var/log/nginx     # nginx y écrit access.log
    - name: sidecar                     # conteneur auxiliaire
      image: busybox:1.36
      command: ["sh", "-c", "touch /logs/access.log; tail -f /logs/access.log"]
      volumeMounts:
        - name: logs
          mountPath: /logs              # même volume, autre chemin
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Que vaudra la colonne `READY` de ce Pod ? Où apparaîtront les requêtes envoyées à nginx ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f pod-sidecar.yaml
kubectl wait --for=condition=Ready pod/web-sidecar
kubectl get pod web-sidecar
kubectl exec web-sidecar -c sidecar -- wget -qO- http://localhost:80 > /dev/null
kubectl exec web-sidecar -c sidecar -- wget -qO- http://localhost:80/absente 2>/dev/null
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
apiVersion: v1
kind: Pod
metadata:
  name: web-init
spec:
  volumes:
    - name: html
      emptyDir: {}
  initContainers:                       # exécutés AVANT les conteneurs, dans l'ordre
    - name: prepare
      image: busybox:1.36
      command: ["sh", "-c", "sleep 5; echo '<h1>Page préparée par un initContainer</h1>' > /html/index.html"]
      volumeMounts:
        - name: html
          mountPath: /html
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      volumeMounts:
        - name: html
          mountPath: /usr/share/nginx/html
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f pod-init.yaml
kubectl get pod web-init -w                  # Ctrl+C quand le Pod est Running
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
apiVersion: v1
kind: Pod
metadata:
  name: panne-1
spec:
  containers:
    - name: web
      image: nginx:1.27-alpien          # faute de frappe
---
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
          cpu: "50"                      # 50 processeurs demandés
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f pods-casses.yaml
sleep 20 && kubectl get pods -l '!app'       # les Pods sans label app
kubectl describe pod panne-1 | grep -E "Failed|Back-off" | tail -2
kubectl logs panne-2 --previous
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
kubectl set image pod/panne-1 web=nginx:1.27-alpine      # l'image est un des rares champs modifiables
sed -i 's/cpu: "50" .*/cpu: "100m"/' pods-casses.yaml
kubectl delete pod panne-3 && kubectl apply -f pods-casses.yaml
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

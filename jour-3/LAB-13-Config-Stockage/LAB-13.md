<h1 align="center">LAB 13 — ConfigMaps, Secrets et volumes persistants</h1>

<p align="center"><em>Une seule image pour tous les environnements : la configuration est injectée au démarrage, et les données vivent plus longtemps que les Pods.</em></p>

<p align="center"><b>Belgacem Hajji</b> · Consultant-formateur DevOps &amp; Cloud</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- **séparer la configuration du code** avec des **ConfigMaps** (variables d'environnement et fichiers) ;
- stocker des informations sensibles dans des **Secrets**, et connaître leurs limites ;
- expliquer le trio **PersistentVolumeClaim**, **PersistentVolume** et **StorageClass** ;
- conserver des données au-delà de la vie d'un Pod.

---

## 1. Mise en situation

TaskFlow doit tourner en recette et en production avec **la même image**. Seuls changent l'adresse de la base, la
version affichée, les mots de passe… Et PostgreSQL doit garder ses données quand son Pod est recréé. Vous devez
proposer la bonne solution Kubernetes pour chaque besoin.

| Besoin | Objet Kubernetes |
|---|---|
| Paramètres non sensibles (adresse, version, fichier de configuration) | ConfigMap |
| Mots de passe, jetons, certificats | Secret |
| Données qui survivent au Pod | PersistentVolumeClaim (+ PV, StorageClass) |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube, namespace `default`. Travaillez dans `~/labs/lab13` avec les fichiers du dossier `manifestes/`.

---

## 2. Notions théoriques

### 2.1 Injecter la configuration

Une ConfigMap ou un Secret contient des paires **clé → valeur**. Un Pod peut les recevoir de deux façons : comme
**variables d'environnement** (lues au démarrage du conteneur) ou comme **fichiers** dans un volume (mis à jour à chaud).

![Injection de la configuration dans un Pod](img/lab13-config.svg)

| Mode d'injection | Syntaxe | Mise à jour si l'objet change |
|---|---|---|
| une clé → une variable | `env[].valueFrom.configMapKeyRef` | ❌ il faut redémarrer le Pod |
| toutes les clés → variables | `envFrom[].configMapRef` | ❌ il faut redémarrer le Pod |
| chaque clé → un fichier | `volumes[].configMap` | ✅ automatique, après quelques dizaines de secondes |

### 2.2 ConfigMap ou Secret ?

| | ConfigMap | Secret |
|---|---|---|
| Contenu | configuration non sensible | mots de passe, jetons, certificats |
| Stockage | texte clair | encodé en **base64** — ⚠️ ce n'est **pas** du chiffrement |
| Protection | — | droits RBAC séparés, chiffrement d'etcd possible, fichiers montés en mémoire |

### 2.3 Le stockage persistant

Le développeur **demande** du stockage avec un **PVC** ; l'infrastructure le **fournit** sous forme de **PV** ; une
**StorageClass** fabrique automatiquement les PV à la demande (provisionnement dynamique).

![PVC, PV et StorageClass](img/lab13-stockage.svg)

| Mode d'accès | Signification |
|---|---|
| `ReadWriteOnce` (RWO) | lecture-écriture par **un seul nœud** à la fois (disque classique) |
| `ReadOnlyMany` (ROX) | lecture seule par plusieurs nœuds |
| `ReadWriteMany` (RWX) | lecture-écriture par plusieurs nœuds (NFS, Azure Files, EFS…) |

| Politique de récupération | À la suppression du PVC… |
|---|---|
| `Delete` (défaut des classes dynamiques) | le PV **et les données** sont supprimés |
| `Retain` | le PV est conservé ; un administrateur décide |

---

## 3. Énoncé

1. Créez une ConfigMap contenant deux paramètres et un fichier HTML.
2. Injectez-la dans un Pod nginx comme variables et comme fichier.
3. Modifiez-la et observez ce qui change, ou non, dans le Pod.
4. Créez un Secret, constatez qu'il n'est pas chiffré, et utilisez-le pour PostgreSQL.
5. Demandez un volume de 1 Gi et observez son provisionnement.
6. Prouvez que les données survivent à la suppression du Pod.
7. Observez la politique de récupération du volume.

---

## 4. Réalisation pas à pas

### Étape 1 — Créer une ConfigMap

La ConfigMap `app-config` contient deux clés simples (destinées à devenir des variables) et une clé multi-lignes
`index.html` (destinée à devenir un fichier). Le caractère `|` du YAML conserve les retours à la ligne.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`configmap-app.yaml`](manifestes/configmap-app.yaml)

```yaml
# ConfigMap : la configuration de l'application, stockée hors de l'image.
# Elle contient deux formes de données : des valeurs simples et un fichier complet.

apiVersion: v1
kind: ConfigMap

metadata:
  name: app-config

data:
  # Clés simples : destinées à devenir des variables d'environnement.
  APP_VERSION: "v1-configmap"
  APP_COULEUR: "bleu"
  # Clé multi-lignes (|) : son contenu deviendra un fichier index.html.
  index.html: |
    <h1>Page servie depuis une ConfigMap</h1>
    <p>Modifiez-moi sans reconstruire l'image !</p>
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Préparer le dossier du lab et copier les manifestes
mkdir -p ~/labs/lab13 && cd ~/labs/lab13
cp ~/Kub_participant/jour-3/LAB-13-Config-Stockage/manifestes/*.yaml .

# Créer la ConfigMap, puis afficher son contenu
kubectl apply -f configmap-app.yaml
kubectl describe configmap app-config | head -15
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
configmap/app-config created
Name:         app-config
Data
====
APP_COULEUR:
----
bleu
APP_VERSION:
----
v1-configmap
index.html:
----
<h1>Page servie depuis une ConfigMap</h1>
```

> [!TIP]
> En ligne de commande : `kubectl create configmap ma-conf --from-literal=CLE=valeur --from-file=nginx.conf`.

### Étape 2 — Injecter la ConfigMap dans un Pod

Le Pod reçoit la configuration de trois façons : une clé précise devient la variable `VERSION` (`valueFrom`), toutes
les clés deviennent des variables (`envFrom`), et la clé `index.html` devient un **fichier** dans le dossier servi par
nginx (volume `configMap`).

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-config.yaml`](manifestes/pod-config.yaml)

```yaml
# Pod qui consomme la ConfigMap app-config de trois façons :
# une clé précise, toutes les clés en variables, et une clé montée comme fichier.

apiVersion: v1
kind: Pod

metadata:
  name: web-config

spec:
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      # Une clé précise devient une variable, sous le nom choisi (VERSION).
      env:
        - name: VERSION
          valueFrom:
            configMapKeyRef:
              name: app-config
              key: APP_VERSION
      # Toutes les clés de la ConfigMap deviennent des variables du même nom.
      envFrom:
        - configMapRef:
            name: app-config
      # Le volume html remplace le dossier servi par Nginx.
      volumeMounts:
        - name: html
          mountPath: /usr/share/nginx/html

  volumes:
    # Volume alimenté par la ConfigMap : chaque clé listée devient un fichier.
    - name: html
      configMap:
        name: app-config
        items:
          - key: index.html
            path: index.html
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Pod qui utilise la ConfigMap, puis attendre qu'il soit prêt
kubectl apply -f pod-config.yaml
kubectl wait --for=condition=Ready pod/web-config

# 2. Lire les variables d'environnement injectées
kubectl exec web-config -- env | grep -E "VERSION|APP_"

# 3. Afficher la page montée depuis la ConfigMap
kubectl exec web-config -- wget -qO- localhost
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
VERSION=v1-configmap
APP_VERSION=v1-configmap
APP_COULEUR=bleu
<h1>Page servie depuis une ConfigMap</h1>
<p>Modifiez-moi sans reconstruire l'image !</p>
```

🔍 **Lecture du résultat**

- ✅ Même image nginx que d'habitude : seule la configuration injectée a changé son comportement.

### Étape 3 — Modifier la configuration à chaud

Une ConfigMap peut être modifiée à tout moment. Mais les deux modes d'injection ne réagissent pas de la même façon :
les variables d'environnement sont figées au **démarrage** du conteneur, tandis que les fichiers montés sont
resynchronisés par le kubelet.

> [!IMPORTANT]
> 🔮 **Prédiction** — On passe `APP_COULEUR` à `vert` et on change la page. Après une minute, la **page** sera-t-elle
> mise à jour ? Et la **variable** `APP_COULEUR` dans le conteneur ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Modifier la couleur et la page dans la ConfigMap
kubectl patch configmap app-config --type merge \
  -p '{"data":{"APP_COULEUR":"vert","index.html":"<h1>Nouvelle version de la page</h1>\n"}}'

# 2. Patienter une minute
echo "Patientez ~60 s…" ; sleep 60

# 3. Relire la page, puis la variable APP_COULEUR
kubectl exec web-config -- wget -qO- localhost
kubectl exec web-config -- env | grep APP_COULEUR
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
<h1>Nouvelle version de la page</h1>
APP_COULEUR=bleu
```

🔍 **Lecture du résultat**

- ✅ Le **fichier** monté a été mis à jour automatiquement.
- ❌ La **variable** vaut toujours `bleu` : il faut redémarrer le conteneur (avec un Deployment :
  `kubectl rollout restart deployment/<nom>`).

### Étape 4 — Les Secrets

Un Secret se crée comme une ConfigMap, mais Kubernetes le traite à part : droits RBAC distincts, montage en mémoire,
masquage dans `describe`. Ses valeurs sont **encodées en base64**, ce qui n'est pas un chiffrement : quiconque peut lire
le Secret peut le décoder.

> [!IMPORTANT]
> 🔮 **Prédiction** — Un utilisateur qui a le droit de lire le Secret peut-il retrouver le mot de passe en clair ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Secret avec deux identifiants
kubectl create secret generic db-secret \
  --from-literal=POSTGRES_USER=taskflow --from-literal=POSTGRES_PASSWORD='S3cr3t!Formation'

# 2. Afficher la section data du Secret
kubectl get secret db-secret -o yaml | grep -A2 "^data"

# 3. Extraire le mot de passe et le décoder
kubectl get secret db-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
secret/db-secret created
data:
  POSTGRES_PASSWORD: UzNjcjN0IUZvcm1hdGlvbg==
  POSTGRES_USER: dGFza2Zsb3c=
S3cr3t!Formation
```

🔍 **Lecture du résultat**

- ⚠️ Le mot de passe se décode en une commande : la protection repose sur **RBAC** (LAB 10), pas sur l'encodage.

> [!WARNING]
> Ne versionnez jamais un manifeste de Secret contenant de vraies valeurs. En production : chiffrement d'etcd et/ou
> coffre externe (Vault, Azure Key Vault, AWS Secrets Manager, Sealed Secrets…).

Utilisons ce Secret pour configurer PostgreSQL :

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-postgres-secret.yaml`](manifestes/pod-postgres-secret.yaml)

```yaml
# PostgreSQL configuré par un Secret : les identifiants ne figurent pas dans ce manifeste.

apiVersion: v1
kind: Pod

metadata:
  name: pg-secret

spec:
  containers:
    - name: postgres
      image: postgres:16-alpine
      # Toutes les clés du Secret db-secret (POSTGRES_USER, POSTGRES_PASSWORD)
      # deviennent des variables d'environnement.
      envFrom:
        - secretRef:
            name: db-secret
      # Valeur non sensible : écrite directement dans le manifeste.
      env:
        - name: POSTGRES_DB
          value: taskflow
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer PostgreSQL avec les identifiants du Secret, puis attendre
kubectl apply -f pod-postgres-secret.yaml
kubectl wait --for=condition=Ready pod/pg-secret && sleep 5

# 2. Se connecter avec l'utilisateur défini dans le Secret
kubectl exec pg-secret -- psql -U taskflow -d taskflow -c "SELECT current_user;"

# 3. Supprimer le Pod de test
kubectl delete pod pg-secret
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
 current_user
--------------
 taskflow
(1 row)
```

### Étape 5 — Demander un volume : le PVC

Le PVC exprime un **besoin** : 1 Gi, en lecture-écriture par un nœud, de classe `standard`. Dans Minikube, la
StorageClass `standard` crée aussitôt un PV correspondant et le **lie** au PVC.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pvc-donnees.yaml`](manifestes/pvc-donnees.yaml)

```yaml
# PersistentVolumeClaim : la demande de stockage de l'application.
# La StorageClass crée le volume réel (PersistentVolume) et le lie à cette demande.

apiVersion: v1
kind: PersistentVolumeClaim

metadata:
  name: donnees

spec:
  # ReadWriteOnce : monté en lecture-écriture par un seul nœud à la fois.
  accessModes: ["ReadWriteOnce"]
  # La « fabrique » de volumes à utiliser ; standard est celle de Minikube.
  storageClassName: standard
  # La taille demandée.
  resources:
    requests:
      storage: 1Gi
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Lister les classes de stockage du cluster
kubectl get storageclass

# 2. Créer la demande de stockage (PVC)
kubectl apply -f pvc-donnees.yaml

# 3. Afficher le PVC, puis les volumes persistants (PV)
kubectl get pvc donnees
kubectl get pv
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                 PROVISIONER                RECLAIMPOLICY   VOLUMEBINDINGMODE
standard (default)   k8s.io/minikube-hostpath   Delete          Immediate
persistentvolumeclaim/donnees created
NAME      STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS
donnees   Bound    pvc-3f6c1a2e-8d4b-4c1e-9f0a-1b2c3d4e5f60   1Gi        RWO            standard
NAME                                       CAPACITY   RECLAIM POLICY   STATUS   CLAIM
pvc-3f6c1a2e-8d4b-4c1e-9f0a-1b2c3d4e5f60   1Gi        Delete           Bound    default/donnees
```

🔍 **Lecture du résultat**

- ✅ `Bound` : le PVC est lié à un PV de 1 Gi créé **automatiquement**.

### Étape 6 — Des données qui survivent au Pod

Un Pod monte le PVC et ajoute une ligne à un journal. On supprime le Pod, on le recrée : si le stockage est persistant,
le journal doit contenir **deux** lignes. Le `nodeSelector` force le Pod sur le nœud `minikube` (voir l'alerte).

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-ecrivain.yaml`](manifestes/pod-ecrivain.yaml)

```yaml
# Pod qui ajoute une ligne datée au fichier journal.txt à chaque démarrage.
# Le fichier est écrit dans le volume obtenu grâce au PVC « donnees ».

apiVersion: v1
kind: Pod

metadata:
  name: ecrivain

spec:
  # Placé sur le nœud minikube, où se trouve le stockage local de Minikube (voir l'alerte).
  nodeSelector:
    kubernetes.io/hostname: minikube
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c", "echo \"Écrit le $(date)\" >> /data/journal.txt; sleep 3600"]
      volumeMounts:
        - name: stockage
          mountPath: /data
  volumes:
    # Le volume est fourni par le PVC créé à l'étape 5.
    - name: stockage
      persistentVolumeClaim:
        claimName: donnees
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Après suppression et recréation du Pod, combien de lignes contiendra `journal.txt` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Pod ecrivain, puis le supprimer
kubectl apply -f pod-ecrivain.yaml && kubectl wait --for=condition=Ready pod/ecrivain
kubectl delete pod ecrivain

# 2. Recréer le Pod
kubectl apply -f pod-ecrivain.yaml && kubectl wait --for=condition=Ready pod/ecrivain

# 3. Lire le fichier écrit sur le volume
kubectl exec ecrivain -- cat /data/journal.txt
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Écrit le Fri Dec  4 10:31:02 UTC 2026
Écrit le Fri Dec  4 10:32:15 UTC 2026
```

🔍 **Lecture du résultat**

- ✅ Deux lignes : les données ont survécu à la suppression du Pod.

> [!WARNING]
> La StorageClass `standard` de Minikube crée des volumes **hostPath** : un dossier sur le disque du nœud `minikube`.
> Un Pod placé sur un autre nœud ne verrait pas les données, d'où le `nodeSelector`. En production, un **stockage
> réseau** (disque cloud, Ceph, NFS) suit le Pod sur n'importe quel nœud.

### Étape 7 — Que devient le volume quand on supprime le PVC ?

La **politique de récupération** du PV décide du sort des données quand le PVC disparaît. Avec `Delete`, la
politique par défaut des classes dynamiques, tout est effacé.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer le Pod, puis le PVC
kubectl delete pod ecrivain
kubectl delete pvc donnees

# Lister les volumes persistants
kubectl get pv
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
persistentvolumeclaim "donnees" deleted
No resources found
```

> [!CAUTION]
> Avec `Delete`, supprimer le PVC efface définitivement les données. Pour des données précieuses, utilisez une
> StorageClass en `Retain` et des sauvegardes.

---

## 5. Exercice

### 5.1 Mission de diagnostic

Le fichier [`mission-config.yaml`](manifestes/mission-config.yaml) déploie deux composants défectueux.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Déployer les composants de la mission, puis observer les symptômes
kubectl apply -f mission-config.yaml
kubectl get pods,pvc -l mission=lab13
```

| Composant | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| `mission-web` | | | | | |
| `mission-data` (Pod et PVC) | | | | | |

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Une ConfigMap créée **depuis un fichier** `default.conf` (nginx répond « Bonjour ConfigMap ») montée dans `/etc/nginx/conf.d` |
| E2 | Le Secret `db-secret` monté **en fichiers** dans `/etc/secrets` d'un Pod busybox |
| E3 | PostgreSQL avec le Secret **et** un PVC : une ligne insérée survit à la recréation du Pod |

**Questions**

1. Vous changez l'adresse de la base dans une ConfigMap utilisée via `envFrom` : que devez-vous faire ?
2. Pourquoi l'encodage base64 ne protège-t-il pas un Secret ?
3. Associez : « je demande 1 Gi », « je suis 1 Gi réel sur un disque », « je fabrique des volumes à la demande ».
4. Pourquoi le stockage hostPath ne convient-il pas à un cluster de production ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer le Pod, la ConfigMap et les objets de la mission
kubectl delete pod web-config --ignore-not-found
kubectl delete configmap app-config
kubectl delete -f mission-config.yaml --ignore-not-found
```

> [!NOTE]
> Gardez le Secret `db-secret` : il sert à l'exercice E3.

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| ConfigMap | configuration non sensible ; `env`/`envFrom` (lu au démarrage) ou volume (mis à jour à chaud) |
| Secret | données sensibles ; base64 ≠ chiffrement → RBAC, chiffrement d'etcd, coffre externe |
| PVC | la demande de stockage du développeur |
| PV | le volume réel, lié au PVC |
| StorageClass | fabrique les PV à la demande ; politique `Delete` ou `Retain` |

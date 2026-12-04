# LAB-13 — ConfigMaps, Secrets et volumes persistants

> **Jour 3 · ⏱ 40 min · Niveau ★★☆**

## 🎯 Objectifs

- **Séparer la configuration du code** avec les **ConfigMaps** (variables d'environnement et fichiers).
- Stocker des informations sensibles dans des **Secrets** (et comprendre leurs limites).
- Conserver des données au-delà de la vie d'un pod avec **PersistentVolumeClaim** (PVC), **PersistentVolume** (PV) et **StorageClass**.

---

## 🧠 Le concept en 3 minutes

### Configuration : une image, plusieurs environnements

On construit **une seule image** ; ce qui change entre dev, test et prod (adresses, options, mots de passe) est **injecté** au démarrage.

```mermaid
flowchart LR
    CM["📄 ConfigMap<br/>APP_VERSION=v1<br/>DB_HOST=db<br/>nginx.conf"] -->|"variables d'env."| P["🫛 Pod"]
    CM -->|"fichiers montés"| P
    S["🔐 Secret<br/>DB_PASSWORD=****"] -->|"variables d'env. / fichiers"| P
    IMG["🧱 Image identique<br/>dev = test = prod"] --> P
```

| | **ConfigMap** | **Secret** |
|---|---|---|
| Contenu | configuration non sensible | mots de passe, jetons, certificats |
| Stockage | texte clair | encodé en **base64** (⚠️ pas chiffré par défaut !) |
| Protection | — | droits RBAC séparés, chiffrement d'etcd possible, montage en mémoire |

### Stockage persistant : qui demande, qui fournit ?

```mermaid
flowchart LR
    P["🫛 Pod<br/>monte /data"] -->|"utilise"| PVC["📝 PVC<br/>« je veux 1 Gi en RWO »<br/>(le développeur)"]
    PVC -->|"lié à"| PV["💽 PV<br/>un vrai volume de 1 Gi<br/>(l'infrastructure)"]
    SC["🏭 StorageClass 'standard'<br/>fabrique les PV à la demande"] -.->|"provisionnement dynamique"| PV
```

> 🅿️ **Analogie du parking** : le **PVC** est votre **demande de place** (« une place pour une citadine »), le **PV** est
> **la place réelle** qui vous est attribuée, la **StorageClass** est le **gestionnaire** qui peint de nouvelles places à la demande.
> Le pod (la voiture) peut partir et revenir : la place l'attend.

| Mode d'accès | Signification |
|---|---|
| `ReadWriteOnce` (RWO) | lecture/écriture par **un seul nœud** à la fois (disques classiques) |
| `ReadOnlyMany` (ROX) | lecture seule par plusieurs nœuds |
| `ReadWriteMany` (RWX) | lecture/écriture par plusieurs nœuds (NFS, Azure Files, EFS…) |

---

## 01 · ConfigMap : variables et fichiers — ⏱ 12 min

### Créer une ConfigMap

**📄 Fichier : `configmap-app.yaml`**

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
data:
  # clés simples → variables d'environnement
  APP_VERSION: "v1-configmap"
  APP_COULEUR: "bleu"
  # clé multi-lignes → fichier
  index.html: |
    <h1>Page servie depuis une ConfigMap</h1>
    <p>Modifiez-moi sans reconstruire l'image !</p>
```

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab13 && cd ~/labs/lab13
nano configmap-app.yaml
kubectl apply -f configmap-app.yaml
kubectl get configmap app-config
kubectl describe configmap app-config
```

> [!TIP]
> On peut aussi créer une ConfigMap en ligne de commande, depuis des valeurs ou des fichiers :
> `kubectl create configmap ma-conf --from-literal=CLE=valeur --from-file=nginx.conf`

### L'utiliser dans un pod

**📄 Fichier : `pod-config.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: web-config
spec:
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      env:
        - name: VERSION                    # une clé précise → une variable
          valueFrom:
            configMapKeyRef:
              name: app-config
              key: APP_VERSION
      envFrom:
        - configMapRef:                    # TOUTES les clés → variables
            name: app-config
      volumeMounts:
        - name: html
          mountPath: /usr/share/nginx/html # chaque clé devient un fichier
  volumes:
    - name: html
      configMap:
        name: app-config
        items:
          - key: index.html
            path: index.html
```

```bash
kubectl apply -f pod-config.yaml
sleep 3
kubectl exec web-config -- env | grep -E "VERSION|APP_"
kubectl exec web-config -- wget -qO- localhost
```

**✅ Résultat attendu**

```text
VERSION=v1-configmap
APP_VERSION=v1-configmap
APP_COULEUR=bleu
<h1>Page servie depuis une ConfigMap</h1>
<p>Modifiez-moi sans reconstruire l'image !</p>
```

### Modifier la configuration à chaud

```bash
kubectl patch configmap app-config --type merge -p '{"data":{"APP_COULEUR":"vert","index.html":"<h1>Nouvelle version de la page</h1>\n"}}'
echo "Patientez ~60 s (synchronisation du kubelet)…" ; sleep 60
kubectl exec web-config -- wget -qO- localhost
kubectl exec web-config -- env | grep APP_COULEUR
```

**✅ Résultat attendu** : la **page** (fichier monté) est mise à jour ; la **variable** `APP_COULEUR` vaut toujours `bleu`.

> [!WARNING]
> Les **variables d'environnement** sont lues **au démarrage** du conteneur : une modification de la ConfigMap ne les change pas.
> Il faut **redémarrer** les pods (avec un Deployment : `kubectl rollout restart deployment/<nom>`).
> Les **fichiers montés** sont mis à jour automatiquement après quelques dizaines de secondes.

> [!IMPORTANT]
> **🏁 Checkpoint** — Vous changez l'adresse de la base de données dans une ConfigMap utilisée via `envFrom`.
> Que devez-vous faire pour que l'application la prenne en compte ?

---

## 02 · Secrets — ⏱ 8 min

**🖥️ Terminal**

```bash
kubectl create secret generic db-secret \
  --from-literal=POSTGRES_USER=taskflow \
  --from-literal=POSTGRES_PASSWORD='S3cr3t!Formation'
kubectl get secret db-secret
kubectl get secret db-secret -o yaml | grep -A3 "^data"
```

**✅ Résultat attendu**

```text
data:
  POSTGRES_PASSWORD: UzNjcjN0IUZvcm1hdGlvbg==
  POSTGRES_USER: dGFza2Zsb3c=
```

Ce n'est **pas** du chiffrement, juste un **encodage** :

```bash
kubectl get secret db-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d ; echo
```

**✅ Résultat attendu** : `S3cr3t!Formation` en clair. 😬

> [!WARNING]
> - Ne **jamais** enregistrer un manifeste de Secret avec de vraies valeurs dans Git.
> - Restreindre l'accès aux Secrets avec **RBAC** (rappelez-vous : le compte `lecteur` du LAB-10 ne pouvait pas les lire).
> - En production : chiffrement d'etcd, et/ou gestionnaire externe (Vault, Azure Key Vault, AWS Secrets Manager, Sealed Secrets…).

Utilisons ce Secret pour lancer PostgreSQL :

**📄 Fichier : `pod-postgres-secret.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pg-secret
spec:
  containers:
    - name: postgres
      image: postgres:16-alpine
      envFrom:
        - secretRef:
            name: db-secret          # POSTGRES_USER et POSTGRES_PASSWORD
      env:
        - name: POSTGRES_DB
          value: taskflow
```

```bash
kubectl apply -f pod-postgres-secret.yaml
sleep 15
kubectl exec pg-secret -- psql -U taskflow -d taskflow -c "SELECT current_user;"
kubectl delete pod pg-secret
```

**✅ Résultat attendu** : `current_user = taskflow`.

---

## 03 · Volume persistant : PVC + PV — ⏱ 12 min

```bash
kubectl get storageclass
```

**✅ Résultat attendu** : `standard (default)   k8s.io/minikube-hostpath   Delete   Immediate`

**📄 Fichier : `pvc-donnees.yaml`**

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: donnees
spec:
  accessModes: ["ReadWriteOnce"]
  storageClassName: standard
  resources:
    requests:
      storage: 1Gi
```

**🖥️ Terminal**

```bash
kubectl apply -f pvc-donnees.yaml
kubectl get pvc donnees
kubectl get pv
```

**✅ Résultat attendu** : le PVC est `Bound` et un PV `pvc-xxxx` de 1Gi a été **créé automatiquement** par la StorageClass.

```text
NAME      STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS
donnees   Bound    pvc-3f6c1a2e-8d4b-4c1e-9f0a-1b2c3d4e5f60   1Gi        RWO            standard
```

Un pod écrit dans le volume :

**📄 Fichier : `pod-ecrivain.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: ecrivain
spec:
  nodeSelector:
    kubernetes.io/hostname: minikube     # voir l'encadré « Attention » ci-dessous
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c", "echo \"Écrit par $(hostname) le $(date)\" >> /data/journal.txt; sleep 3600"]
      volumeMounts:
        - name: stockage
          mountPath: /data
  volumes:
    - name: stockage
      persistentVolumeClaim:
        claimName: donnees
```

```bash
kubectl apply -f pod-ecrivain.yaml
sleep 5
kubectl exec ecrivain -- cat /data/journal.txt
```

Le moment de vérité : on **supprime** le pod et on en recrée un.

```bash
kubectl delete pod ecrivain
kubectl apply -f pod-ecrivain.yaml
sleep 5
kubectl exec ecrivain -- cat /data/journal.txt
```

**✅ Résultat attendu** : **deux** lignes — les données ont survécu à la suppression du pod 🎉

```text
Écrit par ecrivain le Fri Dec  4 10:31:02 UTC 2026
Écrit par ecrivain le Fri Dec  4 10:32:15 UTC 2026
```

> [!WARNING]
> **Pourquoi `nodeSelector` ?** Dans Minikube, la StorageClass `standard` crée des volumes de type *hostPath* :
> un simple dossier **sur le disque du nœud `minikube`**. Un pod placé sur un autre nœud ne verrait pas les données.
> On force donc le pod sur ce nœud. En production, on utilise un **stockage réseau** (disque cloud, Ceph, NFS…)
> qui suit le pod sur n'importe quel nœud : ce `nodeSelector` n'est alors plus nécessaire.

### Que devient le volume quand on supprime le PVC ?

```bash
kubectl get pv -o custom-columns=NOM:.metadata.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,STATUT:.status.phase
kubectl delete pod ecrivain
kubectl delete pvc donnees
kubectl get pv
```

**✅ Résultat attendu** : avec la politique `Delete`, le PV (et les données) **disparaissent avec le PVC**.

> [!NOTE]
> Pour des données précieuses, on utilise une StorageClass en `Retain` : le PV est conservé après suppression du PVC,
> et un administrateur décide quoi en faire.

> [!IMPORTANT]
> **🏁 Checkpoint** — Associez chaque rôle : *« je demande 1 Gi »*, *« je suis 1 Gi réel sur un disque »*,
> *« je fabrique des volumes à la demande »* → PVC, PV, StorageClass.

---

## 🧹 Nettoyage

```bash
kubectl delete pod web-config --ignore-not-found
kubectl delete configmap app-config
# On garde le Secret db-secret pour l'exercice 3
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Créez une ConfigMap à partir d'un fichier `default.conf` nginx (qui répond « Bonjour ConfigMap » sur `/`)
et montez-la dans `/etc/nginx/conf.d`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Montez le Secret `db-secret` **en fichiers** dans `/etc/secrets` d'un pod busybox, et affichez le contenu.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Lancez PostgreSQL avec le Secret **et** un PVC, insérez une ligne, supprimez le pod, recréez-le : la ligne est-elle toujours là ?

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- **ConfigMap** = configuration non sensible ; **Secret** = sensible (base64 ≠ chiffrement → RBAC, outils dédiés).
- Injection : **`env` / `envFrom`** (lues au démarrage) ou **volume** (fichiers mis à jour à chaud).
- **PVC** (la demande) → **PV** (le volume réel) ← **StorageClass** (provisionnement dynamique).
- Le stockage local (hostPath) est lié à **un nœud** ; en production, stockage **réseau**.
- Politique de récupération : `Delete` (défaut des classes dynamiques) ou `Retain`.

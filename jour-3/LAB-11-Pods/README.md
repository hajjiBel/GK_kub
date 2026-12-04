# LAB-11 — Les Pods en YAML : créer, organiser, déboguer

> **Jour 3 · ⏱ 45 min · Niveau ★★☆**

## 🎯 Objectifs

- Écrire un **manifeste YAML** de Pod et l'appliquer avec `kubectl apply`.
- Organiser les objets avec des **labels**, des **sélecteurs** et des **annotations**.
- Créer un pod **multi-conteneurs** (pattern *sidecar*).
- Diagnostiquer les 3 pannes les plus fréquentes : `ImagePullBackOff`, `CrashLoopBackOff`, `Pending`.

---

## 🧠 Le concept en 3 minutes

### Le Pod : la plus petite unité de Kubernetes

Kubernetes ne lance jamais un conteneur « tout seul » : il lance des **Pods**. Un Pod est une **enveloppe** autour d'un
ou plusieurs conteneurs qui **partagent la même adresse IP** et peuvent **partager des volumes**.

```mermaid
flowchart TB
    subgraph POD["🫛 Pod 'web' — IP 10.244.1.7"]
        C1["📦 nginx<br/>:80"]
        C2["📦 sidecar<br/>(collecte de logs)"]
        V[("volume partagé")]
        C1 --- V
        C2 --- V
        C1 <-->|"localhost"| C2
    end
```

> 🫛 **Analogie** : le Pod est une **cosse de petits pois**. Les petits pois (conteneurs) d'une même cosse vivent ensemble,
> naissent et meurent ensemble, et partagent la même cosse (réseau, volumes). Dans 90 % des cas : **un seul pois par cosse**.

> [!NOTE]
> Vous avez déjà vu ce principe au LAB-02 (exercice 1) : deux conteneurs Docker partageant le même namespace réseau.
> Un Pod, c'est exactement ça, géré automatiquement.

### Le manifeste YAML : 4 rubriques, toujours les mêmes

```yaml
apiVersion: v1          # ① quelle version de l'API ?
kind: Pod               # ② quel type d'objet ?
metadata:               # ③ comment s'appelle-t-il ? quelles étiquettes ?
  name: web
  labels:
    app: web
spec:                   # ④ quel est l'ÉTAT VOULU ?
  containers:
    - name: nginx
      image: nginx:1.27-alpine
```

### Comment les objets s'organisent

Les objets Kubernetes ne se connaissent **pas par leur nom** mais par leurs **labels** : un objet en « sélectionne »
d'autres grâce à un **sélecteur**.

```mermaid
flowchart LR
    D["Deployment<br/>selector: app=web"] -->|crée et gère| RS["ReplicaSet"] -->|crée| P1["Pod<br/>app=web"] & P2["Pod<br/>app=web"]
    S["Service<br/>selector: app=web"] -.->|envoie le trafic vers| P1 & P2
    CM["ConfigMap / Secret"] -.->|config injectée| P1
    PVC["PersistentVolumeClaim"] -.->|stockage monté| P1
```

| | **Labels** | **Annotations** |
|---|---|---|
| Rôle | **identifier et sélectionner** des objets | **documenter**, informer des outils |
| Utilisés par les sélecteurs ? | ✅ oui | ❌ non |
| Exemples | `app: taskflow`, `env: prod`, `tier: back` | `owner: equipe-web`, `description: …` |

---

## 01 · Mon premier Pod en YAML — ⏱ 8 min

**📄 Fichier : `pod-web.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: web
  labels:
    app: web
    env: dev
  annotations:
    description: "Mon premier pod écrit en YAML"
spec:
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      ports:
        - containerPort: 80
```

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab11 && cd ~/labs/lab11
nano pod-web.yaml
kubectl apply -f pod-web.yaml
kubectl get pods --show-labels
kubectl describe pod web | head -20
```

**✅ Résultat attendu**

```text
pod/web created
NAME   READY   STATUS    RESTARTS   AGE   LABELS
web    1/1     Running   0          5s    app=web,env=dev
```

> [!WARNING]
> Le YAML est **sensible à l'indentation** : 2 espaces, **jamais de tabulation**. Le tiret `-` indique un élément de liste.
> En cas d'erreur, `kubectl apply --dry-run=server -f fichier.yaml` vérifie le fichier sans rien créer.

> [!TIP]
> Dans `nano`, `Alt+Shift+3` affiche les numéros de ligne, pratique pour retrouver la ligne indiquée par une erreur.

---

## 02 · `apply` : modifier un objet existant — ⏱ 6 min

Modifiez `pod-web.yaml` : passez le label `env` à `test`, puis réappliquez.

**🖥️ Terminal**

```bash
sed -i 's/env: dev/env: test/' pod-web.yaml
kubectl apply -f pod-web.yaml
kubectl get pod web --show-labels
```

**✅ Résultat attendu** : `pod/web configured` et le label `env=test`.

Maintenant, essayez de changer le **port** du conteneur (`containerPort: 8080`) et réappliquez :

```bash
sed -i 's/containerPort: 80/containerPort: 8080/' pod-web.yaml
kubectl apply -f pod-web.yaml
```

**✅ Résultat attendu** : un refus.

```text
The Pod "web" is invalid: spec: Forbidden: pod updates may not change fields other than `spec.containers[*].image`, ...
```

> [!NOTE]
> La plupart des champs d'un Pod sont **immuables** : un Pod n'est pas fait pour être modifié, mais **remplacé**.
> C'est le travail des **Deployments** (LAB-14), qui recréent les pods pour vous.

```bash
sed -i 's/containerPort: 8080/containerPort: 80/' pod-web.yaml
kubectl delete pod web
```

---

## 03 · Labels et sélecteurs — ⏱ 10 min

Créons plusieurs pods en **un seul fichier** (les documents sont séparés par `---`) :

**📄 Fichier : `pods-labels.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: front-dev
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

> [!NOTE]
> `{ clé: valeur }` et `[ … ]` sont la **forme compacte** du YAML (identique au JSON). Pratique pour des listes courtes.

**🖥️ Terminal**

```bash
kubectl apply -f pods-labels.yaml
kubectl get pods -L tier,env                      # afficher des labels en colonnes
kubectl get pods -l env=prod                      # égalité
kubectl get pods -l tier=front,env=dev            # ET logique
kubectl get pods -l 'env in (dev,test)'           # ensemble
kubectl get pods -l 'tier!=back'                  # différent
```

**✅ Résultat attendu** pour `-l env=prod` :

```text
NAME         READY   STATUS    RESTARTS   AGE
back-prod    1/1     Running   0          20s
front-prod   1/1     Running   0          20s
```

Ajouter, modifier, supprimer des labels et annotations **en ligne de commande** :

```bash
kubectl label pod front-dev version=v1                    # ajout
kubectl label pod front-dev version=v2 --overwrite        # modification
kubectl label pod front-dev version-                      # suppression (tiret final)
kubectl annotate pod back-prod owner="equipe-data"
kubectl describe pod back-prod | grep -A2 Annotations
```

Agir sur un **groupe** entier grâce aux labels :

```bash
kubectl delete pods -l env=dev
kubectl get pods
```

**✅ Résultat attendu** : seuls `front-prod` et `back-prod` restent.

> [!IMPORTANT]
> **🏁 Checkpoint** — Écrivez la commande qui liste les pods de l'application `shop` qui ne sont **pas** en production.

```bash
kubectl delete -f pods-labels.yaml --ignore-not-found
```

---

## 04 · Un pod multi-conteneurs (sidecar) — ⏱ 10 min

Un conteneur **principal** (nginx) écrit ses journaux dans un volume ; un conteneur **sidecar** les lit et les affiche.

```mermaid
flowchart LR
    subgraph POD["Pod 'web-sidecar'"]
        N["nginx<br/>écrit access.log"] -->|"/var/log/nginx"| V[("emptyDir<br/>logs")]
        V -->|"/logs"| S["sidecar busybox<br/>tail -f access.log"]
    end
```

**📄 Fichier : `pod-sidecar.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: web-sidecar
  labels:
    app: web-sidecar
spec:
  volumes:
    - name: logs
      emptyDir: {}               # volume vide, vit aussi longtemps que le pod
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      volumeMounts:
        - name: logs
          mountPath: /var/log/nginx
    - name: sidecar
      image: busybox:1.36
      command: ["sh", "-c", "touch /logs/access.log; tail -f /logs/access.log"]
      volumeMounts:
        - name: logs
          mountPath: /logs
```

**🖥️ Terminal**

```bash
kubectl apply -f pod-sidecar.yaml
kubectl get pod web-sidecar
```

**✅ Résultat attendu** : `READY 2/2` — deux conteneurs prêts dans le pod.

Générez du trafic **depuis le sidecar**, via `localhost` (ils partagent le réseau !) :

```bash
kubectl exec web-sidecar -c sidecar -- wget -qO- http://localhost:80 > /dev/null
kubectl exec web-sidecar -c sidecar -- wget -qO- http://localhost:80/page-inexistante 2>/dev/null
kubectl logs web-sidecar -c sidecar
```

**✅ Résultat attendu** : deux lignes de log nginx (une `200`, une `404`), affichées par le **sidecar**.

```text
127.0.0.1 - - [04/Dec/2026:10:12:01 +0000] "GET / HTTP/1.1" 200 615 "-" "Wget" "-"
127.0.0.1 - - [04/Dec/2026:10:12:03 +0000] "GET /page-inexistante HTTP/1.1" 404 153 "-" "Wget" "-"
```

> [!TIP]
> Dans un pod multi-conteneurs, précisez **toujours** le conteneur avec **`-c <nom>`** pour `logs` et `exec`.

```bash
kubectl delete pod web-sidecar
```

---

## 05 · Diagnostiquer les pods en panne — ⏱ 10 min

Trois pods cassés vous attendent. Pour chacun : **observez**, **trouvez la cause**, **corrigez**.

**📄 Fichier : `pods-casses.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: panne-1
spec:
  containers:
    - name: web
      image: nginx:1.27-alpien          # 🐛
---
apiVersion: v1
kind: Pod
metadata:
  name: panne-2
spec:
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c", "echo 'Démarrage…'; echo 'ERREUR : fichier /config/app.conf introuvable'; exit 1"]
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
          cpu: "50"                      # 🐛
```

**🖥️ Terminal**

```bash
kubectl apply -f pods-casses.yaml
sleep 20
kubectl get pods
```

**✅ Résultat attendu**

```text
NAME      READY   STATUS             RESTARTS      AGE
panne-1   0/1     ImagePullBackOff   0             20s
panne-2   0/1     CrashLoopBackOff   2 (15s ago)   20s
panne-3   0/1     Pending            0             20s
```

### La démarche de diagnostic

```mermaid
flowchart TD
    A["kubectl get pods<br/>quel STATUS ?"] --> B{Pending ?}
    B -->|oui| B1["describe → Events<br/>le scheduler ne trouve pas de nœud<br/>(ressources, nodeSelector…)"]
    B -->|non| C{ImagePullBackOff<br/>ErrImagePull ?}
    C -->|oui| C1["describe → Events<br/>nom/tag d'image, registry, droits"]
    C -->|non| D{CrashLoopBackOff ?}
    D -->|oui| D1["logs --previous<br/>l'application plante au démarrage"]
    D -->|non| E["Running mais 0/1 ?<br/>→ readiness probe (LAB-12)"]
```

**Panne 1**

```bash
kubectl describe pod panne-1 | tail -8
```

> 💬 *Diagnostic et correction — vu en correction collective avec le formateur.*

**Panne 2**

```bash
kubectl logs panne-2
kubectl logs panne-2 --previous
kubectl describe pod panne-2 | grep -E "State|Reason|Exit Code|Restart"
```

> 💬 *Diagnostic et correction — vu en correction collective avec le formateur.*

**Panne 3**

```bash
kubectl describe pod panne-3 | tail -5
```

> 💬 *Diagnostic et correction — vu en correction collective avec le formateur.*

> [!IMPORTANT]
> **🏁 Checkpoint** — Pour chaque statut, quelle est la **première** commande à taper ?
> `Pending` → … · `ImagePullBackOff` → … · `CrashLoopBackOff` → …

```bash
kubectl delete -f pods-casses.yaml --ignore-not-found
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Générez le YAML d'un pod `redis` avec `kubectl run --dry-run=client -o yaml`, enregistrez-le dans un fichier,
ajoutez les labels `app: cache` et `tier: back`, puis appliquez-le.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Ajoutez au pod `web` une variable d'environnement `MESSAGE=bonjour` et vérifiez-la avec `kubectl exec … -- env`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Créez un pod avec un **initContainer** qui écrit une page `index.html` dans un `emptyDir` avant le démarrage de nginx.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Un **Pod** = un ou plusieurs conteneurs partageant **IP** et **volumes** ; le plus souvent, un seul conteneur.
- Manifeste : **`apiVersion`, `kind`, `metadata`, `spec`** ; `kubectl apply -f` crée **ou** met à jour.
- Les objets se relient par **labels + sélecteurs** (`-l`, `-L`, `--show-labels`) ; les annotations documentent.
- Multi-conteneurs : toujours **`-c`** pour `logs` / `exec`.
- Pannes : `Pending` → *describe* ; `ImagePullBackOff` → *describe* (image) ; `CrashLoopBackOff` → *logs --previous*.

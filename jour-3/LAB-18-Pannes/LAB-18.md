<h1 align="center">LAB 18 — Simulation de pannes et troubleshooting</h1>

<p align="center"><em>Cinq composants en panne après une mise en production : observez, comprenez, corrigez, et prouvez que c'est réparé.</em></p>

<p align="center"><b>Jour 3</b> · ⏱ 20 min · Niveau ★★★ · En binôme : un « enquêteur » au clavier, un « greffier » qui note</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- appliquer une **démarche de diagnostic** méthodique sur un environnement en panne ;
- associer chaque **symptôme** à la **commande** qui révèle sa cause ;
- corriger une panne en modifiant le **bon champ** de l'objet ;
- **vérifier** la correction et proposer une **mesure préventive**.

---

## 1. Mise en situation

> 🎫 **Ticket d'incident** — *« Depuis la dernière mise en production, l'application Boutique (namespace `pannes`) est
> très instable : la page d'accueil, le catalogue, le panier, le paiement et les rapports ne fonctionnent pas. Merci de
> rétablir le service au plus vite. »*

Vous êtes d'astreinte. Vous n'avez pas les manifestes sous les yeux : comme en production, vous partez de **ce que
vous voyez** dans le cluster.

| Rôle | Mission |
|---|---|
| Enquêteur | tape les commandes et annonce ce qu'il observe |
| Greffier | remplit la feuille d'incident et vérifie que la démarche est respectée |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube, contexte `minikube`. Travaillez dans `~/labs/lab18`.

---

## 2. Notions théoriques

### 2.1 La démarche en cinq temps

> **Règle d'or** : on ne corrige **rien** avant d'avoir **observé** et **compris**. On part du symptôme et on descend
> couche par couche.

![Démarche de diagnostic et indices fréquents](img/lab18-methode.svg)

### 2.2 Du symptôme à la cause

| Statut ou symptôme | Commande clé | Cause fréquente |
|---|---|---|
| `Pending` | `kubectl describe pod` → *FailedScheduling* | requests trop élevées, nodeSelector, PVC non lié |
| `ImagePullBackOff` / `ErrImagePull` | `kubectl describe pod` → *Failed to pull image* | nom ou tag d'image faux, registry privé |
| `CrashLoopBackOff` | `kubectl logs <pod> --previous` | l'application plante (configuration, dépendance) |
| `CreateContainerConfigError` | `kubectl describe pod` | ConfigMap ou Secret introuvable |
| `Running` mais `0/1` | `kubectl describe pod` → *Readiness probe failed* | sonde : mauvais port ou chemin |
| `1/1` mais le Service ne répond pas | `kubectl get endpointslices -l kubernetes.io/service-name=<svc>` | **sélecteur ≠ labels**, mauvais `targetPort` |

### 2.3 Corriger proprement

| Commande | Usage |
|---|---|
| `kubectl set image deployment/<d> <conteneur>=<image>` | changer une image |
| `kubectl patch <type> <nom> -p '{…}'` | modifier un champ précis, en une ligne |
| `kubectl edit <type> <nom>` | ouvrir l'objet dans un éditeur (`export KUBE_EDITOR=nano`) |
| `kubectl create configmap …` | créer un objet manquant |

> [!WARNING]
> Toute correction faite à chaud doit ensuite être **reportée dans les manifestes** versionnés, sinon le prochain
> `kubectl apply` réintroduira la panne.

---

## 3. Énoncé

1. Déployez l'application Boutique en panne.
2. Faites l'état des lieux de tous ses composants.
3. Suivez l'enquête guidée sur le composant `boutique`.
4. Menez seul l'enquête sur les quatre autres composants et remplissez la feuille d'incident.
5. Vérifiez la résolution avec le script de contrôle.
6. Proposez une mesure préventive pour chaque panne.

---

## 4. Réalisation pas à pas

### Étape 1 — Déclencher l'incident

Le fichier `pannes.yaml` crée le namespace `pannes` et cinq composants (un Deployment et un Service chacun), tous
défectueux d'une manière différente. Comme en production, **ne lisez pas** le fichier avant la fin de l'enquête.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab18 && cd ~/labs/lab18
cp ~/k8s-debutant/jour-3/LAB-18-Pannes/manifestes/pannes.yaml .
kubectl apply -f pannes.yaml
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
namespace/pannes created
deployment.apps/boutique created
service/boutique created
… (cinq Deployments et cinq Services)
```

### Étape 2 — L'état des lieux

La première étape de la démarche est d'**observer** l'ensemble avant de plonger dans un composant : quels Pods ne sont
pas prêts, quels Services n'ont pas d'adresse. Un composant peut avoir des Pods sains et pourtant être inaccessible.

> [!IMPORTANT]
> 🔮 **Prédiction** — Les cinq composants vont-ils tous montrer un Pod en erreur dans `kubectl get pods` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sleep 30
kubectl get deploy,pods -n pannes
kubectl get endpointslices -n pannes
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : plusieurs pannes (voulues)}}$

```text
NAME                        READY   UP-TO-DATE   AVAILABLE
deployment.apps/boutique    0/2     2            0
deployment.apps/catalogue   2/2     2            2
deployment.apps/paiement    0/1     1            0
deployment.apps/panier      0/1     1            0
deployment.apps/rapport     0/1     1            0
NAME                             READY   STATUS                       RESTARTS
pod/boutique-7d9f8b6c5-4kx2p     0/1     ImagePullBackOff             0
pod/catalogue-5c8d7f9b4-p8zt4    1/1     Running                      0
pod/paiement-6b7c9d8f5-q2c7d     0/1     CreateContainerConfigError   0
pod/panier-8f9c7d6b5-z5r2w       0/1     Running                      0
pod/rapport-9d8c7b6f5-m4n8b      0/1     Pending                      0
NAME              ADDRESSTYPE   PORTS   ENDPOINTS
boutique-…        IPv4          80      <unset>
catalogue-…       IPv4          <unset> <unset>
…
```

🔍 **Lecture du résultat**

- ❌ Quatre statuts différents : chacun oriente vers une commande précise (section 2.2).
- ⚠️ `catalogue` est **2/2** et pourtant son EndpointSlice est vide : la panne la plus sournoise.

### Étape 3 — Enquête guidée : `boutique`

Pour un `ImagePullBackOff`, la cause est dans les **événements** du Pod : le kubelet y indique l'image qu'il n'a pas pu
télécharger et pourquoi. On corrige ensuite l'image du Deployment, qui crée de nouveaux Pods avec la bonne image.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl describe pod -n pannes -l app=boutique | grep -E "Image:|Failed" | head -3
kubectl set image deployment/boutique -n pannes nginx=nginx:1.27-alpine
kubectl rollout status deployment boutique -n pannes
kubectl get endpointslices -n pannes -l kubernetes.io/service-name=boutique
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
    Image:          nginx:1.27-alpinee
  Warning  Failed     …  Failed to pull image "nginx:1.27-alpinee": … not found
deployment "boutique" successfully rolled out
NAME             ADDRESSTYPE   PORTS   ENDPOINTS
boutique-x7k2p   IPv4          80      10.244.1.21,10.244.2.17
```

🔍 **Lecture du résultat**

| Étape de la démarche | Pour `boutique` |
|---|---|
| 1. Symptôme | `ImagePullBackOff`, Deployment `0/2` |
| 2. Commande décisive | `kubectl describe pod` → *Failed to pull image* |
| 3. Cause | faute de frappe dans le tag : `alpinee` |
| 4. Correction | `kubectl set image deployment/boutique nginx=nginx:1.27-alpine` |
| 5. Preuve | `2/2`, deux adresses dans l'EndpointSlice |

### Étape 4 — À vous : les quatre autres composants

Appliquez la même démarche à `catalogue`, `panier`, `paiement` et `rapport`. Pour chaque composant, le greffier
remplit une ligne ; l'enquêteur n'applique une correction qu'une fois la cause **écrite**.

| Composant | 1. Symptôme | 2. Commande décisive | 3. Cause | 4. Correction | 5. Preuve |
|---|---|---|---|---|---|
| `catalogue` | | | | | |
| `panier` | | | | | |
| `paiement` | | | | | |
| `rapport` | | | | | |

> [!TIP]
> Pistes : pour un Service sans adresse, comparez `kubectl get svc <nom> -n pannes -o jsonpath='{.spec.selector}'` et
> `kubectl get pods -n pannes --show-labels`. Pour un champ dans une liste, `kubectl patch --type=json` avec un chemin
> comme `/spec/template/spec/containers/0/…` est le plus sûr.

### Étape 5 — Vérifier la résolution

Une panne n'est résolue que lorsqu'on l'a **prouvé**. Ce script vérifie pour chaque composant qu'au moins un Pod est
prêt **et** que son Service a au moins une adresse prête.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
for app in boutique catalogue panier paiement rapport; do
  ready=$(kubectl get deploy $app -n pannes -o jsonpath='{.status.readyReplicas}')
  ep=$(kubectl get endpointslices -n pannes -l kubernetes.io/service-name=$app \
       -o jsonpath='{.items[*].endpoints[?(@.conditions.ready==true)].addresses[0]}')
  if [ -n "$ready" ] && [ -n "$ep" ]; then echo "✅ $app"; else echo "❌ $app (ready=${ready:-0}, endpoints=${ep:-aucun})"; fi
done
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu (une fois tout corrigé)}}$

```text
✅ boutique
✅ catalogue
✅ panier
✅ paiement
✅ rapport
```

### Étape 6 — Débriefing et prévention

Corriger ne suffit pas : il faut éviter que la panne se reproduise. Pour chaque composant, cherchez la **mesure
préventive** qui l'aurait détectée **avant** la production : relecture des manifestes, `kubectl apply --dry-run=server`,
tests en préproduction, déploiement progressif avec readiness probe, supervision et alertes (LAB 17).

| Composant | Mesure préventive proposée |
|---|---|
| `boutique` | |
| `catalogue` | |
| `panier` | |
| `paiement` | |
| `rapport` | |

---

## 5. Exercice

### 5.1 Défi : créez votre propre panne

Dans un namespace `defi`, déployez une application qui contient **une** panne de votre invention, différente de
celles de ce lab. Échangez avec le binôme voisin : chacun diagnostique la panne de l'autre en suivant la démarche.

| N° | Exigence |
|---|---|
| E1 | La panne se manifeste par un symptôme observable avec `kubectl get` |
| E2 | Elle se diagnostique avec une seule commande décisive |
| E3 | Vous savez expliquer la mesure préventive qui l'aurait évitée |

### 5.2 Questions

1. Pourquoi ne faut-il rien corriger avant d'avoir compris la cause ?
2. Un Deployment est `2/2` mais son Service ne répond pas : quelles sont les deux causes les plus probables ?
3. Quelle différence entre `CrashLoopBackOff` et `CreateContainerConfigError` ?
4. Pourquoi faut-il reporter une correction à chaud dans les manifestes versionnés ?

---

## 6. Nettoyage

> [!CAUTION]
> Supprime le namespace `pannes` et tout son contenu.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete namespace pannes
kubectl delete namespace defi --ignore-not-found
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Démarche | observer → diagnostiquer → expliquer → corriger → vérifier |
| Premières commandes | `get` (vue d'ensemble), `describe` (événements), `logs --previous` (application) |
| Service muet | `get endpointslices` : sélecteur ≠ labels, ou aucun Pod prêt |
| Correction | le **bon champ**, puis report dans les manifestes versionnés |
| Prévention | dry-run, revue, préproduction, readiness, supervision |

# LAB-18 — Simulation de pannes et troubleshooting

> **Jour 3 · ⏱ 20 min · Niveau ★★★ · En binôme : un « enquêteur » au clavier, un « greffier » qui note**

## 🎯 Objectifs

- Appliquer une **démarche de diagnostic méthodique** sur un environnement « de production » en panne.
- Reconnaître les **symptômes** et utiliser la **bonne commande** pour chaque type d'incident.
- Corriger, puis **vérifier** la correction.

---

## 🧠 La méthode

> 🕵️ **Règle d'or** : on ne corrige **rien** avant d'avoir **observé** et **compris**. On part du symptôme et on descend couche par couche.

```mermaid
flowchart TD
    S["🔎 Symptôme : « le site ne marche pas »"] --> A["1. kubectl get pods,deploy,svc -n pannes"]
    A --> B{"Le pod est-il<br/>Running et READY ?"}
    B -->|"Pending"| P["kubectl describe pod → Events<br/>ressources ? nodeSelector ? PVC ?"]
    B -->|"ImagePullBackOff"| I["describe → nom / tag de l'image"]
    B -->|"CrashLoopBackOff"| C["logs --previous"]
    B -->|"CreateContainerConfigError"| G["describe → ConfigMap / Secret manquant"]
    B -->|"Running mais 0/1"| R["describe → readiness probe"]
    B -->|"Running 1/1"| SV{"Le Service a-t-il<br/>des endpoints ?"}
    SV -->|"non"| L["comparer selector du Service<br/>et labels des pods"]
    SV -->|"oui"| N["tester depuis un pod client :<br/>DNS, port, NetworkPolicy"]
```

| Statut / symptôme | Commande clé | Cause fréquente |
|---|---|---|
| `Pending` | `describe pod` | ressources insuffisantes, nodeSelector, PVC non lié |
| `ImagePullBackOff` / `ErrImagePull` | `describe pod` | faute dans l'image ou le tag, registry privé |
| `CrashLoopBackOff` | `logs --previous` | l'application plante (config, dépendance) |
| `CreateContainerConfigError` | `describe pod` | ConfigMap ou Secret introuvable |
| `Running` mais `0/1` | `describe pod` | readiness probe en échec |
| Service sans réponse | `get endpointslices` | **selector ≠ labels**, mauvais `targetPort` |

---

## 01 · Déclencher l'incident — ⏱ 2 min

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab18 && cd ~/labs/lab18
cp ~/k8s-debutant/jour-3/LAB-18-Pannes/manifestes/pannes.yaml .
kubectl apply -f pannes.yaml
```

> [!WARNING]
> Ne lisez **pas** le fichier `pannes.yaml` avant d'avoir fini l'enquête : en production, on n'a souvent pas les manifestes sous les yeux !

**Le ticket d'incident** :

> 🎫 *« Depuis la dernière mise en production, l'application « Boutique » (namespace `pannes`) est très instable : la page d'accueil,
> le catalogue, le panier, le paiement et les rapports ne fonctionnent pas. Merci de rétablir le service au plus vite. »*

---

## 02 · Enquêter et corriger — ⏱ 15 min

Remplissez ce tableau pour chacun des 5 composants :

| Composant | Symptôme observé | Commande utilisée | Cause | Correction appliquée |
|---|---|---|---|---|
| `boutique` | | | | |
| `catalogue` | | | | |
| `panier` | | | | |
| `paiement` | | | | |
| `rapport` | | | | |

Point de départ :

```bash
kubectl get deploy,pods,svc -n pannes
kubectl get endpointslices -n pannes
```

> [!TIP]
> Pour corriger : `kubectl edit deployment <nom> -n pannes` (ouvre l'éditeur), `kubectl set image …`, `kubectl patch …`,
> ou créez l'objet manquant. Tapez `export KUBE_EDITOR=nano` si vous préférez nano à vi.

### Comment savoir si c'est réparé ?

Ce script vérifie chaque composant :

```bash
for app in boutique catalogue panier paiement rapport; do
  ready=$(kubectl get deploy $app -n pannes -o jsonpath='{.status.readyReplicas}')
  ep=$(kubectl get endpointslices -n pannes -l kubernetes.io/service-name=$app -o jsonpath='{.items[*].endpoints[?(@.conditions.ready==true)].addresses[0]}')
  if [ -n "$ready" ] && [ -n "$ep" ]; then echo "✅ $app"; else echo "❌ $app (ready=${ready:-0}, endpoints=${ep:-aucun})"; fi
done
```

**✅ Résultat attendu (à la fin)** : 5 lignes ✅.

---

## 🔑 Solutions (à ouvrir seulement après l'enquête)

> 💬 *boutique — ImagePullBackOff — vu en correction collective avec le formateur.*

> 💬 *catalogue — pods OK mais Service sans endpoints — vu en correction collective avec le formateur.*

> 💬 *panier — Running mais 0/1 (readiness) — vu en correction collective avec le formateur.*

> 💬 *paiement — CreateContainerConfigError — vu en correction collective avec le formateur.*

> 💬 *rapport — Pending — vu en correction collective avec le formateur.*

---

## 03 · Débriefing — ⏱ 3 min

> [!IMPORTANT]
> **🏁 Checkpoint collectif** — Quelle panne avez-vous mis le plus de temps à trouver ? Pourquoi ?
> Quelle **mesure préventive** aurait évité chacune d'elles ? *(revue de code des manifestes, `kubectl apply --dry-run=server`,
> tests en préproduction, déploiement progressif avec readiness probe, supervision et alertes…)*

---

## 🧹 Nettoyage

```bash
kubectl delete namespace pannes
```

---

## 🏋️ Exercice pour aller plus loin

Inventez **votre** panne (un autre champ mal renseigné), appliquez-la dans un namespace `defi`, et échangez avec votre voisin.

> 💬 *Idées — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- **Observer avant d'agir** : `get` → `describe` (Events) → `logs [--previous]` → `get endpointslices` → test depuis un pod client.
- Chaque statut oriente vers une cause : `Pending`, `ImagePullBackOff`, `CrashLoopBackOff`, `CreateContainerConfigError`, `0/1`.
- Un Service sans endpoints = **sélecteur et labels ne correspondent pas** (ou aucun pod prêt).
- Toujours **vérifier** après correction, et chercher la **mesure préventive**.

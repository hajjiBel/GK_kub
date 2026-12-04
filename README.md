# Kubernetes — Orchestrer et déployer des conteneurs

> **Support de formation · 3 jours / 21 h · 11 stagiaires · niveau débutant**
> Programme 1.2 — des fondamentaux Docker jusqu'au déploiement et à la supervision sur Kubernetes.

---

## 📚 Comment utiliser ce support

Ce dépôt contient **19 labs** et **un atelier**, une **application fil rouge** (TaskFlow) et les **évaluations**.
Chaque lab suit la même structure :

| Section | Contenu |
|---|---|
| 🎯 **Objectifs** | ce que vous saurez faire à la fin du lab |
| **1. Mise en situation** | le besoin ou l'incident de l'équipe TaskFlow, et l'environnement du lab |
| **2. Notions théoriques** | chaque notion expliquée, avec tableaux comparatifs et figures |
| **3. Énoncé** | la liste des tâches à réaliser |
| **4. Réalisation pas à pas** | les étapes : explication du concept → prédiction → fichiers et commandes → résultat attendu → lecture du résultat |
| **5. Exercice** | une mission de diagnostic et un défi en autonomie, avec des questions |
| **6. Nettoyage** | remettre le cluster en état pour la suite |
| 📌 **À retenir** | la synthèse en tableaux |

### Les repères visuels

| Repère | Signification |
|---|---|
| 🖥️ **Commandes** | commandes à taper (copier-coller autorisé, mais lisez-les) |
| 📄 **Fichier** | fichier à créer ; il existe aussi dans le dossier `manifestes/` du lab |
| ✅ **Résultat attendu** | ce que vous devez observer |
| ❌ **Résultat attendu (voulu)** | une erreur provoquée volontairement, pour apprendre à la reconnaître |
| 🔍 **Lecture du résultat** | l'interprétation : ✅ attendu · ❌ échec · ⚠️ point de vigilance · ℹ️ information |
| `[!IMPORTANT]` 🔮 **Prédiction** | écrivez votre réponse **avant** d'exécuter, puis comparez |
| `[!NOTE]` | un complément pour comprendre |
| `[!TIP]` | un raccourci, une bonne pratique |
| `[!WARNING]` | un piège classique |
| `[!CAUTION]` | une action destructrice (suppression de données) |
| ⭐ **Bonus** | partie facultative si le temps manque |

> [!NOTE]
> **Deux éditions** : l'édition **formateur** contient en plus, dans chaque lab, un fichier `CORRIGE-FORMATEUR.md`
> (réponses aux prédictions, résolution des missions, solutions des défis), le `guide-formateur/` et les outils de
> génération (`tools/`). L'édition **participant** n'en contient aucun.

---

## 🗂️ Organisation du dépôt

```text
k8s-debutant/
├── README.md                  ← vous êtes ici
├── setup/                     ← scripts d'installation du poste
│   ├── 01-install-docker.sh
│   ├── 02-install-k8s-tools.sh
│   ├── 03-start-cluster.sh
│   ├── check-env.sh
│   └── cleanup.sh
├── app-fil-rouge/             ← application TaskFlow (API Python + frontend Nginx)
├── jour-1/                    ← LAB-01 à LAB-05 : Docker
├── jour-2/                    ← LAB-06 à LAB-10 : Compose, orchestrateurs, premiers pas Kubernetes
├── jour-3/                    ← LAB-11 à LAB-19 : Kubernetes en pratique
├── evaluations/               ← quiz de demi-journée, QCM final, grille d'évaluation pratique
├── guide-formateur/           ← (édition formateur) déroulé, pièges, réponses aux checkpoints
└── tools/                     ← (édition formateur) extraction des manifestes, édition participant
```

> [!NOTE]
> **Deux éditions** : ce dépôt est l'édition **formateur** (solutions incluses). L'édition **participant**, sans solutions ni guide,
> se génère avec `python3 tools/build_editions.py`.

---

## 🧭 Le fil rouge : TaskFlow

Tout au long de la formation, on fait vivre **la même application** : une liste de tâches.

```mermaid
flowchart LR
    U([👤 Navigateur]) -->|:8080| F[frontend<br/>Nginx]
    F -->|/api/| A[api<br/>Python Flask]
    A -->|tâches| D[(db<br/>PostgreSQL)]
    A -->|compteur de visites| C[(cache<br/>Redis)]
```

| Jour | Ce qu'on fait avec TaskFlow |
|---|---|
| Jour 1 | On construit l'image de l'API, on la versionne, on stocke ses données dans un volume |
| Jour 2 | On lance les 4 services d'un coup avec Docker Compose, on fait une mise à jour v1 → v2 |
| Jour 3 | On déploie TaskFlow sur Kubernetes : Deployments, Services, Ingress, probes, autoscaling, supervision |

L'API affiche toujours **sa version** et **le nom du conteneur qui répond** : c'est ce qui permet de *voir*
le load-balancing, le scaling et les mises à jour progressives.

---

## 🗓️ Programme et planning

### Jour 1 — Fondamentaux des conteneurs et de Docker

| Horaire | Activité | Support |
|---|---|---|
| 09:00 – 09:30 | Accueil, tour de table, vérification des postes | `setup/check-env.sh` |
| 09:30 – 10:15 | Cours : cloud, virtualisation, VM vs conteneurs, historique (chroot → LXC → Docker) | slides |
| 10:15 – 10:30 | ☕ Pause | |
| 10:30 – 11:15 | **LAB-01** Premiers conteneurs | [jour-1/LAB-01](jour-1/LAB-01-Premiers-conteneurs/LAB-01.md) |
| 11:15 – 12:20 | Cours : namespaces, cgroups, couches + **LAB-02** Sous le capot | [jour-1/LAB-02](jour-1/LAB-02-Namespaces-Cgroups/LAB-02.md) |
| 12:20 – 12:30 | 📝 Quiz J1 matin | [evaluations](evaluations/quiz-J1-matin.md) |
| 13:30 – 15:00 | Cours : images, registry + **LAB-03** Images et Dockerfile | [jour-1/LAB-03](jour-1/LAB-03-Images-Dockerfile/LAB-03.md) |
| 15:00 – 15:15 | ☕ Pause | |
| 15:15 – 16:05 | **LAB-04** Données : volumes, bind mounts, tmpfs | [jour-1/LAB-04](jour-1/LAB-04-Volumes/LAB-04.md) |
| 16:05 – 16:50 | **LAB-05** Réseaux Docker | [jour-1/LAB-05](jour-1/LAB-05-Reseaux/LAB-05.md) |
| 16:50 – 17:00 | 📝 Quiz J1 après-midi | [evaluations](evaluations/quiz-J1-apres-midi.md) |

### Jour 2 — Multi-conteneurs avec Docker Compose, puis découverte de Kubernetes

| Horaire | Activité | Support |
|---|---|---|
| 09:00 – 09:30 | Cours : CaaS vs IaaS vs PaaS, bénéfices et limites | slides |
| 09:30 – 10:15 | **LAB-06** Docker Compose : premiers pas | [jour-2/LAB-06](jour-2/LAB-06-Compose-premiers-pas/LAB-06.md) |
| 10:15 – 10:30 | ☕ Pause | |
| 10:30 – 11:45 | **LAB-07** Stack complète TaskFlow (API, BDD, cache, frontend) | [jour-2/LAB-07](jour-2/LAB-07-Compose-stack-complete/LAB-07.md) |
| 11:45 – 12:20 | Cours : stratégies de déploiement + **LAB-08** Mises à jour et versions | [jour-2/LAB-08](jour-2/LAB-08-Mises-a-jour-Compose/LAB-08.md) |
| 12:20 – 12:30 | 📝 Quiz J2 matin | [evaluations](evaluations/quiz-J2-matin.md) |
| 13:30 – 14:15 | **ATELIER** Choisir un orchestrateur + business case | [jour-2/ATELIER](jour-2/ATELIER-Choix-orchestrateur/ATELIER.md) |
| 14:15 – 14:45 | Cours : histoire, architecture et composants de Kubernetes, CNCF | slides |
| 14:45 – 15:00 | ☕ Pause | |
| 15:00 – 15:50 | **LAB-09** Installer Minikube et découvrir le dashboard | [jour-2/LAB-09](jour-2/LAB-09-Minikube-Dashboard/LAB-09.md) |
| 15:50 – 16:50 | **LAB-10** Premières commandes kubectl, API, namespaces, RBAC | [jour-2/LAB-10](jour-2/LAB-10-Kubectl-API/LAB-10.md) |
| 16:50 – 17:00 | 📝 Quiz J2 après-midi | [evaluations](evaluations/quiz-J2-apres-midi.md) |

### Jour 3 — Kubernetes : déployer, exposer, faire évoluer, superviser

| Horaire | Activité | Support |
|---|---|---|
| 09:00 – 09:20 | Cours : les objets Kubernetes et leurs relations | slides |
| 09:20 – 10:05 | **LAB-11** Pods en YAML, labels, débogage | [jour-3/LAB-11](jour-3/LAB-11-Pods/LAB-11.md) |
| 10:05 – 10:40 | **LAB-12** Maintenir TaskFlow disponible : sondes, ressources, arrêt propre *(parcours court ; complet : 80 min)* | [jour-3/LAB-12](jour-3/LAB-12-Probes-Ressources/LAB-12.md) |
| 10:40 – 10:50 | ☕ Pause | |
| 10:50 – 11:30 | **LAB-13** ConfigMaps, Secrets et volumes persistants | [jour-3/LAB-13](jour-3/LAB-13-Config-Stockage/LAB-13.md) |
| 11:30 – 12:20 | **LAB-14** ReplicaSets, Deployments, scaling et HPA | [jour-3/LAB-14](jour-3/LAB-14-Deployments-HPA/LAB-14.md) |
| 12:20 – 12:30 | 📝 Quiz J3 matin | [evaluations](evaluations/quiz-J3-matin.md) |
| 13:30 – 14:15 | **LAB-15** Services, DNS, Ingress, NetworkPolicy | [jour-3/LAB-15](jour-3/LAB-15-Services-Ingress/LAB-15.md) |
| 14:15 – 14:50 | **LAB-16** Stratégies de déploiement : rolling, rollback, blue-green, canary | [jour-3/LAB-16](jour-3/LAB-16-Strategies-deploiement/LAB-16.md) |
| 14:50 – 15:00 | ☕ Pause | |
| 15:00 – 15:40 | **LAB-17** Supervision : logs, métriques, Prometheus, Grafana | [jour-3/LAB-17](jour-3/LAB-17-Supervision/LAB-17.md) |
| 15:40 – 16:00 | **LAB-18** Simulation de pannes et troubleshooting | [jour-3/LAB-18](jour-3/LAB-18-Pannes/LAB-18.md) |
| 16:00 – 16:40 | **LAB-19** Cas pratique intégratif : TaskFlow sur Kubernetes | [jour-3/LAB-19](jour-3/LAB-19-Cas-integratif/LAB-19.md) |
| 16:40 – 17:00 | 📝 QCM final + tour de table | [evaluations](evaluations/QCM-final.md) |

> [!WARNING]
> Le jour 3 est dense pour un public débutant. Les parties marquées **⭐ Bonus** dans les labs
> peuvent être sautées sans casser la suite. Le guide formateur indique quoi couper en priorité.

> [!NOTE]
> Par rapport à l'ordre du programme, **les Deployments (LAB-14) passent avant les Services (LAB-15)** :
> un Service sert à exposer un *groupe* de pods, il est plus facile à comprendre quand on sait déjà
> en créer plusieurs. Tous les points du programme restent couverts.

---

## 💻 Environnement technique

Chaque poste (ou binôme) dispose d'**une VM Ubuntu 22.04 / 24.04 — 4 vCPU, 8 Go de RAM, 40 Go de disque**.

```mermaid
flowchart TB
    subgraph VM["🖥️ VM Ubuntu (4 vCPU / 8 Go)"]
        D[Docker Engine]
        subgraph MK["Cluster Minikube (driver docker, CNI Calico)"]
            CP["minikube<br/>control-plane"]
            W1["minikube-m02<br/>worker"]
            W2["minikube-m03<br/>worker"]
        end
        D --- MK
    end
    K[kubectl] --> CP
```

- **Jour 1 et matin du jour 2** : Docker et Docker Compose directement sur la VM.
- **À partir du LAB-09** : un cluster Minikube de **3 nœuds** (chaque nœud est un conteneur Docker).

### Installation rapide (fait par le formateur avant la session)

```bash
git clone <URL-du-depot> ~/k8s-debutant && cd ~/k8s-debutant/setup
bash 01-install-docker.sh      # puis se déconnecter / reconnecter
bash 02-install-k8s-tools.sh   # kubectl, minikube, helm
bash check-env.sh              # tout doit être vert
# Le cluster est démarré pendant le LAB-09 :
# bash 03-start-cluster.sh
```

> [!TIP]
> Si une VM n'a que 4 Go de RAM : `NODES=1 bash 03-start-cluster.sh`. Tous les labs fonctionnent
> sur 1 nœud ; seule la répartition des pods entre nœuds ne sera pas visible.

---

## 👥 Organisation pour 11 stagiaires

- **Recommandé** : 11 VM, un stagiaire = un poste. Les labs sont prévus pour être faits seul,
  avec des moments « comparez avec votre voisin ».
- **Si le programme impose les binômes** : 5 binômes + 1 trinôme. Alternez le clavier **à chaque lab**
  (le « pilote » tape, le « copilote » lit les consignes et répond aux checkpoints).
- Les ateliers de réflexion (ATELIER du jour 2, analyse du LAB-19) se font en **3 groupes de 3–4**.

---

## ✅ Évaluation

| Quand | Quoi | Fichier |
|---|---|---|
| Fin de chaque demi-journée | Quiz de 8 questions (auto-correction collective) | `evaluations/quiz-*.md` |
| Pendant les labs | Prédictions, lectures de résultats et missions de diagnostic | observation du formateur |
| Fin du jour 3 | Cas pratique intégratif (LAB-19) | `evaluations/grille-evaluation-pratique.md` |
| Fin du jour 3 | QCM final de 25 questions | `evaluations/QCM-final.md` |

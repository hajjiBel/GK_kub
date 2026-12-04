# ATELIER — Choisir un orchestrateur et construire un business case

> **Jour 2 · ⏱ 45 min · Travail en 3 groupes de 3–4 personnes · Aucune commande à taper**

## 🎯 Objectifs

- Situer le **CaaS** par rapport à l'IaaS et au PaaS.
- Comparer **Kubernetes, Docker Swarm, Nomad et Amazon ECS** sur des critères techniques et métier.
- **Justifier** un choix d'orchestrateur selon un contexte d'entreprise.
- Chiffrer grossièrement les **gains** d'une modernisation vers les conteneurs (business case).

---

## 🧠 Le concept en 5 minutes

### 1. Où se situe le CaaS ?

```mermaid
flowchart LR
    subgraph ON["Sur site"]
        o["Vous gérez TOUT"]
    end
    subgraph IAAS["IaaS"]
        i["Vous gérez : OS, runtime,<br/>app, données"]
    end
    subgraph CAAS["CaaS"]
        c["Vous gérez : conteneurs,<br/>app, données"]
    end
    subgraph PAAS["PaaS"]
        p["Vous gérez : code,<br/>données"]
    end
    ON --> IAAS --> CAAS --> PAAS
```

| Couche | Sur site | IaaS (VM EC2, Azure VM) | **CaaS** (AKS, EKS, GKE, ECS) | PaaS (Heroku, App Service) |
|---|---|---|---|---|
| Application & données | 👤 vous | 👤 vous | 👤 vous | 👤 vous |
| Conteneurs / runtime | 👤 vous | 👤 vous | 👤 **vous** (images) | ☁️ fournisseur |
| Orchestration | 👤 vous | 👤 vous | ☁️ **fournisseur** | ☁️ fournisseur |
| Système d'exploitation | 👤 vous | 👤 vous | ☁️ fournisseur | ☁️ fournisseur |
| Serveurs, réseau, stockage | 👤 vous | ☁️ fournisseur | ☁️ fournisseur | ☁️ fournisseur |

> 🍕 **Analogie de la pizza** : *Sur site* = vous faites tout à la maison. *IaaS* = vous louez une cuisine équipée.
> *CaaS* = on vous livre une pâte et un four, vous choisissez la garniture. *PaaS* = vous commandez la pizza, vous ne choisissez que la recette.

**CaaS — bénéfices** : agilité (déploiements en minutes), scalabilité, portabilité des images, densité → baisse des coûts d'exploitation (**OpEx**).
**CaaS — risques** : dépendance au fournisseur, complexité, **compétences** rares, sécurité des images à gérer.

### 2. Les orchestrateurs du marché

| Critère | **Kubernetes** | **Docker Swarm** | **Nomad** (HashiCorp) | **Amazon ECS** |
|---|---|---|---|---|
| Courbe d'apprentissage | ⚠️ élevée | ✅ faible | 🟡 moyenne | 🟡 moyenne |
| Fonctionnalités | ✅ très riches | 🟡 essentielles | 🟡 bonnes (+ VM, binaires) | ✅ riches (sur AWS) |
| Écosystème / communauté | ✅ immense (CNCF) | ❌ en déclin | 🟡 moyen | 🟡 AWS uniquement |
| Portabilité multi-cloud | ✅ partout (AKS, EKS, GKE, sur site) | ✅ | ✅ | ❌ AWS seulement |
| Ressources pour le faire tourner | ⚠️ importantes | ✅ légères | ✅ légères | ✅ géré par AWS |
| Offres managées | ✅ tous les clouds | ❌ | 🟡 HCP | ✅ (c'est un service AWS) |
| Marché de l'emploi | ✅ standard de fait | ❌ | 🟡 niche | 🟡 |

> [!NOTE]
> Kubernetes est devenu le **standard de fait** : plus de 8 organisations sur 10 qui utilisent des conteneurs
> l'utilisent ou l'évaluent (enquêtes annuelles de la CNCF). Mais « standard » ne veut pas dire « toujours le meilleur choix ».

---

## 📋 Partie A — Choisir un orchestrateur (25 min)

Chaque groupe reçoit **un scénario**. Utilisez la grille de notation ci-dessous, puis préparez une présentation de **3 minutes**.

### Scénario 1 — « La PME »
> Agence web de 15 personnes, 2 administrateurs système, 8 sites clients sur 3 serveurs.
> Budget limité, peu de temps pour se former. Besoin : déployer plus vite et redémarrer automatiquement les services.

### Scénario 2 — « La banque »
> 2 000 employés, 3 datacenters sur site + projet d'utiliser Azure. 150 microservices, exigences fortes de sécurité,
> d'audit et de haute disponibilité. Une équipe plateforme de 10 ingénieurs.

### Scénario 3 — « La startup »
> 25 personnes, 100 % sur AWS, croissance rapide. Veut se concentrer sur son produit, pas sur l'infrastructure.
> Pas d'équipe ops dédiée, les développeurs déploient eux-mêmes.

### Grille de notation (note de 1 à 5, multipliée par le poids que **vous** choisissez)

| Critère | Poids (1–3) | Kubernetes | Swarm | Nomad | ECS |
|---|---|---|---|---|---|
| Simplicité d'exploitation | | | | | |
| Fonctionnalités (scaling, rolling update, réseau, sécurité) | | | | | |
| Portabilité / multi-cloud / sur site | | | | | |
| Compétences disponibles (recrutement, formation) | | | | | |
| Coût (infrastructure + humain) | | | | | |
| Écosystème (outils, supervision, CI/CD) | | | | | |
| **Total pondéré** | | | | | |

### À présenter

1. L'orchestrateur choisi et **les 2 critères décisifs**.
2. Le principal **risque** du choix et comment le réduire.
3. Les **besoins** : combien de nœuds ? quelles compétences à acquérir ?

> 💬 *Éléments de correction (formateur) — vu en correction collective avec le formateur.*

---

## 💰 Partie B — Le business case de la modernisation (15 min)

**Contexte** : une entreprise fait tourner **40 applications** sur **40 VM** (une application par VM, utilisées à 15 % en moyenne).
Chaque VM coûte **120 €/mois**. Une mise en production prend **une demi-journée** à un administrateur (coût : 300 €) ;
il y en a **20 par mois**. Les pannes durent en moyenne **2 h**, et chaque heure d'indisponibilité coûte **2 000 €** ;
il y en a **3 par mois**.

Après passage aux conteneurs orchestrés, on estime :
- les 40 applications tiennent sur **8 nœuds** de **250 €/mois** (meilleure densité) ;
- une mise en production est **automatisée** : 30 minutes (coût : 30 €) ;
- grâce au redémarrage automatique et au rolling update, la durée moyenne des pannes tombe à **15 minutes**.
- coûts nouveaux : formation **15 000 €** (une fois) et **0,5 ETP** supplémentaire en plateforme (**2 500 €/mois**).

### Complétez le tableau

| Poste | Avant (€/mois) | Après (€/mois) | Gain (€/mois) |
|---|---|---|---|
| Infrastructure | 40 × 120 = | 8 × 250 = | |
| Mises en production | 20 × 300 = | 20 × 30 = | |
| Indisponibilité | 3 × 2 h × 2 000 = | 3 × 0,25 h × 2 000 = | |
| Équipe plateforme | 0 | 2 500 | |
| **Total** | | | |

**Questions** : quel est le gain mensuel ? En combien de mois la formation est-elle remboursée (*retour sur investissement*) ?
Quels **bénéfices non chiffrés** ajouteriez-vous dans la présentation à la direction ?

> 💬 *Correction — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- **CaaS** : le fournisseur gère l'orchestration, vous gérez vos images et vos applications.
- Kubernetes = standard de fait, très riche et portable, mais **exigeant** ; Swarm = simple ; Nomad = polyvalent ; ECS = simple mais lié à AWS.
- Le bon choix dépend du **contexte** : taille, compétences, cloud, exigences de sécurité.
- Un business case compare **coûts d'infrastructure, coûts humains et coûts des pannes**, et n'oublie pas la formation ni la transition.

<h1 align="center">ATELIER — Choisir un orchestrateur et construire un business case</h1>

<p align="center"><em>Kubernetes est le standard du marché, mais le contexte de l'entreprise décide. Argumentez un choix, puis chiffrez le gain d'une modernisation.</em></p>

<p align="center"><b>Jour 2</b> · ⏱ 45 min · 3 groupes de 3 à 4 personnes · Aucune commande à taper</p>

## 🎯 Objectifs

À la fin de cet atelier, vous saurez :

- situer le **CaaS** par rapport à l'IaaS et au PaaS ;
- comparer **Kubernetes, Docker Swarm, Nomad et Amazon ECS** sur des critères techniques et métier ;
- **justifier** un choix d'orchestrateur selon un contexte d'entreprise ;
- chiffrer les **gains** et les **coûts** d'une modernisation vers les conteneurs.

---

## 1. Mise en situation

Docker Compose a montré ses limites : un seul serveur, une coupure à chaque mise à jour (LAB 07 et 08). Trois entreprises
clientes demandent à votre équipe de conseil **quel orchestrateur adopter**, et la direction de l'une d'elles veut un
**business case** chiffré avant de financer le projet.

| Livrable | Durée |
|---|---|
| Une recommandation argumentée d'orchestrateur, présentée en 3 minutes | 25 min |
| Un business case chiffré de la modernisation | 15 min |
| Mise en commun | 5 min |

### Organisation

Formez **3 groupes**. Chaque groupe reçoit un scénario (étape 1), un rapporteur présente la recommandation.

---

## 2. Notions théoriques

### 2.1 IaaS, CaaS, PaaS : qui gère quoi ?

Plus on monte vers le PaaS, plus le fournisseur prend en charge de couches. Dans le **CaaS** (*Container as a
Service*), le fournisseur gère l'orchestrateur ; vous gérez vos images et vos applications.

![Répartition des responsabilités](img/atelier-responsabilites.svg)

| | Bénéfices | Risques et limites |
|---|---|---|
| CaaS | agilité (déploiement en minutes), scalabilité, portabilité des images, densité → baisse de l'**OpEx** | dépendance au fournisseur, complexité, compétences rares, sécurité des images à gérer |

> [!NOTE]
> **OpEx** (*operational expenditure*) : les dépenses de fonctionnement récurrentes (serveurs loués, temps
> d'exploitation, incidents), par opposition au **CapEx**, l'investissement initial (achat de serveurs).

### 2.2 Les orchestrateurs du marché

| Critère | Kubernetes | Docker Swarm | Nomad (HashiCorp) | Amazon ECS |
|---|---|---|---|---|
| Courbe d'apprentissage | ⚠️ élevée | ✅ faible | 🟡 moyenne | 🟡 moyenne |
| Fonctionnalités | ✅ très riches | 🟡 essentielles | 🟡 bonnes (+ VM, binaires) | ✅ riches, sur AWS |
| Écosystème | ✅ immense (CNCF) | ❌ en déclin | 🟡 moyen | 🟡 AWS uniquement |
| Portabilité multi-cloud | ✅ partout | ✅ | ✅ | ❌ AWS seulement |
| Ressources pour le faire tourner | ⚠️ importantes | ✅ légères | ✅ légères | ✅ géré par AWS |
| Offres managées | ✅ AKS, EKS, GKE… | ❌ | 🟡 HCP | ✅ (service AWS) |
| Marché de l'emploi | ✅ standard de fait | ❌ | 🟡 niche | 🟡 |

> [!IMPORTANT]
> Kubernetes est devenu le **standard de fait** : plus de 8 organisations sur 10 qui utilisent des conteneurs l'utilisent
> ou l'évaluent (enquêtes annuelles de la CNCF). Mais « standard » ne veut pas dire « toujours le meilleur choix ».

### 2.3 Construire un business case

Un business case compare la situation **avant** et **après** sur trois postes de coût — infrastructure, travail humain,
indisponibilité — puis ajoute les coûts **nouveaux** (formation, équipe plateforme) et calcule le **retour sur
investissement** : le nombre de mois nécessaires pour que les gains remboursent l'investissement.

---

## 3. Énoncé

1. Analysez le scénario de votre groupe.
2. Notez les quatre orchestrateurs avec une grille pondérée.
3. Préparez et présentez votre recommandation.
4. Complétez le business case et calculez le retour sur investissement.

---

## 4. Réalisation pas à pas

### Étape 1 — Analyser le scénario

Chaque scénario décrit une entreprise réelle par sa taille, ses compétences, son infrastructure et ses contraintes.
Avant de noter quoi que ce soit, relevez les **contraintes fortes** (ce qui est imposé) et les **priorités** (ce qui
compte le plus pour l'entreprise) : ce sont elles qui fixeront les poids de la grille.

| Scénario | Description |
|---|---|
| **1 — La PME** | Agence web de 15 personnes, 2 administrateurs système, 8 sites clients sur 3 serveurs. Budget limité, peu de temps pour se former. Besoin : déployer plus vite et redémarrer automatiquement les services. |
| **2 — La banque** | 2 000 employés, 3 datacenters + projet Azure. 150 microservices, exigences fortes de sécurité, d'audit et de haute disponibilité. Équipe plateforme de 10 ingénieurs. |
| **3 — La startup** | 25 personnes, 100 % sur AWS, croissance rapide. Veut se concentrer sur son produit ; pas d'équipe ops dédiée, les développeurs déploient eux-mêmes. |

> [!IMPORTANT]
> 🔮 **Prédiction** — Avant d'utiliser la grille, notez l'orchestrateur que votre intuition choisirait. Vous comparerez
> à la fin.

### Étape 2 — Noter avec une grille pondérée

Une grille pondérée rend le choix **explicite et discutable** : chaque critère reçoit un **poids** (1 à 3) selon les
priorités du scénario, et chaque orchestrateur une **note** (1 à 5). Le total pondéré est la somme des notes
multipliées par les poids.

| Critère | Poids (1–3) | Kubernetes | Swarm | Nomad | ECS |
|---|---|---|---|---|---|
| Simplicité d'exploitation | | | | | |
| Fonctionnalités (scaling, mises à jour, réseau, sécurité) | | | | | |
| Portabilité (multi-cloud, sur site) | | | | | |
| Compétences disponibles (recrutement, formation) | | | | | |
| Coût (infrastructure + humain) | | | | | |
| Écosystème (outils, supervision, CI/CD) | | | | | |
| **Total pondéré** | | | | | |

### Étape 3 — Présenter la recommandation

Une recommandation convaincante tient en trois points : le **choix** et ses deux critères décisifs, le principal
**risque** et la façon de le réduire, et les **besoins** à prévoir (nombre de nœuds, compétences à acquérir). Le
rapporteur dispose de 3 minutes.

| Point à présenter | Votre réponse |
|---|---|
| Orchestrateur choisi et 2 critères décisifs | |
| Principal risque et mesure pour le réduire | |
| Besoins : nœuds, compétences, formation | |
| Votre prédiction initiale était-elle confirmée ? | |

### Étape 4 — Le business case

**Situation actuelle** : 40 applications sur 40 VM (une par VM, utilisées à 15 % en moyenne), à **120 €/mois** chacune.
Une mise en production prend une demi-journée d'administrateur (**300 €**), **20 fois par mois**. Les pannes durent
en moyenne **2 h**, coûtent **2 000 €/h**, et surviennent **3 fois par mois**.

**Après passage aux conteneurs orchestrés** : les 40 applications tiennent sur **8 nœuds à 250 €/mois** ; une mise en
production est automatisée (**30 €**) ; grâce au redémarrage automatique et au rolling update, une panne dure en
moyenne **15 minutes**. Coûts nouveaux : formation **15 000 €** (une fois) et une demi-personne en équipe plateforme
(**2 500 €/mois**).

| Poste | Avant (€/mois) | Après (€/mois) | Gain (€/mois) |
|---|---|---|---|
| Infrastructure | 40 × 120 = | 8 × 250 = | |
| Mises en production | 20 × 300 = | 20 × 30 = | |
| Indisponibilité | 3 × 2 h × 2 000 = | 3 × 0,25 h × 2 000 = | |
| Équipe plateforme | 0 | 2 500 | |
| **Total** | | | |

Calculez le **gain mensuel**, puis le **retour sur investissement** de la formation (en mois). Listez enfin les
**bénéfices non chiffrés** que vous présenteriez à la direction.

> [!WARNING]
> Ces chiffres sont **illustratifs**. Un vrai business case part des mesures de l'entreprise et intègre la période de
> transition, pendant laquelle on paie les deux infrastructures.

---

## 5. Exercice

### 5.1 Analyse critique

La direction de la PME (scénario 1) a lu que « tout le monde passe à Kubernetes » et veut l'adopter. Rédigez en
5 lignes la réponse que vous lui feriez : arguments pour, arguments contre, recommandation.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Refaites le business case si les pannes ne coûtent que **500 €/h** : le projet reste-t-il rentable ? |
| E2 | Ajoutez 6 mois de transition pendant lesquels les **deux** infrastructures coexistent : quel est le nouveau délai de retour sur investissement ? |

**Questions**

1. Quelles couches le client gère-t-il encore en CaaS ?
2. Citez deux risques d'un passage au CaaS.
3. Pourquoi la portabilité multi-cloud est-elle un critère décisif pour la banque ?
4. Quel poste du business case pèse le plus ? Est-ce surprenant ?

---

## 6. Nettoyage

Sans objet : aucune ressource n'a été créée. Conservez vos grilles : elles serviront lors du bilan de la formation.

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| CaaS | le fournisseur gère l'orchestrateur ; vous gérez images et applications |
| Kubernetes | standard de fait, riche et portable, mais **exigeant** |
| Swarm · Nomad · ECS | simple · polyvalent · simple mais lié à AWS |
| Choix | dicté par le **contexte** : taille, compétences, cloud, sécurité |
| Business case | infrastructure + travail humain + pannes, sans oublier formation et transition |

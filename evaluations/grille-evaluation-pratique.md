# ✅ Grille d'évaluation pratique — Cas intégratif (LAB-19)

> Remplie par le formateur pendant le LAB-19, par observation et vérification des commandes.
> Chaque critère : **0** = non réalisé · **1** = réalisé avec aide · **2** = réalisé en autonomie

Stagiaire / binôme : ……………………………………

| # | Critère observable | Vérification | 0 | 1 | 2 |
|---|---|---|---|---|---|
| 1 | Les 7 TODO sont correctement complétés | lecture des fichiers | | | |
| 2 | Le namespace, la ConfigMap et le Secret sont créés | `kubectl get cm,secret -n taskflow` | | | |
| 3 | La base est `1/1` avec un PVC `Bound` | `kubectl get pvc,pods -l app=db` | | | |
| 4 | L'API est `2/2` et son Service a 2 endpoints | `kubectl get endpointslices` | | | |
| 5 | L'application répond via l'Ingress | `curl http://taskflow.local/api/info` | | | |
| 6 | La persistance est démontrée (T1) | tâches présentes après suppression du pod db | | | |
| 7 | L'auto-réparation et la répartition sont démontrées (T2, T3) | hostnames multiples | | | |
| 8 | Le rôle de la readiness est expliqué (T4) | explication orale | | | |
| 9 | Mise à jour sans coupure et rollback réalisés (T5, T6) | sonde sans erreur, `rollout undo` | | | |
| 10 | Diagnostic méthodique d'un incident (pendant le lab ou le LAB-18) | démarche *get → describe → logs → endpoints* | | | |
| | **Total /20** | | | | |

**Niveau atteint**
- 16–20 : objectifs atteints, autonome
- 10–15 : objectifs atteints avec accompagnement
- < 10 : objectifs partiellement atteints — points à retravailler : ……………………………

## Synthèse de l'évaluation de la session

| Élément | Poids conseillé |
|---|---|
| Quiz de demi-journée (moyenne des 5) | 20 % |
| Checkpoints des labs (observation) | 20 % |
| Cas pratique intégratif (cette grille) | 40 % |
| QCM final | 20 % |

**Feedback individuel** (points forts / axes de progrès) :

…………………………………………………………………………………………………………………………

…………………………………………………………………………………………………………………………

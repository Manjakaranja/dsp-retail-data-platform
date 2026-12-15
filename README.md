# TP1 — Data Warehouse Retail (`retail_dw`)

Mise en place d'un entrepôt de données décisionnel sous **PostgreSQL** et **Python** à partir d'une base transactionnelle simulée (`retail_oltp`), selon une architecture en 3 couches (`staging`, `warehouse`, `serving`).

## Structure du projet et exécution rapide

```text
retail-data-platform/
├── docker-compose.yml       # Conteneur PostgreSQL (retail_dw)
├── init/01-init.sql         # Initialisation de la base
├── generate.py              # Génération des données sources (2025-2026)
├── ingest.py                # Contrôles qualité et chargement en zone staging
├── sql/
│   ├── 01-schema.sql        # Création des schémas, dimensions et table de faits
│   ├── 02-chargement.sql    # Alimentation du modèle en étoile et contrôles
│   ├── 03-analyses.sql      # Requêtes analytiques KPI et OLAP (ROLLUP)
│   └── 04-serving.sql       # Vues SQL de la couche de restitution
├── images/                  # Captures d'écran DBeaver et schémas
└── README.md
```

**Ordre d'exécution :**
1. Démarrer l'instance PostgreSQL : `docker compose up -d`
2. Générer et ingérer les données sources en `staging` : `python generate.py && python ingest.py`
3. Exécuter séquentiellement dans DBeaver : `sql/01-schema.sql`, `sql/02-chargement.sql`, `sql/03-analyses.sql`, puis `sql/04-serving.sql`.

---

## 1. Séparation OLTP / OLAP

Isoler l'analytique du transactionnel évite que les lourdes requêtes d'analyse ne saturent le serveur et ne ralentissent l'enregistrement des ventes en magasin. Cette séparation empêche aussi les blocages entre lecture et écriture, adapte chaque base à son usage (écrire vite en production, analyser vite dans l'entrepôt) et permet de croiser plusieurs sources sans alourdir la base de production.

---

## 2. Exploration des données sources (`retail_oltp`)

![Requêtes exploratoires sur retail_oltp 1](images/2_SQL_QUERIES_01.png)
![Requêtes exploratoires sur retail_oltp 2](images/2_SQL_QUERIES_02.png)
![Requêtes exploratoires sur retail_oltp 3](images/2_SQL_QUERIES_03.png)
![Requêtes exploratoires sur retail_oltp 4](images/2_SQL_QUERIES_04.png)

### a. Clés et relations entre les cinq sources

* **Référentiels (1-N) :** `clients` (`client_id`) et `magasins` (`magasin_id`) alimentent `commandes` (`commande_id`), chaque commande étant rattachée à un seul client et un seul magasin.
* **Catalogue et détail (N-N résolue) :** `lignes_commandes` (`ligne_id`) relie les commandes (`commande_id`) aux `produits` (`produit_id`), décomposant chaque panier en 1 à 5 lignes d'articles.

### b. Types, valeurs manquantes et doublons

* **Types :** chaînes alphanumériques pour les IDs métier (`C...`, `M...`, `P...`) et libellés, entiers pour les IDs transactionnels et quantités, `DATE` pour la date de commande, et décimaux (`FLOAT`/`NUMERIC`) pour les prix et coûts.
* **Valeurs manquantes :** nulles sur ce jeu synthétique (toutes les colonnes sont peuplées par `generate.py`), bien qu'en production des attributs descriptifs (`marque`, `segment`) puissent être absents.
* **Doublons :** les clés primaires sont uniques par construction, mais un doublon fonctionnel existe dans `lignes_commandes` : le tirage aléatoire peut sélectionner deux fois le même `produit_id` au sein d'une même commande.

### c. Conservation du prix et du coût lors de la transaction

Figer `prix_unitaire` et `cout_unitaire` dans `lignes_commandes` au moment de l'achat protège l'historique financier : une future hausse de tarif ou renégociation fournisseur dans le catalogue ne modifiera pas rétroactivement le chiffre d'affaires ni la marge des ventes déjà réalisées.

---

## 3. Modélisation dimensionnelle

### 3.1. Grain, dimensions, clés et mesures

**a. Granularité : la ligne de commande**  
C'est le niveau le plus fin du système source (`lignes_commandes`) : il préserve l'accès au détail produit (catégories, meilleures ventes) tout en permettant de réagréger les données à n'importe quel échelon supérieur (commande, jour, magasin, année).

**b. Dimensions et hiérarchies**

* **`dim_date` :** Date complète $\rightarrow$ Mois $\rightarrow$ Trimestre $\rightarrow$ Année (plus `jour_semaine`, `weekend`).
* **`dim_produit` :** Produit $\rightarrow$ Sous-catégorie $\rightarrow$ Catégorie (axe complémentaire : `marque`).
* **`dim_client` :** Client $\rightarrow$ Ville (axe complémentaire : `segment`).
* **`dim_magasin` :** Magasin $\rightarrow$ Ville $\rightarrow$ Région.

**c. Clés métier vs clés de substitution**

* **Clé métier :** identifiant d'origine issu des sources (`client_id`, `produit_id`...), utile pour rapprocher les données en `staging`.
* **Clé de substitution :** entier technique généré par l'entrepôt (`client_key`, `date_key`...). Elle accélère les jointures, isole l'entrepôt des changements de format côté source et permet de gérer l'historisation.

**d. Classification des mesures**

* **Additives (sommables partout) :** `quantite`, `chiffre_affaires`, `cout_total`, `marge`.
* **Semi-additive :** `stock` (sommable par produit ou magasin, mais pas dans le temps — on prend un instantané ou une moyenne).
* **Non additives (non sommables) :** `prix_unitaire` et `taux_de_marge` (ratios à recalculer après agrégation des sommes).

### 3.2. Modèle en étoile retenu (`warehouse`)

* **Table de faits `fact_ventes` :** `vente_key` (PK), `ligne_id` (UNIQUE), `commande_id` (dimension dégénérée), `date_key` (FK), `client_key` (FK), `produit_key` (FK), `magasin_key` (FK), `quantite`, `chiffre_affaires`, `cout_total`, `marge`.
* **4 dimensions conformes reliées directement en étoile :** `dim_date`, `dim_client`, `dim_produit`, `dim_magasin`.

![Schéma en étoile](images/3_2_Schema_STAR.jpeg)

### 3.3. Matrice BUS et dimensions conformes

![Matrice BUS des processus métier](images/3_3_Matrice_BUS.png)

* **Ventes** (Date, Produit, Client, Magasin) : enregistre l'achat d'un produit par un client dans un magasin à une date donnée.
* **Stocks** (Date, Produit, Magasin) : mesure la quantité disponible d'un produit par magasin à un instant donné.
* **Achats** (Date, Produit, Magasin, Fournisseur) : trace le réapprovisionnement d'un produit auprès d'un fournisseur pour un magasin à une date donnée.
* **Retours** (Date, Produit, Client, Magasin) : enregistre le retour d'un produit par un client en magasin à une date donnée.

**Rôle des dimensions conformes :** partager exactement les mêmes tables de dimensions entre ces processus permet de croiser leurs indicateurs dans une même analyse (ex. comparer ventes, retours et stocks pour un produit et un magasin donnés).

### 3.4. Comparaison modèle en étoile vs modèle en flocon

**Modèle en flocon (3 tables) :**

* `dim_categorie` : `categorie_key` (PK), `categorie`
* `dim_sous_categorie` : `sous_categorie_key` (PK), `sous_categorie`, `categorie_key` (FK)
* `dim_produit` : `produit_key` (PK), `produit_id`, `nom`, `marque`, `sous_categorie_key` (FK)

![Schéma en flocon](images/3_4_Schema_flocon.png)

**Comparaison :**

* **Jointures :** 1 seule en étoile (`fact_ventes` $\bowtie$ `dim_produit`), contre 3 en chaîne en flocon pour remonter à la catégorie.
* **Redondance :** présente en étoile (les noms de catégories sont répétés sur les 500 produits), supprimée en flocon (normalisation 3FN).
* **Simplicité d'analyse :** requêtes SQL plus courtes, plus lisibles et plus rapides en étoile.

**Choix :** on garde le **modèle en étoile** car sur 500 produits, la redondance est négligeable alors que le gain de simplicité et de performance des requêtes est immédiat.

---

## 4. Implémentation physique (`sql/01-schema.sql`)

![Création des schémas et tables dans retail_dw](images/4_Implementation_physique.png)

* **a. Chargement des dimensions avant les faits :** `fact_ventes` possède des clés étrangères (`REFERENCES`) vers les 4 dimensions (`dim_date`, `dim_client`, `dim_produit`, `dim_magasin`). Les lignes parentes doivent déjà exister pour garantir l'intégrité référentielle et récupérer leurs clés de substitution (`*_key`) lors de l'insertion.
* **b. Contrainte `UNIQUE` sur `ligne_id` :** Elle assure l'unicité métier de chaque ligne de vente et bloque les doublons en cas de rechargement accidentel du pipeline.
* **c. Différence entre `staging`, `warehouse` et `serving` :** La zone `staging` reçoit les données brutes des sources avant transformation, `warehouse` stocke le modèle dimensionnel nettoyé en étoile (faits et dimensions), et `serving` expose les vues SQL agrégées prêtes pour la BI ou les requêtes métier.

---

## 5. Ingestion contrôlée en zone `staging` (`ingest.py`)

![Requête de vérification du nombre de lignes (commandes)](images/5_count_1.png)
![Requête de vérification du nombre de lignes (lignes_commandes)](images/5_count_2.png)
![Vérification des tables staging dans DBeaver](images/5_Ingestion.png)

### Validation du contrôle d'unicité et volumes chargés

Un doublon temporaire a été injecté sur une copie de la source `clients` (`5 001` lignes au lieu de `5 000`, `Doublons : 1`) afin de vérifier le comportement du contrôle qualité avant chargement en zone `staging`.

- **Résultat observé :** L'assertion `assert sources[nom][cle].is_unique, nom` a immédiatement levé une `AssertionError: clients` et interrompu l'exécution du pipeline.
- **Impact :** Le chargement transactionnel (`with dw.begin()`) n'a pas été atteint, empêchant l'écriture de données corrompues dans `retail_dw.staging`.
- **Restauration et volumes :** Après suppression du doublon de test, les 5 sources (`commandes`, `lignes_commandes`, `produits`, `clients`, `magasins`) passent les contrôles et sont ingérées dans `staging` (`20 000` commandes et `59 722` lignes de commandes vérifiées).

```text
Traceback (most recent call last):
  File "/Users/manjakaranjatoson/Desktop/A_I/FORTUNEO_x_DIGITAL_SCHOOL/PROJET_DSP/datawarehouse/retail-data-platform/ingest.py", line 28, in <module>
    assert sources[nom][cle].is_unique, nom
           ^^^^^^^^^^^^^^^^^^^^^^^^^^^
AssertionError: clients
```
---

## 6. Chargement de l'entrepôt (`sql/02-chargement.sql`)

![Chargement de fact_ventes et contrôle des volumes](images/6_2_Insert.png)

![Vérification de la marge](images/6_2_Query_Count.png)

* **Volumes identiques et zéro orphelin :** Les `59 722` lignes de `staging.lignes_commandes` sont toutes transformées et rattachées à des clés valides dans les 4 dimensions, d'où une égalité stricte des volumes (`59 722` source = `59 722` cible) et `0` ligne orpheline.

* **Cohérence financière** : Le contrôle `chiffre_affaires - cout_total <> marge` retourne `0`, confirmant l'exactitude des mesures calculées lors de l'insertion.

* **Échec sur `UNIQUE` au 2e lancement :** Le script réinsère les mêmes `59 722` lignes ; PostgreSQL bloque alors la transaction car `ligne_id` porte une contrainte `UNIQUE` et existe déjà dans `warehouse.fact_ventes`.

---

## 7. Analyses décisionnelles, OLAP et couche de restitution

![Chiffre d'affaires annuel dans warehouse](images/7_0.png)

### 7.1. Indicateurs clés et ventilations (`sql/03-analyses.sql`)

Sur l'ensemble de la période (2025–2026), l'entrepôt enregistre un **CA global de `140 538 248`** réparti sur **`20 000` commandes**, soit un **panier moyen de `7 026,91`**, une **marge globale de `49 970 295,64`** et un **taux de marge de `35,56 %`**.

- **KPI globaux, panier moyen et taux de marge :** fixe le niveau de référence financier (`140 538 248` de CA, `20 000` commandes, panier moyen de `7 026,91`, marge de `49 970 295,64` et taux de marge de `35,56 %`).  
  ![KPI globaux](images/7_1_1.png)
- **Chiffre d'affaires par mois :** permet de repérer la saisonnalité d'un exercice à l'autre (par exemple `6 115 019` en janvier 2025 contre `5 889 557` en janvier 2026).  
  ![CA par mois](images/7_1_2a.png)
- **Chiffre d'affaires par région :** les 5 régions sont très proches en volume, menées par **Nouvelle-Aquitaine** (`28 619 665`) et **Provence-Alpes-Côte d'Azur** (`28 276 956`), puis **Île-de-France** (`27 993 366`).  
  ![CA par région](images/7_1_2b.png)
- **Chiffre d'affaires par catégorie :** **Électroménager** arrive en tête (`39 688 261`), suivi de **Téléphonie** (`37 927 659`), **Accessoires** (`33 109 095`) et **Informatique** (`29 813 233`).  
  ![CA par catégorie](images/7_1_2c.png)
- **Top 10 produits les plus vendus (quantité) :** dominé par **Tablette 390** (`507` unités), **Lave-linge 253** (`485`) et **Smartphone 13** (`480`).  
  ![Top 10 produits](images/7_1_3a.png)
- **Top 10 clients générant le plus de CA :** mené par **Anouk Boulanger** (`100 217`, Professionnel) et **Paulette Andre** (`99 251`, Particulier), avec une majorité de comptes Particulier dans le Top 10.  
  ![Top 10 clients](images/7_1_3b.png)
- **Marge et classement des magasins par CA décroissant :** **Retail Bordeaux 9** est en tête (`7 521 818` de CA, `2 703 360,17` de marge), devant **Retail Marseille 20** (`7 427 117`) et **Retail Paris 6** (`7 315 922`).  
  ![Performance des magasins](images/7_1_4.png)

### 7.2. Analyse hiérarchique OLAP avec `ROLLUP`

![Analyse hiérarchique ROLLUP](images/7_2_Intro_OLAP.png)

- **Lignes détaillées (grain mois) :** toutes les dimensions temporelles sont renseignées (`annee`, `trimestre` et `mois` non nuls), par exemple `2025 | 1 | 1 -> 6 115 019`.
- **Sous-totaux trimestriels :** la colonne `mois` vaut `[NULL]`, ce qui agrège l'ensemble du trimestre concerné (par exemple `2025 | 1 | [NULL] -> 18 015 538`, soit le cumul des trois premiers mois de 2025).
- **Sous-totaux annuels :** `trimestre` et `mois` valent simultanément `[NULL]`, donnant le total par exercice (`73 652 904` en 2025 et `66 885 344` en 2026).
- **Total global :** la dernière ligne du tableau (ligne 34), où `annee`, `trimestre` et `mois` sont tous `[NULL]` (`[NULL] | [NULL] | [NULL] -> 140 538 248`), cumule l'intégralité du chiffre d'affaires sur les deux années.

### 7.3. Couche de restitution (`sql/04-serving.sql`)

Les six vues exposées dans le schéma `serving` stabilisent le contrat de lecture pour la BI ou une API, en centralisant les règles d'agrégation au-dessus de `warehouse.fact_ventes` :

- **`serving.kpi_global` :** synthèse unique des indicateurs globaux (`140 538 248` de CA, `90 567 952,36` de coût total, `49 970 295,64` de marge totale, `20 000` commandes, `4 905` clients, `179 043` unités vendues, panier moyen `7 026,91`).  
  ![Vue serving.kpi_global](images/7_3_a_kpi.png)
- **`serving.ventes_mensuelles` :** série chronologique mensuelle avec CA et marge (ex. `6 115 019` de CA et `2 181 461,27` de marge en janvier 2025 ; `6 803 564` de CA et `2 405 933,28` de marge en juillet 2026).  
  ![Vue serving.ventes_mensuelles](images/7_3_b_ventes_mens.png)
- **`serving.ventes_par_region` :** restitution agrégée par zone géographique avec commandes, quantités, CA, marge et taux de marge (en tête : Nouvelle-Aquitaine à `28 619 665` et `35,63 %`, suivie de Provence-Alpes-Côte d'Azur à `28 276 956` et `35,61 %`).  
  ![Vue serving.ventes_par_region](images/7_3_c_ventes_reg.png)
- **`serving.ventes_par_categorie` :** restitution agrégée par famille de produits (Électroménager en tête à `39 688 261` et `37,36 %` de marge, devant Téléphonie à `37 927 659` et `35,8 %`).  
  ![Vue serving.ventes_par_categorie](images/7_3_d_ventes_cat.png)
- **`serving.top_produits` :** top 10 des produits triés par quantité vendue puis CA, incluant sous-catégorie, marque et marge (en tête : Tablette 390 / Samsung avec `507` unités, `641 355` de CA et `289 410,81` de marge).  
  ![Vue serving.top_produits](images/7_3_e_top_prod.png)
- **`serving.performance_magasins` :** suivi consolidé par magasin avec commandes, quantités, CA, marge et taux de marge (en tête : Retail Bordeaux 9 avec `7 521 818` de CA et `2 703 360,17` de marge, devant Retail Marseille 20 à `7 427 117`).  
  ![Vue serving.performance_magasins](images/7_3_f_perfo_mag.png)

### 8. Captures annexes

![Docker](images/Docker_01.png) 
![Docker](images/Docker_02.png) 
![Docker](images/Docker_03.png) 
![Tree](images/Tree.png)
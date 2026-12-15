SELECT d.annee, SUM(f.chiffre_affaires) AS ca_eur
FROM warehouse.fact_ventes f
JOIN warehouse.dim_date d ON f.date_key = d.date_key
GROUP BY d.annee ORDER BY d.annee;

-- Chiffre d'affaires global, panier moyen et taux de marge
SELECT
    SUM(chiffre_affaires) AS ca_global,
    COUNT(DISTINCT commande_id) AS nb_commandes,
    ROUND(SUM(chiffre_affaires) / COUNT(DISTINCT commande_id), 2) AS panier_moyen,
    SUM(marge) AS marge_globale,
    ROUND(100.0 * SUM(marge) / SUM(chiffre_affaires), 2) AS taux_marge_pct
FROM warehouse.fact_ventes;

-- CA par mois
SELECT d.annee, d.mois, SUM(f.chiffre_affaires) AS ca_mensuel
FROM warehouse.fact_ventes f
JOIN warehouse.dim_date d ON f.date_key = d.date_key
GROUP BY d.annee, d.mois
ORDER BY d.annee, d.mois;

-- CA par région
SELECT m.region, SUM(f.chiffre_affaires) AS ca_region
FROM warehouse.fact_ventes f
JOIN warehouse.dim_magasin m ON f.magasin_key = m.magasin_key
GROUP BY m.region
ORDER BY ca_region DESC;

-- CA par catégorie
SELECT p.categorie, SUM(f.chiffre_affaires) AS ca_categorie
FROM warehouse.fact_ventes f
JOIN warehouse.dim_produit p ON f.produit_key = p.produit_key
GROUP BY p.categorie
ORDER BY ca_categorie DESC;

-- Top 10 produits les plus vendus (quantité)
SELECT p.produit_id, p.nom, p.categorie, SUM(f.quantite) AS quantite_vendue
FROM warehouse.fact_ventes f
JOIN warehouse.dim_produit p ON f.produit_key = p.produit_key
GROUP BY p.produit_id, p.nom, p.categorie
ORDER BY quantite_vendue DESC
LIMIT 10;

-- Top 10 clients générant le plus de CA
SELECT c.client_id, c.nom, c.segment, SUM(f.chiffre_affaires) AS ca_client
FROM warehouse.fact_ventes f
JOIN warehouse.dim_client c ON f.client_key = c.client_key
GROUP BY c.client_id, c.nom, c.segment
ORDER BY ca_client DESC
LIMIT 10;

-- Marge et classement des magasins par CA décroissant
SELECT
    m.magasin_id,
    m.nom,
    m.ville,
    m.region,
    SUM(f.chiffre_affaires) AS ca_magasin,
    SUM(f.marge) AS marge_magasin,
    ROUND(100.0 * SUM(f.marge) / SUM(f.chiffre_affaires), 2) AS taux_marge_pct
FROM warehouse.fact_ventes f
JOIN warehouse.dim_magasin m ON f.magasin_key = m.magasin_key
GROUP BY m.magasin_id, m.nom, m.ville, m.region
ORDER BY ca_magasin DESC;

-- Analyse hiérarchique OLAP (ROLLUP)
SELECT d.annee, d.trimestre, d.mois, SUM(f.chiffre_affaires) AS ca
FROM warehouse.fact_ventes f
JOIN warehouse.dim_date d ON f.date_key = d.date_key
GROUP BY ROLLUP(d.annee, d.trimestre, d.mois)
ORDER BY d.annee, d.trimestre, d.mois;
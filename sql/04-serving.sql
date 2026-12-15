CREATE VIEW serving.kpi_global AS
SELECT SUM(chiffre_affaires) AS chiffre_affaires,
       SUM(cout_total) AS cout_total, SUM(marge) AS marge_totale,
       COUNT(DISTINCT commande_id) AS nombre_commandes,
       COUNT(DISTINCT client_key) AS nombre_clients,
       SUM(quantite) AS quantite_vendue,
       ROUND(SUM(chiffre_affaires) /
             NULLIF(COUNT(DISTINCT commande_id), 0), 2) AS panier_moyen
FROM warehouse.fact_ventes;

CREATE VIEW serving.ventes_mensuelles AS
SELECT d.annee, d.mois, SUM(f.chiffre_affaires) AS chiffre_affaires,
       SUM(f.marge) AS marge
FROM warehouse.fact_ventes f
JOIN warehouse.dim_date d ON f.date_key = d.date_key
GROUP BY d.annee, d.mois;

CREATE VIEW serving.ventes_par_region AS
SELECT m.region,
       SUM(f.chiffre_affaires) AS chiffre_affaires,
       SUM(f.marge) AS marge
FROM warehouse.fact_ventes f
JOIN warehouse.dim_magasin m ON f.magasin_key = m.magasin_key
GROUP BY m.region;

CREATE VIEW serving.ventes_par_categorie AS
SELECT p.categorie,
       SUM(f.chiffre_affaires) AS chiffre_affaires,
       SUM(f.marge) AS marge
FROM warehouse.fact_ventes f
JOIN warehouse.dim_produit p ON f.produit_key = p.produit_key
GROUP BY p.categorie;

CREATE VIEW serving.top_produits AS
SELECT p.produit_id, p.nom, p.categorie,
       SUM(f.quantite) AS quantite_vendue,
       SUM(f.chiffre_affaires) AS chiffre_affaires
FROM warehouse.fact_ventes f
JOIN warehouse.dim_produit p ON f.produit_key = p.produit_key
GROUP BY p.produit_id, p.nom, p.categorie
ORDER BY quantite_vendue DESC
LIMIT 10;

CREATE VIEW serving.performance_magasins AS
SELECT m.magasin_id, m.nom, m.ville, m.region,
       SUM(f.chiffre_affaires) AS chiffre_affaires,
       SUM(f.marge) AS marge
FROM warehouse.fact_ventes f
JOIN warehouse.dim_magasin m ON f.magasin_key = m.magasin_key
GROUP BY m.magasin_id, m.nom, m.ville, m.region
ORDER BY chiffre_affaires DESC;

SELECT * FROM serving.kpi_global;
INSERT INTO warehouse.dim_date
SELECT TO_CHAR(d, 'YYYYMMDD')::INTEGER, d::DATE,
       EXTRACT(DAY FROM d)::INTEGER, EXTRACT(MONTH FROM d)::INTEGER,
       EXTRACT(QUARTER FROM d)::INTEGER, EXTRACT(YEAR FROM d)::INTEGER,
       EXTRACT(ISODOW FROM d)::INTEGER, EXTRACT(ISODOW FROM d) IN (6,7)
FROM GENERATE_SERIES(DATE '2025-01-01', DATE '2026-12-31',
                     INTERVAL '1 DAY') AS t(d);

INSERT INTO warehouse.dim_client (client_id, nom, ville, segment)
SELECT client_id, nom, ville, segment FROM staging.clients;

INSERT INTO warehouse.dim_produit
    (produit_id, nom, categorie, sous_categorie, marque)
SELECT produit_id, nom, categorie, sous_categorie, marque
FROM staging.produits;

INSERT INTO warehouse.dim_magasin (magasin_id, nom, ville, region)
SELECT magasin_id, nom, ville, region FROM staging.magasins;

INSERT INTO warehouse.fact_ventes (
    ligne_id, commande_id, date_key, client_key, produit_key, magasin_key,
    quantite, chiffre_affaires, cout_total, marge
)
SELECT
    l.ligne_id,
    c.commande_id,
    d.date_key,
    dc.client_key,
    dp.produit_key,
    dm.magasin_key,
    l.quantite,
    l.quantite * l.prix_unitaire::NUMERIC,
    l.quantite * l.cout_unitaire::NUMERIC,
    l.quantite * (l.prix_unitaire::NUMERIC - l.cout_unitaire::NUMERIC)
FROM staging.lignes_commandes l
JOIN staging.commandes c ON l.commande_id = c.commande_id
JOIN warehouse.dim_date d ON c.date_commande::DATE = d.date_complete
JOIN warehouse.dim_client dc ON c.client_id = dc.client_id
JOIN warehouse.dim_produit dp ON l.produit_id = dp.produit_id
JOIN warehouse.dim_magasin dm ON c.magasin_id = dm.magasin_id;

SELECT (SELECT COUNT(*) FROM staging.lignes_commandes) AS source,
       (SELECT COUNT(*) FROM warehouse.fact_ventes) AS cible;

SELECT COUNT(*) AS lignes_orphelines
FROM warehouse.fact_ventes f
LEFT JOIN warehouse.dim_date d ON f.date_key = d.date_key
LEFT JOIN warehouse.dim_client c ON f.client_key = c.client_key
LEFT JOIN warehouse.dim_produit p ON f.produit_key = p.produit_key
LEFT JOIN warehouse.dim_magasin m ON f.magasin_key = m.magasin_key
WHERE d.date_key IS NULL
   OR c.client_key IS NULL
   OR p.produit_key IS NULL
   OR m.magasin_key IS NULL;
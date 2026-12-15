CREATE SCHEMA staging; 
CREATE SCHEMA warehouse; 
CREATE SCHEMA serving; 
 
CREATE TABLE warehouse.dim_date ( 
    date_key INTEGER PRIMARY KEY, 
    date_complete DATE NOT NULL UNIQUE, 
    jour INTEGER, mois INTEGER, trimestre INTEGER, annee INTEGER, 
    jour_semaine INTEGER, weekend BOOLEAN 
); 
CREATE TABLE warehouse.dim_client ( 
    client_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, 
    client_id VARCHAR(20) NOT NULL UNIQUE, 
    nom VARCHAR(150), ville VARCHAR(100), segment VARCHAR(50) 
); 
CREATE TABLE warehouse.dim_produit ( 
    produit_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, 
    produit_id VARCHAR(20) NOT NULL UNIQUE, 
    nom VARCHAR(150), categorie VARCHAR(100), 
    sous_categorie VARCHAR(100), marque VARCHAR(100) 
); 
CREATE TABLE warehouse.dim_magasin ( 
    magasin_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, 
    magasin_id VARCHAR(20) NOT NULL UNIQUE, 
    nom VARCHAR(150), ville VARCHAR(100), region VARCHAR(100) 
); 
CREATE TABLE warehouse.fact_ventes ( 
    vente_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, 
    ligne_id BIGINT NOT NULL UNIQUE, 
    commande_id BIGINT NOT NULL, 
    date_key INTEGER NOT NULL REFERENCES warehouse.dim_date(date_key), 
    client_key BIGINT NOT NULL REFERENCES warehouse.dim_client(client_key), 
    produit_key BIGINT NOT NULL REFERENCES warehouse.dim_produit(produit_key), 
    magasin_key BIGINT NOT NULL REFERENCES warehouse.dim_magasin(magasin_key), 
    quantite INTEGER NOT NULL CHECK (quantite > 0), 
    chiffre_affaires NUMERIC(18,2) NOT NULL, 
    cout_total NUMERIC(18,2) NOT NULL, 
    marge NUMERIC(18,2) NOT NULL 
); 
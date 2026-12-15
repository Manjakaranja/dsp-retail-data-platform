import pandas as pd 
from sqlalchemy import create_engine 
base = "postgresql+psycopg2://admin:admin123@localhost:5432/" 
oltp = create_engine(base + "retail_oltp") 
dw = create_engine(base + "retail_dw") 
sources = { 
    "commandes": pd.read_sql("SELECT * FROM commandes", oltp), 
    "lignes_commandes": pd.read_sql("SELECT * FROM lignes_commandes", oltp), 
    "produits": pd.read_csv("data/produits.csv"), 
    "clients": pd.read_json("data/clients.json"), 
    "magasins": pd.read_csv("data/magasins.csv") 
} 

# 5. TEST TEMPORAIRE : introduction d'un doublon sur une copie de clients 

# clients_backup = sources["clients"].copy()
# sources["clients"] = pd.concat([sources["clients"], sources["clients"].iloc[[0]]], ignore_index=True)


for nom, df in sources.items(): 
    print(nom, df.shape, df.isna().sum().to_dict()) 
    print("Doublons :", df.duplicated().sum()) 
keys = {"commandes": "commande_id", "lignes_commandes": "ligne_id", 
        "produits": "produit_id", "clients": "client_id", 
        "magasins": "magasin_id"} 
for nom, cle in keys.items(): 
    assert sources[nom][cle].notna().all(), nom 
    assert sources[nom][cle].is_unique, nom 
lignes = sources["lignes_commandes"] 
assert (lignes["quantite"] > 0).all() 
assert (lignes[["prix_unitaire", "cout_unitaire"]] >= 0).all().all() 
assert lignes["produit_id"].isin(sources["produits"]["produit_id"]).all() 
assert lignes["commande_id"].isin(sources["commandes"]["commande_id"]).all() 
for nom, cle in [("clients", "client_id"), ("magasins", "magasin_id")]: 
    assert sources["commandes"][cle].isin(sources[nom][cle]).all() 
with dw.begin() as conn: 
    for nom, df in sources.items(): 
        df.to_sql(nom, conn, schema="staging", if_exists="replace", 
                  index=False, chunksize=5000) 

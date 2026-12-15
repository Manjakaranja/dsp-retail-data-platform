from pathlib import Path 
from datetime import date 
import random 
import pandas as pd 
from faker import Faker 
from sqlalchemy import create_engine 
 
random.seed(42) 
Faker.seed(42) 
fake = Faker("fr_FR") 
path = Path("data") 
path.mkdir(exist_ok=True) 
engine = create_engine( 
    "postgresql+psycopg2://admin:admin123@localhost:5432/retail_oltp" 
) 
regions = {"Paris": "Île-de-France", "Lyon": "Auvergne-Rhône-Alpes", 
           "Lille": "Hauts-de-France", "Bordeaux": "Nouvelle-Aquitaine", 
           "Marseille": "Provence-Alpes-Côte d'Azur"} 
villes = list(regions) 
catalogue = {"Informatique": ["PC", "Écran", "Clavier"], 
             "Téléphonie": ["Smartphone", "Tablette"], 
             "Électroménager": ["Lave-linge", "Réfrigérateur"], 
             "Accessoires": ["Câble", "Casque", "Chargeur"]} 
produits = [] 
for i in range(1, 501): 
    cat = random.choice(list(catalogue)) 
    sous = random.choice(catalogue[cat]) 
    prix = random.randint(10, 1500) 
    produits.append(dict(produit_id=f"P{i:04d}", nom=f"{sous} {i}", 
        categorie=cat, sous_categorie=sous, 
        marque=random.choice(["Dell", "HP", "Samsung", "LG", "Sony"]), 
        prix=prix, cout=round(prix * random.uniform(.5, .8), 2))) 
clients = [dict(client_id=f"C{i:05d}", nom=fake.name(), 
    ville=random.choice(villes), 
    segment=random.choice(["Particulier", "Professionnel"])) 
    for i in range(1, 5001)] 
magasins = [] 
for i in range(1, 21): 
    ville = villes[(i-1) % len(villes)] 
    magasins.append(dict(magasin_id=f"M{i:03d}", 
        nom=f"Retail {ville} {i}", ville=ville, region=regions[ville])) 
pd.DataFrame(produits).to_csv(path / "produits.csv", index=False) 
pd.DataFrame(clients).to_json(path / "clients.json", orient="records", 
                             force_ascii=False, indent=2) 
pd.DataFrame(magasins).to_csv(path / "magasins.csv", index=False) 
commandes, lignes = [], [] 
for i in range(1, 20001): 
    commandes.append(dict(commande_id=i, 
        client_id=random.choice(clients)["client_id"], 
        magasin_id=random.choice(magasins)["magasin_id"], 
        date_commande=fake.date_between( 
            start_date=date(2025, 1, 1), end_date=date(2026, 11, 30)))) 
    for _ in range(random.randint(1, 5)): 
        produit = random.choice(produits) 
        lignes.append(dict(ligne_id=len(lignes)+1, commande_id=i, 
            produit_id=produit["produit_id"], quantite=random.randint(1, 5), 
            prix_unitaire=produit["prix"], cout_unitaire=produit["cout"])) 
with engine.begin() as conn: 
    conn.exec_driver_sql("DROP TABLE IF EXISTS lignes_commandes") 
    conn.exec_driver_sql("DROP TABLE IF EXISTS commandes") 
    pd.DataFrame(commandes).to_sql("commandes", conn, index=False) 
    pd.DataFrame(lignes).to_sql("lignes_commandes", conn, index=False) 
    conn.exec_driver_sql("ALTER TABLE commandes ADD PRIMARY KEY (commande_id)") 
    conn.exec_driver_sql("ALTER TABLE lignes_commandes ADD PRIMARY KEY (ligne_id)") 
    conn.exec_driver_sql("ALTER TABLE lignes_commandes ADD FOREIGN KEY "
                         "(commande_id) REFERENCES commandes(commande_id)") 
print(len(commandes), len(lignes))
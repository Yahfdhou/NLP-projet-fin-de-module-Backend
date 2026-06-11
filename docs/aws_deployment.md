# Déploiement Backend sur AWS — Snort RAG Rule Generator

Guide pour héberger le backend (FastAPI + optionnel Ollama) sur un serveur AWS quand le disque local est plein.

---

## 1. Architecture recommandée

```
[Frontend Vercel/Netlify/local]  →  [EC2 Ubuntu + Docker]  →  API :8000
                                              ↓
                                    [Ollama container] :11434 (optionnel)
```

| Composant | Où ? |
|-----------|------|
| Backend API | EC2 (Docker) |
| Frontend React/Vite | Local, Vercel, ou autre — appelle l’URL publique de l’API |
| Ollama / LLM | Même EC2 (profil `llm`) — **nécessite beaucoup de RAM/disque** |
| Dataset + results | Inclus dans l’image Docker ou montés en volume |

---

## 2. Choix de l’instance EC2

### Option A — API seule (mock LLM, léger)

| Paramètre | Valeur |
|-----------|--------|
| Type | `t3.small` ou `t3.medium` |
| OS | Ubuntu 22.04 LTS |
| Disque (EBS) | **20 Go** minimum |
| Coût | ~15–25 $/mois |

Fonctionne sans Ollama : le système utilise le **mock-deterministic** automatiquement.

### Option B — API + Ollama (LLM réel)

| Paramètre | Valeur |
|-----------|--------|
| Type | `t3.xlarge` minimum (16 Go RAM) |
| Disque (EBS) | **50–80 Go** (modèles = 2–4 Go chacun) |
| Coût | ~50–80 $/mois |

> **Recommandation si pas de budget :** Option A (mock). Les benchmarks LLM sont déjà dans `results/`.

---

## 3. Créer l’instance EC2

1. AWS Console → **EC2** → **Launch instance**
2. Nom : `snort-rag-backend`
3. AMI : **Ubuntu Server 22.04 LTS**
4. Type : `t3.medium` (ou `t3.xlarge` si Ollama)
5. Key pair : créer ou utiliser une clé `.pem`
6. Security Group — ouvrir :

| Port | Protocole | Source | Usage |
|------|-----------|--------|-------|
| 22 | TCP | Votre IP | SSH |
| 8000 | TCP | `0.0.0.0/0` ou IP frontend | API FastAPI |
| 7860 | TCP | Optionnel | Gradio |
| 11434 | TCP | **Ne pas exposer publiquement** | Ollama (interne Docker seulement) |

7. Storage : **30 Go** (API) ou **80 Go** (API + Ollama)
8. Launch

Notez l’**IP publique** : ex. `54.123.45.67`

---

## 4. Préparer le projet sur votre PC (peu de mémoire)

### Fichiers à envoyer (sans `.venv`)

Exclure avant upload :

```
.venv/
__pycache__/
.git/          (optionnel si vous utilisez git clone)
*.pcap
```

### Méthode 1 — Git (recommandé)

```bash
# Sur le serveur AWS
git clone https://VOTRE_REPO/snort_rag_rule_generator.git
cd snort_rag_rule_generator
```

### Méthode 2 — ZIP + SCP (PC Windows)

```powershell
# Sur votre PC — créer une archive légère
cd C:\Users\HP\snort_rag_rule_generator
tar -czf snort-rag-backend.tar.gz ^
  --exclude=.venv ^
  --exclude=__pycache__ ^
  --exclude=.git ^
  Dockerfile docker-compose.yml requirements.txt pyproject.toml ^
  src data results scripts docs endpoints.md .dockerignore .env.docker.example
```

```powershell
# Envoyer vers AWS
scp -i "C:\chemin\vers\cle.pem" snort-rag-backend.tar.gz ubuntu@54.123.45.67:~/
```

```bash
# Sur le serveur AWS
tar -xzf snort-rag-backend.tar.gz -C ~/snort-rag
cd ~/snort-rag
```

---

## 5. Installer Docker sur EC2

Connectez-vous en SSH :

```bash
ssh -i "cle.pem" ubuntu@54.123.45.67
```

Puis :

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y docker.io docker-compose-v2 git
sudo usermod -aG docker ubuntu
newgrp docker
docker --version
docker compose version
```

---

## 6. Lancer le backend

### Option A — API seule (mock, rapide)

```bash
cd ~/snort_rag_rule_generator   # ou ~/snort-rag

docker compose up --build -d api
```

Vérifier :

```bash
curl http://localhost:8000/health
curl http://localhost:8000/api/llm/status
```

URL publique : `http://54.123.45.67:8000`

Swagger : `http://54.123.45.67:8000/docs`

### Option B — API + Ollama (LLM réel)

```bash
cd ~/snort_rag_rule_generator

# Créer le fichier .env
cp .env.docker.example .env
echo "OLLAMA_HOST=http://ollama:11434" >> .env

# Démarrer API + Ollama
docker compose --profile llm up --build -d

# Télécharger UN modèle (commencez par le plus petit)
docker compose --profile llm exec ollama ollama pull llama3.2

# Vérifier
docker compose --profile llm exec ollama ollama list
curl http://localhost:8000/api/llm/status
```

> Un seul modèle suffit pour la démo. `mistral` et `qwen2.5` sont optionnels.

### Option C — API + Gradio + Ollama

```bash
export OLLAMA_HOST=http://ollama:11434
docker compose --profile llm --profile ui up --build -d
```

| Service | URL |
|---------|-----|
| API | `http://IP:8000` |
| Gradio | `http://IP:7860` |
| Swagger | `http://IP:8000/docs` |

---

## 7. Commandes utiles sur le serveur

```bash
# Voir les logs
docker compose logs -f api

# Redémarrer
docker compose restart api

# Arrêter tout
docker compose --profile llm --profile ui down

# État des conteneurs
docker compose ps

# Espace disque
df -h
docker system df
```

---

## 8. Connecter le frontend

Dans votre projet frontend (Vite/React), changez l’URL de l’API :

```javascript
// .env du frontend
VITE_API_URL=http://54.123.45.67:8000
```

Exemple d’appel :

```javascript
const res = await fetch(`${import.meta.env.VITE_API_URL}/api/generate-rule`, {
  method: "POST",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify({
    query: "Detect SQL injection with UNION SELECT",
    architecture: "rag_llm",
    k: 5,
    model_spec: "ollama:llama3.2",  // ou null pour mock
  }),
});
```

### CORS — important

Le backend autorise par défaut `localhost` et `127.0.0.1`. Si le frontend est sur un autre domaine (ex. `https://mon-app.vercel.app`), ajoutez l’origine dans `src/snort_rag/api/main.py` :

```python
app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://localhost:3000",
        "http://127.0.0.1:3000",
        "http://localhost:5173",
        "https://VOTRE-FRONTEND.vercel.app",  # ← ajouter ici
    ],
    allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
    ...
)
```

Puis rebuild Docker :

```bash
docker compose up --build -d api
```

---

## 9. Sécurité (production minimale)

1. **Ne pas exposer le port 11434** (Ollama) sur Internet
2. Limiter le port **8000** à votre IP ou au domaine frontend dans le Security Group
3. Utiliser **HTTPS** avec Nginx + Let's Encrypt (optionnel) :

```bash
sudo apt install -y nginx certbot python3-certbot-nginx
# Configurer un reverse proxy vers localhost:8000
sudo certbot --nginx -d api.votre-domaine.com
```

4. Mettre à jour Ubuntu régulièrement : `sudo apt update && sudo apt upgrade`

---

## 10. Endpoints disponibles après déploiement

| Méthode | Route | Description |
|---------|-------|-------------|
| GET | `/health` | Santé du service |
| GET | `/docs` | Swagger UI |
| GET | `/api/llm/status` | Statut Ollama / mock |
| POST | `/api/generate-rule` | Générer une règle Snort |
| POST | `/api/retrieve` | Retrieval seul |
| POST | `/api/validate-rule` | Valider une règle |
| GET | `/api/dataset/stats` | Stats dataset |
| GET | `/api/dataset/preview` | Aperçu dataset |
| GET | `/api/results/summary` | Résumé benchmarks |
| GET | `/api/results/benchmarks` | Tableaux benchmarks |
| POST | `/api/upload-pdf` | Indexer un PDF |

Documentation complète : `endpoints.md`

---

## 11. Dépannage

| Problème | Solution |
|----------|----------|
| `Connection refused` sur :8000 | Security Group : ouvrir port 8000 |
| `runtime_available: false` | Ollama pas démarré ou modèle non pull |
| `No space left on device` | Agrandir le volume EBS ou un seul modèle Ollama |
| Frontend `Failed to fetch` | CORS + URL API + Security Group |
| Build Docker lent | Normal la 1ère fois (~5–10 min) |
| Mock au lieu de LLM | Normal si Ollama absent — voir `/api/llm/status` |

---

## 12. Checklist rapide

```
[ ] Instance EC2 créée (Ubuntu 22.04)
[ ] Security Group : ports 22 + 8000 ouverts
[ ] Projet uploadé (git clone ou scp)
[ ] Docker installé
[ ] docker compose up --build -d api
[ ] curl http://IP:8000/health → {"status":"ok"}
[ ] Frontend pointe vers http://IP:8000
[ ] CORS mis à jour si frontend sur autre domaine
[ ] (Optionnel) Ollama : profil llm + ollama pull llama3.2
```

---

## 13. Fichiers Docker du projet

| Fichier | Rôle |
|---------|------|
| `Dockerfile` | Image Python + API |
| `docker-compose.yml` | Orchestration api / ollama / gradio |
| `.dockerignore` | Fichiers exclus du build |
| `.env.docker.example` | Variables d’environnement |
| `scripts/docker-up.bat` | Menu Windows (local) |
| `scripts/docker-pull-models.bat` | Pull modèles Ollama |

---

## 14. Coût estimé AWS (approximatif)

| Config | Instance | Disque | ~$/mois |
|--------|----------|--------|---------|
| API mock | t3.small | 20 Go | ~15 $ |
| API + 1 LLM | t3.xlarge | 50 Go | ~60 $ |

Arrêter l’instance quand vous ne l’utilisez pas pour économiser (EC2 → Stop instance).

---

*Projet académique — Snort RAG Rule Generator — Sujet 2 NLP 2026*

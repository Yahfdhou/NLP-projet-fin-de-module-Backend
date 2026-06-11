# API Endpoints — Snort RAG Rule Generator

Documentation pour l’équipe frontend. Tous les endpoints ci-dessous sont exposés par le backend **FastAPI** (`src/snort_rag/api/main.py`).

## Informations générales

| Élément | Valeur |
|---------|--------|
| Base URL (dev) | `http://127.0.0.1:8000` |
| Documentation interactive | `GET /docs` (Swagger UI) |
| Schéma OpenAPI | `GET /openapi.json` |
| CORS autorisé | `http://localhost:3000`, `http://127.0.0.1:3000`, et tout port `localhost` / `127.0.0.1` |
| Méthodes autorisées | `GET`, `POST`, `OPTIONS` |
| Content-Type requêtes POST JSON | `application/json` |
| Content-Type upload PDF | `multipart/form-data` |

### Lancer le backend

```powershell
$env:PYTHONPATH="src"
uvicorn snort_rag.api.main:app --reload
```

---

## Liste des endpoints

| # | Méthode | Route | Description |
|---|---------|-------|-------------|
| 0 | `GET` | `/` | Index API — liste de tous les endpoints |
| 1 | `GET` | `/health` | Vérifier que l’API est en ligne |
| 2 | `GET` | `/api/llm/status` | Statut Ollama / modèles LLM disponibles |
| 3 | `POST` | `/api/generate-rule` | Générer une règle Snort à partir d’une description |
| 4 | `POST` | `/api/retrieve` | Récupérer des documents similaires (retrieval seul) |
| 5 | `POST` | `/api/validate-rule` | Valider une règle Snort et analyser les faux positifs |
| 6 | `GET` | `/api/dataset/stats` | Statistiques du dataset / knowledge base |
| 7 | `GET` | `/api/dataset/preview` | Aperçu des premières lignes du knowledge base |
| 8 | `GET` | `/api/results/summary` | Résumé textuel des benchmarks existants |
| 9 | `GET` | `/api/results/benchmarks` | Tableaux détaillés des benchmarks (CSV → JSON) |
| 10 | `POST` | `/api/upload-pdf` | Indexer un PDF dans le knowledge base (session) |

> **Gradio vs frontend :** Le dashboard Gradio (`python -m snort_rag.app_gradio`) affiche les mêmes données via une UI intégrée. Toutes les fonctionnalités utiles au frontend sont maintenant exposées en REST ci-dessus. Les téléchargements `.rules` / JSON depuis Gradio restent locaux à l’UI Gradio (pas d’endpoint dédié).

---

## 1. `GET /`

Retourne la liste des endpoints disponibles.

### Réponse `200 OK`

```json
{
  "service": "snort-rag-rule-generator-api",
  "status": "ok",
  "docs": "/docs",
  "endpoints": {
    "health": { "method": "GET", "path": "/health" },
    "llm_status": { "method": "GET", "path": "/api/llm/status" },
    "generate_rule": { "method": "POST", "path": "/api/generate-rule" },
    "retrieve": { "method": "POST", "path": "/api/retrieve" },
    "validate_rule": { "method": "POST", "path": "/api/validate-rule" },
    "dataset_stats": { "method": "GET", "path": "/api/dataset/stats" },
    "dataset_preview": { "method": "GET", "path": "/api/dataset/preview" },
    "results_summary": { "method": "GET", "path": "/api/results/summary" },
    "results_benchmarks": { "method": "GET", "path": "/api/results/benchmarks" },
    "upload_pdf": { "method": "POST", "path": "/api/upload-pdf" }
  }
}
```

---

## 2. `GET /health`

Vérifie l’état du service.

### Requête

Aucun corps. Aucun paramètre.

```http
GET /health
```

### Réponse `200 OK`

```json
{
  "status": "ok",
  "service": "snort-rag-rule-generator-api",
  "educational_defensive": true
}
```

| Champ | Type | Description |
|-------|------|-------------|
| `status` | `string` | Toujours `"ok"` si le service répond |
| `service` | `string` | Identifiant du service |
| `educational_defensive` | `boolean` | Indique un usage académique / défensif |

---

## 3. `GET /api/llm/status`

Indique si Ollama est disponible, quels modèles sont supportés, et le modèle recommandé.

> Alias interne (non documenté OpenAPI) : `GET /llm/status`

### Requête

```http
GET /api/llm/status
```

### Réponse `200 OK`

```json
{
  "mock_available": true,
  "ollama": {
    "runtime_available": false,
    "host": "http://127.0.0.1:11434",
    "models": []
  },
  "supported_models": [
    "mock-deterministic",
    "ollama:llama3.2",
    "ollama:mistral",
    "ollama:qwen2.5"
  ],
  "recommended_default": "mock-deterministic",
  "setup_hint": "Ollama indisponible. Liberez ~5 Go sur C:, puis lancez scripts\\install_ollama.bat ..."
}
```

| Champ | Type | Description |
|-------|------|-------------|
| `mock_available` | `boolean` | Le client mock local fonctionne toujours |
| `ollama.runtime_available` | `boolean` | Ollama répond sur le host configuré |
| `recommended_default` | `string` | Modèle à utiliser par défaut |
| `setup_hint` | `string` | Instructions si Ollama est absent |

---

## 4. `POST /api/generate-rule`

Génère une règle Snort à partir d’une requête en langage naturel, avec l’architecture RAG choisie.

### Corps de requête

```json
{
  "query": "Detect SQL injection with UNION SELECT in HTTP URI",
  "architecture": "rag_llm",
  "k": 5,
  "model_spec": "ollama:qwen2.5",
  "prompt_variant": "strict_json"
}
```

| Champ | Type | Requis | Défaut | Description |
|-------|------|--------|--------|-------------|
| `query` | `string` | oui | — | Description de l’attaque ou exemple de log (min. 1 caractère) |
| `architecture` | `string` | non | `"rag_llm"` | Architecture de génération (voir valeurs ci-dessous) |
| `k` | `integer` | non | `5` | Nombre de documents récupérés (1–20) |
| `model_spec` | `string \| null` | non | `null` | Modèle LLM. Requis pour un vrai LLM avec `rag_llm`. Ex. : `"ollama:qwen2.5"`. Si `null`, utilise un client mock local |
| `prompt_variant` | `string` | non | `"strict_json"` | Variante de prompt (utilisé avec `rag_llm`) |

**Valeurs `architecture` :**

- `baseline_no_rag` — génération sans retrieval
- `rag_classic` — retrieval dense (TF-IDF)
- `rag_rerank` — retrieval + re-ranking
- `rag_hybrid` — retrieval hybride TF-IDF + BM25
- `multi_hop_rag` — retrieval en deux passes
- `graph_rag` — retrieval par graphe d’attaque
- `agentic_rag` — stratégie adaptative selon la requête
- `rag_llm` — retrieval + génération LLM contrôlée

**Exemples `model_spec` :**

- `ollama:qwen2.5`
- `ollama:mistral`
- `ollama:llama3.2`

### Réponse `200 OK` — architecture `rag_classic`

```json
{
  "result": {
    "query": "Detect SQL injection with UNION SELECT in HTTP URI",
    "attack_type": "sql_injection",
    "generated_rule": "alert tcp $EXTERNAL_NET any -> $HOME_NET 80 (msg:\"P1 SQL injection payload 1\"; flow:to_server,established; content:\"UNION SELECT\",nocase; classtype:web-application-attack; sid:9100041; rev:1;)",
    "syntax_validation": {
      "valid": true,
      "errors": []
    },
    "valid_rule": true,
    "validation_errors": [],
    "detected_options": [
      "classtype",
      "content",
      "flow",
      "msg",
      "nocase",
      "rev",
      "sid"
    ],
    "missing_options": [],
    "false_positive_risk": "none",
    "false_positive_score": 0.0,
    "risk_factors": [],
    "improvement_suggestions": [],
    "option_coverage": 0.7777777777777778,
    "explanation": "Attack type: sql_injection. The generated rule declares classtype (web-application-attack) and includes msg/sid/rev. It was selected or adapted after retrieving similar examples: SNORT-P1-0041, SNORT-P1-0056. Parser status: valid by internal parser.",
    "source_doc_ids": ["SNORT-P1-0041", "SNORT-P1-0056"],
    "retrieved_context_used": true,
    "prompt": "You are a defensive Snort rule generator...",
    "hallucination_risk": 0.0,
    "retrieved_ids": ["SNORT-P1-0041", "SNORT-P1-0056"],
    "retrieved_attack_types": ["sql_injection", "sql_injection"],
    "retrieval_scores": [0.5592, 0.5002],
    "architecture": "rag_classic"
  }
}
```

### Réponse `200 OK` — architecture `rag_llm` (champs supplémentaires)

En plus des champs ci-dessus, `result` peut contenir :

```json
{
  "result": {
    "query": "Detect SQL injection with UNION SELECT in HTTP URI",
    "attack_type": "sql_injection",
    "generated_rule": "alert tcp $EXTERNAL_NET any -> $HTTP_SERVERS $HTTP_PORTS (msg:\"LOCAL SQL INJECTION detected\"; flow:to_server,established; content:\"or 1=1\",nocase; http_uri; classtype:web-application-attack; sid:9166928; rev:1;)",
    "syntax_validation": { "valid": true, "errors": [] },
    "valid_rule": true,
    "validation_errors": [],
    "detected_options": ["classtype", "content", "flow", "http_uri", "msg", "nocase", "rev", "sid"],
    "missing_options": [],
    "false_positive_risk": "none",
    "false_positive_score": 0.0,
    "risk_factors": [],
    "improvement_suggestions": [],
    "option_coverage": 0.8888888888888888,
    "explanation": "Mock local client generated a sql_injection rule from the query and retrieved context.",
    "source_doc_ids": ["SNORT-P1-0056", "SNORT-P1-0047"],
    "used_source_doc_ids": ["SNORT-P1-0056", "SNORT-P1-0047"],
    "retrieved_context_used": true,
    "prompt": "SYSTEM:\nYou are a defensive IDS rule assistant...",
    "hallucination_risk": 0.0,
    "retrieved_ids": ["SNORT-P1-0056", "SNORT-P1-0047"],
    "retrieved_attack_types": ["sql_injection", "sql_injection"],
    "retrieval_scores": [1.4236, 1.233],
    "architecture": "rag_llm",
    "model_name": "mock-deterministic",
    "generation_mode": "rag_llm",
    "prompt_variant": "strict_json",
    "repair_attempts": 0,
    "raw_llm_output": "{\"attack_type\": \"sql_injection\", ...}",
    "llm_outputs": ["{\"attack_type\": \"sql_injection\", ...}"],
    "false_positive_notes": "Offline mock output; final report must benchmark real local LLMs separately.",
    "confidence": 0.5,
    "latency_ms": 0.844,
    "llm_latency_ms": 0.471,
    "prompt_tokens": null,
    "completion_tokens": null
  }
}
```

### Champs importants dans `result`

| Champ | Type | Description |
|-------|------|-------------|
| `generated_rule` | `string` | Règle Snort générée, ou `"NO_RULE_RECOMMENDED"` pour trafic bénin |
| `attack_type` | `string` | Type d’attaque détecté |
| `valid_rule` | `boolean` | `true` si la règle passe la validation syntaxique interne |
| `syntax_validation.valid` | `boolean` | Statut de validation |
| `syntax_validation.errors` | `string[]` | Liste d’erreurs de syntaxe |
| `false_positive_risk` | `string` | `"none"`, `"low"`, `"medium"`, ou `"high"` |
| `false_positive_score` | `number` | Score 0.0–1.0 |
| `hallucination_risk` | `number` | Risque d’hallucination 0.0–1.0 |
| `option_coverage` | `number` | Couverture des options Snort recommandées |
| `retrieved_ids` | `string[]` | IDs des documents récupérés |
| `retrieval_scores` | `number[]` | Scores de retrieval alignés sur `retrieved_ids` |
| `generation_mode` | `string` | `"rag_llm"`, `"rag_llm_fallback_mock"`, ou mode déterministe |
| `architecture` | `string` | Architecture réellement utilisée |
| `llm_fallback_used` | `boolean` | `true` si Ollama indisponible et fallback mock activé |
| `llm_fallback_reason` | `string` | Message explicatif quand le fallback mock est utilisé |
| `requested_model_spec` | `string` | Modèle demandé avant fallback |

### Erreurs possibles

**`422 Unprocessable Entity`** — validation Pydantic (query vide, `k` hors limites, architecture invalide) :

```json
{
  "detail": [
    {
      "type": "string_too_short",
      "loc": ["body", "query"],
      "msg": "String should have at least 1 character",
      "input": ""
    }
  ]
}
```

---

## 5. `POST /api/retrieve`

Retourne les documents les plus pertinents du knowledge base, sans générer de règle.

### Corps de requête

```json
{
  "query": "SQL injection UNION SELECT",
  "k": 5,
  "strategy": "hybrid_rerank"
}
```

| Champ | Type | Requis | Défaut | Description |
|-------|------|--------|--------|-------------|
| `query` | `string` | oui | — | Requête de recherche |
| `k` | `integer` | non | `5` | Nombre de résultats (1–20) |
| `strategy` | `string` | non | `"hybrid_rerank"` | Stratégie de retrieval |

**Valeurs `strategy` :**

- `dense` — TF-IDF dense
- `bm25` — BM25 lexical
- `hybrid` — combinaison TF-IDF + BM25
- `hybrid_rerank` — hybride + re-ranking (défaut)
- `sentence_bert` — embeddings Sentence-BERT (nécessite `sentence-transformers`)
- `sentence_bert_faiss` — Sentence-BERT + index FAISS (nécessite `sentence-transformers` + `faiss-cpu`)

### Réponse `200 OK`

```json
{
  "query": "SQL injection UNION SELECT",
  "strategy": "bm25",
  "documents": [
    {
      "rank": 1,
      "score": 21.769984786770358,
      "id": "SNORT-P1-0056",
      "text": "Triage memo: an SQL injection attempt in a web request carrying payload union select null; analyst highlighted union select null for retrieval and explanation.",
      "attack_type": "sql_injection",
      "rule": "alert tcp $EXTERNAL_NET any -> $HOME_NET 80 (msg:\"P1 SQL injection payload 16\"; flow:to_server,established; content:\"union select null\",nocase; classtype:web-application-attack; sid:9100056; rev:1;)",
      "source_name": "synthetic_manual_variation",
      "source_url": "C:\\Users\\HP\\snort_rag_rule_generator\\data\\processed\\final_snort_dataset.csv",
      "log_example": "2026/05/25 10:15:02 [warn] waf: client=192.0.2.55 host=shop.local uri=\"/search?q=union select null\" msg=\"SQL keyword detected\" status=403 proto=HTTP",
      "description_naturelle": "Triage memo: an SQL injection attempt in a web request carrying payload union select null; analyst highlighted union select null for retrieval and explanation.",
      "snort_rule_reference": "alert tcp $EXTERNAL_NET any -> $HOME_NET 80 (msg:\"P1 SQL injection payload 16\"; flow:to_server,established; content:\"union select null\",nocase; classtype:web-application-attack; sid:9100056; rev:1;)"
    },
    {
      "rank": 2,
      "score": 17.572936710365614,
      "id": "SNORT-P1-0047",
      "text": "Incident detail: an SQL injection attempt in a web request carrying payload UNION ALL SELECT. Multiple traces suggest the token UNION ALL SELECT and repeated network activity in the logs.",
      "attack_type": "sql_injection",
      "rule": "alert tcp $EXTERNAL_NET any -> $HOME_NET 80 (msg:\"P1 SQL injection payload 7\"; flow:to_server,established; content:\"UNION ALL SELECT\",nocase; classtype:web-application-attack; sid:9100047; rev:1;)",
      "source_name": "manual",
      "source_url": "C:\\Users\\HP\\snort_rag_rule_generator\\data\\processed\\final_snort_dataset.csv",
      "log_example": "192.0.2.46 - - [25/May/2026:10:06:02 +0000] \"GET /products?id=7%20UNION%20ALL%20SELECT%20users HTTP/1.1\" 500 812 \"-\" \"sqlmap/1.7\"",
      "description_naturelle": "Incident detail: an SQL injection attempt in a web request carrying payload UNION ALL SELECT. Multiple traces suggest the token UNION ALL SELECT and repeated network activity in the logs.",
      "snort_rule_reference": "alert tcp $EXTERNAL_NET any -> $HOME_NET 80 (msg:\"P1 SQL injection payload 7\"; flow:to_server,established; content:\"UNION ALL SELECT\",nocase; classtype:web-application-attack; sid:9100047; rev:1;)"
    }
  ]
}
```

### Erreur `503 Service Unavailable`

Retournée si `strategy` est `sentence_bert` ou `sentence_bert_faiss` et que les dépendances ne sont pas installées :

```json
{
  "detail": "sentence-transformers is not installed"
}
```

---

## 6. `POST /api/validate-rule`

Valide une règle Snort fournie par l’utilisateur et analyse le risque de faux positifs.

### Corps de requête

```json
{
  "rule": "alert tcp any any -> any 80 (msg:\"TEST\"; content:\"union\"; sid:9000001; rev:1;)",
  "attack_type": "sql_injection",
  "query": "SQL injection"
}
```

| Champ | Type | Requis | Défaut | Description |
|-------|------|--------|--------|-------------|
| `rule` | `string` | oui | — | Règle Snort à valider |
| `attack_type` | `string` | non | `""` | Type d’attaque attendu (améliore l’analyse FP) |
| `query` | `string` | non | `""` | Requête utilisateur d’origine (contexte FP) |

### Réponse `200 OK`

```json
{
  "normalized_rule": "alert tcp any any -> any 80 (msg:\"TEST\"; content:\"union\"; sid:9000001; rev:1;)",
  "valid": true,
  "errors": [],
  "detected_options": ["content", "msg", "rev", "sid"],
  "missing_options": ["classtype", "flow", "nocase"],
  "false_positive": {
    "false_positive_score": 0.12,
    "false_positive_risk": "low",
    "risk_factors": [],
    "improvement_suggestions": [
      "add flow:to_server,established to narrow web traffic matching"
    ]
  }
}
```

| Champ | Type | Description |
|-------|------|-------------|
| `normalized_rule` | `string` | Règle normalisée Snort 3 |
| `valid` | `boolean` | Validité syntaxique |
| `errors` | `string[]` | Erreurs de validation |
| `detected_options` | `string[]` | Options Snort détectées |
| `missing_options` | `string[]` | Options recommandées manquantes |
| `false_positive` | `object` | Analyse de risque de faux positifs |

**Valeurs `false_positive.false_positive_risk` :** `"none"`, `"low"`, `"medium"`, `"high"`

**Cas trafic bénin** (`rule = "NO_RULE_RECOMMENDED"`) :

```json
{
  "normalized_rule": "NO_RULE_RECOMMENDED",
  "valid": true,
  "errors": [],
  "detected_options": [],
  "missing_options": [],
  "false_positive": {
    "false_positive_score": 0.0,
    "false_positive_risk": "none",
    "risk_factors": [],
    "improvement_suggestions": []
  }
}
```

---

## 7. `GET /api/dataset/stats`

Retourne les statistiques du dataset utilisé pour le retrieval.

### Requête

```http
GET /api/dataset/stats
```

### Réponse `200 OK`

```json
{
  "dataset_path": "C:\\Users\\HP\\snort_rag_rule_generator\\data\\processed\\final_snort_dataset.csv",
  "rows": 200,
  "malicious_rows": 180,
  "benign_rows": 20,
  "attack_type_counts": {
    "port_scan": 20,
    "ssh_bruteforce": 20,
    "sql_injection": 20,
    "xss": 20,
    "command_injection": 20,
    "directory_traversal": 20,
    "dns_tunneling": 20,
    "icmp_sweep": 20,
    "malware_c2": 20,
    "benign_traffic": 20
  },
  "source_type_counts": {
    "synthetic_manual_variation": 120,
    "manual": 80
  },
  "embedding_backend": {
    "sentence_bert_runtime_available": true,
    "faiss_runtime_available": true,
    "sentence_bert_model": "sentence-transformers/all-MiniLM-L6-v2",
    "sentence_bert_loaded": false,
    "faiss_index_built": false,
    "embedding_backend_error": ""
  }
}
```

---

## 8. `GET /api/dataset/preview`

Aperçu des premières lignes du knowledge base (inclut les PDF indexés en session).

### Paramètres query

| Paramètre | Type | Défaut | Description |
|-----------|------|--------|-------------|
| `limit` | `integer` | `10` | Nombre de lignes (1–50) |

### Réponse `200 OK`

```json
{
  "total_rows": 200,
  "preview_rows": [
    {
      "id": "SNORT-P1-0001",
      "attack_type": "port_scan",
      "source_type": "manual",
      "description_naturelle": "..."
    }
  ]
}
```

---

## 9. `GET /api/results/summary`

Retourne un résumé textuel des fichiers de résultats/benchmarks déjà produits dans `results/`.

### Requête

```http
GET /api/results/summary
```

### Réponse `200 OK`

```json
{
  "results_dir": "C:\\Users\\HP\\snort_rag_rule_generator\\results",
  "summary": {
    "Snort runtime validation": "183/183 runtime_valid",
    "PCAP replay": "9/9 PASS",
    "Benign false-positive result": "PASS, alert_count=0",
    "Synthetic log integration": "10/10 PASS",
    "Real-lab log integration": "10/10 PASS",
    "Available LLM benchmark models": "ollama:llama3.2, ollama:mistral, ollama:qwen2.5"
  }
}
```

> Si un fichier de résultats est absent, la valeur correspondante sera `"Not available"`.

---

## 10. `GET /api/results/benchmarks`

Retourne les tableaux détaillés affichés dans l’onglet **Benchmarks & Evidence** de Gradio.

### Réponse `200 OK`

```json
{
  "results_dir": "C:\\Users\\HP\\snort_rag_rule_generator\\results",
  "tables": {
    "llm_benchmark_summary": [],
    "embedding_benchmark": [],
    "clustering_metrics": [],
    "pcap_test_results": [],
    "snort_runtime_validation": [],
    "real_lab_log_integration_eval": []
  }
}
```

Chaque clé correspond à un CSV dans `results/`. Si le fichier est absent, le tableau est `[]`.

---

## 11. `POST /api/upload-pdf`

Indexe un PDF dans le knowledge base **en mémoire** (comme l’onglet **PDF Upload** de Gradio). Les chunks sont utilisés pour le retrieval pendant la session du serveur.

### Requête

`Content-Type: multipart/form-data`

| Champ | Type | Requis | Description |
|-------|------|--------|-------------|
| `file` | fichier PDF | oui | Document à indexer |

```javascript
const form = new FormData();
form.append("file", pdfFile);

const res = await fetch("http://127.0.0.1:8000/api/upload-pdf", {
  method: "POST",
  body: form,
});
```

### Réponse `200 OK`

```json
{
  "file_name": "rapport.pdf",
  "chunks_added": 12,
  "total_kb_rows": 212,
  "first_chunk_preview": "Premier extrait du PDF..."
}
```

### Erreurs

- **`400`** — fichier absent ou non-PDF
- **`503`** — `pypdf` non installé

---

## Exemples d’appels frontend (fetch)

### Index API

```javascript
const res = await fetch("http://127.0.0.1:8000/");
const data = await res.json();
// data.endpoints -> carte complète des routes
```

### Health check

```javascript
const res = await fetch("http://127.0.0.1:8000/health");
const data = await res.json();
// { status: "ok", service: "...", educational_defensive: true }
```

### Statut LLM / Ollama

```javascript
const res = await fetch("http://127.0.0.1:8000/api/llm/status");
const data = await res.json();
// data.ollama.runtime_available, data.recommended_default, data.setup_hint
```

### Générer une règle

```javascript
const res = await fetch("http://127.0.0.1:8000/api/generate-rule", {
  method: "POST",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify({
    query: "Detect port scan on internal network",
    architecture: "rag_hybrid",
    k: 5,
  }),
});
const { result } = await res.json();
console.log(result.generated_rule, result.valid_rule);
```

### Retrieval seul

```javascript
const res = await fetch("http://127.0.0.1:8000/api/retrieve", {
  method: "POST",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify({
    query: "SSH brute force login attempts",
    k: 3,
    strategy: "hybrid_rerank",
  }),
});
const data = await res.json();
// data.documents -> tableau de documents récupérés
```

### Valider une règle

```javascript
const res = await fetch("http://127.0.0.1:8000/api/validate-rule", {
  method: "POST",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify({
    rule: 'alert tcp any any -> any 22 (msg:"SSH brute"; flow:to_server; content:"Failed password"; sid:9000002; rev:1;)',
    attack_type: "ssh_bruteforce",
  }),
});
const data = await res.json();
// data.valid, data.errors, data.false_positive
```

### Statistiques dataset

```javascript
const res = await fetch("http://127.0.0.1:8000/api/dataset/stats");
const data = await res.json();
// data.rows, data.attack_type_counts, data.embedding_backend
```

### Aperçu dataset

```javascript
const res = await fetch("http://127.0.0.1:8000/api/dataset/preview?limit=5");
const data = await res.json();
// data.total_rows, data.preview_rows
```

### Résumé benchmarks

```javascript
const res = await fetch("http://127.0.0.1:8000/api/results/summary");
const data = await res.json();
// data.summary -> cartes texte (Snort, PCAP, LLM, etc.)
```

### Tableaux benchmarks détaillés

```javascript
const res = await fetch("http://127.0.0.1:8000/api/results/benchmarks");
const data = await res.json();
// data.tables.llm_benchmark_summary, data.tables.pcap_test_results, ...
```

### Upload PDF

```javascript
const form = new FormData();
form.append("file", pdfFile);

const res = await fetch("http://127.0.0.1:8000/api/upload-pdf", {
  method: "POST",
  body: form,
});
const data = await res.json();
// data.chunks_added, data.total_kb_rows, data.first_chunk_preview
```

---

## Types d’attaque supportés

Utilisés dans le dataset et la classification :

- `port_scan`
- `ssh_bruteforce`
- `sql_injection`
- `xss`
- `command_injection`
- `directory_traversal`
- `dns_tunneling`
- `icmp_sweep`
- `malware_c2`
- `benign_traffic`

---

## Fichiers source

| Fichier | Rôle |
|---------|------|
| `src/snort_rag/api/main.py` | Définition des routes FastAPI |
| `src/snort_rag/api/schemas.py` | Schémas Pydantic (requêtes / réponses) |
| `tests/test_api.py` | Tests d’intégration API |

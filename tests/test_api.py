import asyncio
from pathlib import Path

import httpx

from snort_rag.api.main import app


def request(method: str, url: str, **kwargs) -> httpx.Response:
    async def _send() -> httpx.Response:
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://testserver") as client:
            return await client.request(method, url, **kwargs)

    return asyncio.run(_send())


def test_health():
    response = request("GET", "/health")

    assert response.status_code == 200
    payload = response.json()
    assert payload["status"] == "ok"
    assert payload["educational_defensive"] is True


def test_dataset_stats():
    response = request("GET", "/api/dataset/stats")

    assert response.status_code == 200
    payload = response.json()
    assert payload["rows"] > 0
    assert payload["malicious_rows"] >= 0
    assert payload["benign_rows"] >= 0
    assert "attack_type_counts" in payload


def test_generate_rule_default_mock_mode_requires_no_ollama_or_docker():
    response = request(
        "POST",
        "/api/generate-rule",
        json={
            "query": "Detect SQL injection with UNION SELECT in HTTP URI",
            "architecture": "rag_llm",
            "k": 3,
        },
    )

    assert response.status_code == 200
    result = response.json()["result"]
    assert result["query"] == "Detect SQL injection with UNION SELECT in HTTP URI"
    assert result["generated_rule"]
    assert "syntax_validation" in result
    assert "false_positive_risk" in result


def test_generate_rule_falls_back_to_mock_when_ollama_is_unavailable():
    response = request(
        "POST",
        "/api/generate-rule",
        json={
            "query": "Detect SQL injection with UNION SELECT in HTTP URI",
            "architecture": "rag_llm",
            "k": 3,
            "model_spec": "ollama:llama3.2",
        },
    )

    assert response.status_code == 200
    result = response.json()["result"]
    assert result["generated_rule"]
    assert result.get("llm_fallback_used") is True
    assert result.get("requested_model_spec") == "ollama:llama3.2"


def test_llm_status():
    response = request("GET", "/api/llm/status")

    assert response.status_code == 200
    payload = response.json()
    assert payload["mock_available"] is True
    assert "supported_models" in payload
    assert "ollama" in payload


def test_api_root_lists_all_endpoints():
    response = request("GET", "/")

    assert response.status_code == 200
    endpoints = response.json()["endpoints"]
    assert "upload_pdf" in endpoints
    assert "llm_status" in endpoints
    assert "results_benchmarks" in endpoints


def test_dataset_preview():
    response = request("GET", "/api/dataset/preview?limit=3")

    assert response.status_code == 200
    payload = response.json()
    assert payload["total_rows"] > 0
    assert len(payload["preview_rows"]) <= 3


def test_results_benchmarks():
    response = request("GET", "/api/results/benchmarks")

    assert response.status_code == 200
    payload = response.json()
    assert "tables" in payload
    assert "llm_benchmark_summary" in payload["tables"]


def test_upload_pdf():
    pdf_path = (
        Path(__file__).resolve().parents[1]
        / "docs"
        / "reference_new_version"
        / "snort_rag_rule_generator_new.pdf"
    )
    with pdf_path.open("rb") as pdf_file:
        response = request(
            "POST",
            "/api/upload-pdf",
            files={"file": ("sample.pdf", pdf_file, "application/pdf")},
        )

    assert response.status_code == 200
    payload = response.json()
    assert payload["file_name"] == "sample.pdf"
    assert payload["chunks_added"] >= 0
    assert payload["total_kb_rows"] > 0

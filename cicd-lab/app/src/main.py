"""Aplicação FastAPI de demonstração para a esteira Bitbucket -> Bamboo -> SonarQube -> Nexus -> Argo CD."""

from __future__ import annotations

import os
import socket
from datetime import datetime, timezone

from fastapi import FastAPI, HTTPException
from fastapi.responses import HTMLResponse

APP_NAME = os.getenv("APP_NAME", "demo-app")
APP_VERSION = os.getenv("APP_VERSION", "0.1.0")
APP_ENV = os.getenv("APP_ENV", "local")
GIT_COMMIT = os.getenv("GIT_COMMIT", "local-dev")

ENV_COLORS = {
    "dev": ("#1d4ed8", "#dbeafe", "DESENVOLVIMENTO"),
    "prd": ("#15803d", "#dcfce7", "PRODUÇÃO"),
    "local": ("#6d28d9", "#ede9fe", "LOCAL"),
}

app = FastAPI(title=APP_NAME, version=APP_VERSION)


def compute_sum(a: float, b: float) -> float:
    """Calcula a soma de dois números com validação simples para testes e cobertura."""
    return round(a + b, 4)


@app.get("/", response_class=HTMLResponse)
def index() -> str:
    env_key = APP_ENV.lower()
    accent, badge_bg, env_label = ENV_COLORS.get(env_key, ("#334155", "#e2e8f0", APP_ENV.upper()))
    hostname = socket.gethostname()
    now_utc = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")

    return f"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{APP_NAME} ({env_label})</title>
  <style>
    body {{
      font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      background: #0f172a;
      color: #f8fafc;
      margin: 0;
      padding: 2rem;
    }}
    .card {{
      max-width: 760px;
      margin: 2rem auto;
      background: #1e293b;
      border-top: 6px solid {accent};
      border-radius: 12px;
      padding: 2rem;
      box-shadow: 0 10px 30px rgba(0, 0, 0, 0.35);
    }}
    .badge {{
      display: inline-block;
      padding: 0.3rem 0.75rem;
      border-radius: 999px;
      font-weight: 700;
      font-size: 0.85rem;
      color: {accent};
      background: {badge_bg};
    }}
    .grid {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
      gap: 1rem;
      margin-top: 1.5rem;
    }}
    .item {{
      background: #0f172a;
      padding: 0.9rem 1rem;
      border-radius: 8px;
      border: 1px solid #334155;
    }}
    .label {{
      color: #94a3b8;
      font-size: 0.8rem;
      text-transform: uppercase;
      letter-spacing: 0.04em;
    }}
    .value {{
      margin-top: 0.3rem;
      font-size: 1.05rem;
      font-weight: 600;
      word-break: break-all;
    }}
    .pipeline {{
      margin-top: 1.75rem;
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem;
      align-items: center;
      font-size: 0.9rem;
    }}
    .stage {{
      background: #334155;
      padding: 0.4rem 0.75rem;
      border-radius: 6px;
    }}
  </style>
</head>
<body>
  <div class="card">
    <span class="badge">{env_label}</span>
    <h1>{APP_NAME}</h1>
    <p>Aplicação de demonstração entregue pela esteira CI/CD local no WSL2.</p>

    <div class="grid">
      <div class="item">
        <div class="label">Versão</div>
        <div class="value">{APP_VERSION}</div>
      </div>
      <div class="item">
        <div class="label">Commit</div>
        <div class="value">{GIT_COMMIT}</div>
      </div>
      <div class="item">
        <div class="label">Pod / Host</div>
        <div class="value">{hostname}</div>
      </div>
      <div class="item">
        <div class="label">Horário UTC</div>
        <div class="value">{now_utc}</div>
      </div>
    </div>

    <div class="pipeline">
      <span class="stage">Bitbucket</span> &rarr;
      <span class="stage">Bamboo</span> &rarr;
      <span class="stage">SonarQube</span> &rarr;
      <span class="stage">Sonatype Nexus</span> &rarr;
      <span class="stage">Argo CD (k3d)</span>
    </div>
  </div>
</body>
</html>"""


@app.get("/healthz")
def healthz() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/readyz")
def readyz() -> dict[str, str]:
    return {"status": "ready"}


@app.get("/api/info")
def info() -> dict[str, str]:
    return {
        "app": APP_NAME,
        "version": APP_VERSION,
        "environment": APP_ENV,
        "commit": GIT_COMMIT,
        "hostname": socket.gethostname(),
    }


@app.get("/api/sum")
def api_sum(a: float, b: float) -> dict[str, float]:
    if abs(a) > 1e9 or abs(b) > 1e9:
        raise HTTPException(status_code=400, detail="Valores fora do limite permitido")
    return {"a": a, "b": b, "result": compute_sum(a, b)}

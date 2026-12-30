"""Build the offline catalog from a models.dev snapshot."""
from collections import defaultdict
import json
import re
import sys
from pathlib import Path


BUILT_INS = 8
EXISTING = {"deepseek", "openai", "google", "openrouter", "mistral", "anthropic"}
# These need a dedicated login, request format or additional routing information.
SPECIAL = {"github-copilot", "gitlab", "merge-gateway", "aihubmix", "salad-cloud"}


def build_catalog(db):
    rows = []
    for key, provider in db.items():
        if key in EXISTING or key in SPECIAL or key.split("-")[0] == "opencode":
            continue
        if not re.fullmatch(r"[a-z0-9.-]+", key) or key != provider["id"]:
            raise ValueError(f"Unexpected provider ID: {key}")
        routes = defaultdict(list)
        for model in provider["models"].values():
            if model["type"] != "chat" or model.get("status") == "deprecated":
                continue
            api = model["api"].get("chat-completions", {})
            url = api.get("base_url", "").rstrip("/")
            if not re.fullmatch(r"https://[a-zA-Z0-9.-]+(?:/[a-zA-Z0-9._/-]*)?", url):
                continue
            modes = model.get("modalities", {})
            if "text" not in modes.get("input", []) or "text" not in modes.get("output", []):
                continue
            routes[url].append(model)
        if routes:
            # One address per profile. Never mix IDs from different regional endpoints.
            url = max(routes, key=lambda route: len(routes[route]))
            models = sorted(routes[url], key=lambda m: (not m.get("status"), m.get("release_date") or ""), reverse=True)
            ids = list(dict.fromkeys(m["id"] for m in models))
            if not all(isinstance(s, str) and s.strip() == s and s for s in [provider["name"], *ids]):
                raise ValueError(f"Invalid name or model ID: {key}")
            rows.append(dict(id=key, name=provider["name"], url=url, models=ids))
    if not rows or len(rows) + BUILT_INS >= 400:
        raise ValueError("Check catalog size before replacing the bundled file")
    return sorted(rows, key=lambda row: (row["name"].casefold(), row["id"]))


if __name__ == "__main__":
    catalog = build_catalog(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")))
    target = Path(__file__).resolve().parents[1] / "Resources" / "Providers.json"
    target.write_text("[\n" + ",\n".join(json.dumps(row, ensure_ascii=False) for row in catalog)
                      + "\n]\n", encoding="utf-8")
    print(len(catalog), "providers,", sum(len(row["models"]) for row in catalog), "model entries")

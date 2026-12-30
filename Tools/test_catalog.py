import json
import unittest
from pathlib import Path

from import_catalog import BUILT_INS, build_catalog


def chat(mid, url="https://example.org/v1", **changes):
    return dict(id=mid, type="chat", modalities={"input": ["text"], "output": ["text"]},
                api={"chat-completions": {"base_url": url}}) | changes


class CatalogTests(unittest.TestCase):
    def test_routes(self):
        models = [chat("default"), chat("region", "https://us.example.org/v1"),
                  chat("old", status="deprecated"), chat("other", api={"messages": {}}),
                  chat("embedding", type="embedding"), chat("image", modalities={"output": ["image"]}),
                  chat("tenant", "https://${TENANT}.example.org"), chat("local", "http://localhost"),
                  chat("beta", "https://example.org/v1/", status="beta")]
        db = {key: dict(id=key, name=key, models={m["id"]: m for m in models})
              for key in ["openai", "github-copilot", "example"]}
        self.assertEqual(build_catalog(db), [dict(id="example", name="example",
                         url="https://example.org/v1", models=["default", "beta"])])

    def test_bundled_profiles(self):
        path = Path(__file__).resolve().parents[1] / "Resources" / "Providers.json"
        rows = json.loads(path.read_text(encoding="utf-8"))
        ids = {row["id"] for row in rows}
        self.assertEqual(len(ids), len(rows))
        self.assertTrue({"groq", "nvidia", "togetherai"} <= ids)
        self.assertFalse(any(key.startswith("opencode") for key in ids))
        self.assertLess(len(rows) + BUILT_INS, 400)
        for row in rows:
            self.assertRegex(row["url"], r"^https://[a-zA-Z0-9.-]+(/[a-zA-Z0-9._/-]*)?$")
            self.assertTrue(row["models"])
            self.assertEqual(len(row["models"]), len(set(row["models"])))


if __name__ == "__main__":
    unittest.main()

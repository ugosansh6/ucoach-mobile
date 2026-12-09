#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
output="$(realpath -m "${1:?Indique un dossier d’export Web neuf}")"
case "${2:-atlas}" in
  atlas) component=Preview ;;
  catalogue-v23) component=CataloguePreview ;;
  *) echo "Mode de recette inconnu." >&2; exit 1 ;;
esac
route=app/recette-catalogue.js
if [[ -e "$route" || -e "$output" ]]; then
  echo "La route ou le dossier d’export existe déjà." >&2
  exit 1
fi

trap 'rm -f -- "$route"' EXIT
printf '%s\n' "export { default } from '../poc/mannequins-v21/$component';" > "$route"

npm run build:body-map
CI=1 EXPO_NO_TELEMETRY=1 EXPO_NO_DOTENV=1 EXPO_PUBLIC_APP_ENV=development \
  EXPO_PUBLIC_WEB_BASE_URL='' EXPO_PUBLIC_SUPABASE_URL=https://ugerod-tests.invalid \
  EXPO_PUBLIC_SUPABASE_ANON_KEY=local-fixtures-only \
  npx expo export --clear --platform web --output-dir "$output"

python - "$output" "$component" <<'PY'
import json
import sys
from pathlib import Path

export = Path(sys.argv[1])
source = Path("poc/mannequins-v21")
if not any(b"https://ugerod-tests.invalid" in bundle.read_bytes() for bundle in export.glob("_expo/static/js/web/*.js")):
    raise SystemExit("L’export ne contient pas l’adresse du backend de recette.")
fixtures = json.loads((source / "fixtures.json").read_text(encoding="utf-8"))
if sys.argv[2] == "CataloguePreview":
    catalogue = json.loads(Path("supabase/qualification/catalogue-v23.json").read_text(encoding="utf-8"))
    for row in catalogue["items"]:
        links = row["profile"]["associations"]
        fixtures.append({"id": row["id"], **{
            role: [link["muscle_id"] for link in links if link["visual_role"] == role]
            for role in ("primary", "secondary")
        }})
bootstrap = (source / "mock-backend.js").read_text(encoding="utf-8")
(export / "mock-backend.js").write_text(f"const ugerodFixtures = {json.dumps(fixtures, ensure_ascii=False)};\n{bootstrap}", encoding="utf-8")
index = export / "index.html"
html = index.read_text(encoding="utf-8")
index.write_text(html.replace("<head>", '<head><script src="/mock-backend.js"></script>', 1), encoding="utf-8")
PY

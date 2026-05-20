#!/usr/bin/env bash
# =============================================================================
# setup-git-remotes.sh — Configura remotos git en el monorepo y submodulos
#
# Uso: bash scripts/setup-git-remotes.sh [--dry-run]
#
# Para cada repo (raiz + submodulos):
#   - Agrega/actualiza el remoto "origin"  → GitHub evolution-foundation
#   - Agrega/actualiza el remoto "personal" → GitHub miltonsosa-info-unlp  (si corresponde)
#   - Agrega/actualiza el remoto "arba"    → GitLab ARBA                   (si corresponde)
#   - Si el repo tiene remoto "arba", hace checkout de la rama "estable"
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

# ---------------------------------------------------------------------------
# Colores
# ---------------------------------------------------------------------------
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
ok()      { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()     { echo -e "${RED}[ERROR]${NC} $*"; }
dry()     { echo -e "${YELLOW}[DRY]${NC}   $*"; }

# ---------------------------------------------------------------------------
# Tabla de configuracion por repo
#
# Formato por entrada:
#   "path:origin_slug:personal_slug:arba_slug"
#
#   origin_slug   → nombre del repo en github.com/evolution-foundation/
#   personal_slug → nombre del repo en github.com/miltonsosa-info-unlp/  (vacio = no agregar)
#   arba_slug     → nombre del repo en gitlab.arba... /evolution/         (vacio = no agregar)
# ---------------------------------------------------------------------------

ARBA_BASE="https://gitlab.arba.gov.ar/plataforma-comunicaciones/omnicanalidad/evolution"
GH_BASE_ORIGIN="https://github.com/evolution-foundation"
GH_BASE_PERSONAL="https://github.com/miltonsosa-info-unlp"

declare -a REPOS=(
  # path                          origin-slug                         personal-slug                       arba-slug
  ".:evo-crm-community:evo-crm-community:monorepo-dev"
  "evo-auth-service-community:evo-auth-service-community::"
  "evo-ai-crm-community:evo-ai-crm-community:evo-ai-crm-community:evo-ai-crm-community"
  "evo-ai-frontend-community:evo-ai-frontend-community:evo-ai-frontend-community:evo-ai-frontend-community"
  "evo-ai-processor-community:evo-ai-processor-community:evo-ai-processor-community:evo-ai-processor-community"
  "evo-ai-core-service-community:evo-ai-core-service-community::"
  "evolution-api:evolution-api::"
  "evolution-go:evolution-go::"
  "evo-bot-runtime:evo-bot-runtime:evo-bot-runtime:evo-bot-runtime"
  "evo-nexus:evo-nexus::"
  "evo-flow:evo-flow::"
)

# ---------------------------------------------------------------------------
# Funcion: set_remote <repo_path> <remote_name> <url>
# ---------------------------------------------------------------------------
set_remote() {
  local dir="$1" name="$2" url="$3"

  if git -C "$dir" remote get-url "$name" &>/dev/null; then
    local current
    current=$(git -C "$dir" remote get-url "$name")
    if [[ "$current" == "$url" ]]; then
      ok "  [$name] ya configurado → $url"
      return
    fi
    warn "  [$name] actualizado: $current → $url"
    if ! $DRY_RUN; then
      git -C "$dir" remote set-url "$name" "$url"
    else
      dry "  git remote set-url $name $url"
    fi
  else
    info "  [$name] agregado → $url"
    if ! $DRY_RUN; then
      git -C "$dir" remote add "$name" "$url"
    else
      dry "  git remote add $name $url"
    fi
  fi
}

# ---------------------------------------------------------------------------
# Funcion: checkout_estable <repo_path>
#   Hace checkout de "estable" si existe local o en arba, sino solo avisa
# ---------------------------------------------------------------------------
checkout_estable() {
  local dir="$1"

  # Si ya estamos en estable, nada que hacer
  local current_branch
  current_branch=$(git -C "$dir" symbolic-ref --short HEAD 2>/dev/null || echo "HEAD-detached")
  if [[ "$current_branch" == "estable" ]]; then
    ok "  [branch] ya en 'estable'"
    return
  fi

  # Verificar si existe la rama local o remota arba/estable
  if git -C "$dir" show-ref --verify --quiet "refs/heads/estable" 2>/dev/null; then
    info "  [branch] checkout estable (rama local existente)"
    if ! $DRY_RUN; then
      git -C "$dir" checkout estable
    else
      dry "  git checkout estable"
    fi
  elif git -C "$dir" show-ref --verify --quiet "refs/remotes/arba/estable" 2>/dev/null; then
    info "  [branch] checkout estable (desde arba/estable)"
    if ! $DRY_RUN; then
      git -C "$dir" checkout -b estable --track arba/estable
    else
      dry "  git checkout -b estable --track arba/estable"
    fi
  else
    warn "  [branch] arba/estable no encontrada todavia — hacé 'git fetch arba' primero"
  fi
}

# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------
echo ""
echo "============================================================"
echo "  setup-git-remotes.sh"
$DRY_RUN && echo "  ** MODO DRY-RUN — sin cambios reales **"
echo "============================================================"
echo ""

for entry in "${REPOS[@]}"; do
  IFS=':' read -r rel_path origin_slug personal_slug arba_slug <<< "$entry"

  abs_path="$ROOT_DIR/$rel_path"
  # Normalizar la ruta raiz
  [[ "$rel_path" == "." ]] && abs_path="$ROOT_DIR"

  if [[ ! -d "$abs_path/.git" ]] && [[ ! -f "$abs_path/.git" ]]; then
    warn "Saltando $rel_path — no es un repo git (submodulo no inicializado?)"
    echo ""
    continue
  fi

  echo -e "${CYAN}→ ${rel_path}${NC}"

  # origin (siempre)
  set_remote "$abs_path" "origin" "${GH_BASE_ORIGIN}/${origin_slug}.git"

  # personal (si se especifico)
  if [[ -n "$personal_slug" ]]; then
    set_remote "$abs_path" "personal" "${GH_BASE_PERSONAL}/${personal_slug}.git"
  fi

  # arba (si se especifico)
  has_arba=false
  if [[ -n "$arba_slug" ]]; then
    set_remote "$abs_path" "arba" "${ARBA_BASE}/${arba_slug}.git"
    has_arba=true
  fi

  # Si tiene arba, moverse a estable
  if $has_arba; then
    checkout_estable "$abs_path"
  fi

  echo ""
done

echo "============================================================"
echo "  Listo. Para traer todos los remotos:"
echo "    git fetch --all"
echo "    git submodule foreach 'git fetch --all'"
echo "============================================================"
echo ""

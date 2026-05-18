#!/usr/bin/env bash
set -euo pipefail

# Revisa el estado de cada submódulo vs un remoto/branch de referencia.
# - Determina la rama remota objetivo (develop/main/master) por prioridad.
# - Reporta si el submódulo está up-to-date, behind, ahead o diverged.
#
# Variables de entorno:
#   PRIMARY_REMOTE   Remoto a usar como referencia (default: upstream). Ej: upstream|origin|org
#   FALLBACK_BRANCHES Lista de ramas a intentar en orden (default: "develop main master")
#   SHOW_COMMITS     1 para listar commits pendientes (default: 0)
#   MAX_COMMITS      Máximo de commits a listar cuando SHOW_COMMITS=1 (default: 5)
#
# Uso:
#   PRIMARY_REMOTE=upstream ./scripts/submodules-status.sh
#   PRIMARY_REMOTE=origin SHOW_COMMITS=1 MAX_COMMITS=10 ./scripts/submodules-status.sh

PRIMARY_REMOTE="${PRIMARY_REMOTE:-upstream}"
FALLBACK_BRANCHES=( ${FALLBACK_BRANCHES:-develop main master} )
SHOW_COMMITS="${SHOW_COMMITS:-0}"
MAX_COMMITS="${MAX_COMMITS:-5}"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Error: debe ejecutarse dentro del superproyecto Git" >&2
  exit 1
fi

# Asegura que los submódulos están presentes
if [ ! -f .gitmodules ]; then
  echo "No hay .gitmodules en este repositorio" >&2
  exit 0
fi

echo "Remoto primario: ${PRIMARY_REMOTE}" 

declare -i total=0 up_to_date=0 behind=0 ahead=0 diverged=0 missing_remote=0 missing_branch=0

while IFS= read -r key; do
  total+=1
  path=$(echo "$key" | sed 's/^submodule\.//; s/\.path$//')
  sm_path=$(git config -f .gitmodules --get "submodule.${path}.path" || true)
  sm_url=$(git config -f .gitmodules --get "submodule.${path}.url" || true)

  echo "\n==> ${sm_path:-<sin-path>} (${sm_url})"

  if [ -z "${sm_path}" ]; then
    echo "  - No se pudo resolver el path del submódulo ${path} desde .gitmodules"
    continue
  fi

  if [ ! -d "$sm_path/.git" ]; then
    echo "  - Submódulo no inicializado. Ejecuta: git submodule update --init --recursive -- ${sm_path}"
    continue
  fi

  # Fetch de todos los remotos del submódulo
  git -C "$sm_path" remote -v | awk '{print $1}' | sort -u | while read -r r; do git -C "$sm_path" fetch --prune "$r" >/dev/null 2>&1 || true; done

  if ! git -C "$sm_path" remote get-url "$PRIMARY_REMOTE" >/dev/null 2>&1; then
    echo "  - Remoto '${PRIMARY_REMOTE}' no definido en este submódulo"
    missing_remote+=1
    continue
  fi

  target_ref=""
  for b in "${FALLBACK_BRANCHES[@]}"; do
    if git -C "$sm_path" rev-parse --verify --quiet "refs/remotes/${PRIMARY_REMOTE}/${b}" >/dev/null; then
      target_ref="refs/remotes/${PRIMARY_REMOTE}/${b}"
      break
    fi
  done

  if [ -z "$target_ref" ]; then
    echo "  - Ninguna rama encontrada en ${PRIMARY_REMOTE} ({${FALLBACK_BRANCHES[*]}})"
    missing_branch+=1
    continue
  fi

  head_sha=$(git -C "$sm_path" rev-parse HEAD)
  target_sha=$(git -C "$sm_path" rev-parse "$target_ref")

  if [ "$head_sha" = "$target_sha" ]; then
    echo "  - up-to-date con ${PRIMARY_REMOTE}/$(basename "$target_ref")"
    up_to_date+=1
    continue
  fi

  base=$(git -C "$sm_path" merge-base "$head_sha" "$target_sha" || true)
  if [ -z "$base" ]; then
    echo "  - diverged (sin ancestro común) vs ${PRIMARY_REMOTE}/$(basename "$target_ref")"
    diverged+=1
  else
    if [ "$base" = "$head_sha" ]; then
      echo "  - behind respecto a ${PRIMARY_REMOTE}/$(basename "$target_ref")"
      behind+=1
      if [ "$SHOW_COMMITS" = "1" ]; then
        echo "    Commits por incorporar (hasta ${MAX_COMMITS}):"
        git -C "$sm_path" log --oneline --decorate --no-merges -n "$MAX_COMMITS" "$head_sha".."$target_sha" | sed 's/^/      /'
      fi
    elif [ "$base" = "$target_sha" ]; then
      echo "  - ahead respecto a ${PRIMARY_REMOTE}/$(basename "$target_ref")"
      ahead+=1
      if [ "$SHOW_COMMITS" = "1" ]; then
        echo "    Commits locales no publicados (hasta ${MAX_COMMITS}):"
        git -C "$sm_path" log --oneline --decorate --no-merges -n "$MAX_COMMITS" "$target_sha".."$head_sha" | sed 's/^/      /'
      fi
    else
      echo "  - diverged vs ${PRIMARY_REMOTE}/$(basename "$target_ref")"
      diverged+=1
      if [ "$SHOW_COMMITS" = "1" ]; then
        echo "    Commits en remoto faltantes (hasta ${MAX_COMMITS}):"
        git -C "$sm_path" log --oneline --decorate --no-merges -n "$MAX_COMMITS" "$base".."$target_sha" | sed 's/^/      /'
        echo "    Commits locales (hasta ${MAX_COMMITS}):"
        git -C "$sm_path" log --oneline --decorate --no-merges -n "$MAX_COMMITS" "$base".."$head_sha" | sed 's/^/      /'
      fi
    fi
  fi

done < <(git config -f .gitmodules --name-only --get-regexp '^submodule\..*\.path$')

echo "\nResumen:"
echo "  Total:           $total"
echo "  up-to-date:      $up_to_date"
echo "  behind:          $behind"
echo "  ahead:           $ahead"
echo "  diverged:        $diverged"
echo "  sin remoto:      $missing_remote"
echo "  sin rama remota: $missing_branch"

# Sugerencias
if [ "$behind" -gt 0 ]; then
  echo "\nSugerencia: para integrar cambios de un submódulo en estable, puedes:"
  echo "  - git -C <submod> merge ${PRIMARY_REMOTE}/<branch>   # si tienes una rama de integración"
  echo "  - o elegir un SHA estable y fijarlo en el superproyecto (commit del submódulo)"
fi

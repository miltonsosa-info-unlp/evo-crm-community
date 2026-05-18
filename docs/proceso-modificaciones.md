# Proceso de modificación e integración (forks + submódulos)

## Objetivo
- Incorporar tempranamente el proyecto open source en la organización.
- Contribuir upstream todo cambio genérico (core/fixes) vía PRs.
- Mantener internos los cambios específicos del dominio de la organización.
- Operar con forks y una rama agregadora `estable` para desplegar.

## Alcance y supuestos
- Este repositorio principal usa submódulos Git para varios componentes.
- El remoto oficial del open source se denomina `upstream`.
- El remoto de escritura (fork de la organización en GitLab) se denomina `org`.
- Opcionalmente, cada desarrollador puede tener su propio fork (`origin` o `dev`) para subir ramas de trabajo personales.
- La rama agregadora de deploy es `estable` (en el superproyecto y, si aplica, también en los subrepos mantenidos por la org).

Puedes ajustar los nombres de remotos si ya usan otra convención; el script incluido es configurable.

## Convenciones de ramas y remotos
- `main`/`develop`: ramas activas del upstream (según cada repo).
- `feature/<tema>` / `fix/<tema>`: ramas de trabajo.
- `estable`: rama agregadora para releases internas (superproyecto). Fija los SHAs de cada submódulo que desplegamos.
- Remotos por submódulo:
  - `upstream`: repo oficial open source (solo lectura).
  - `org`: fork de la organización en GitLab (lectura/escritura interna).
  - `origin`/`dev`: fork personal del desarrollador (opcional).

## Preparación del entorno (clonado y submódulos)
1. Clonar el superproyecto con submódulos:
   - git clone --recurse-submodules <url-del-superproyecto>
   - Si ya clonaste: git submodule update --init --recursive
2. En cada submódulo, agregar remotos:
   - git -C <path/submodulo> remote add upstream <url-oficial>
   - git -C <path/submodulo> remote add org <url-gitlab-org>
   - (opcional) git -C <path/submodulo> remote add origin <url-fork-personal>
3. Si un submódulo será modificado por la organización frecuentemente, se recomienda que su `origin` (o su URL en .gitmodules) apunte al fork de la organización (`org`). Para los que permanecen “vanilla”, mantener la URL oficial.

## Flujo para un cambio
1. Abrir/relacionar issue en upstream si es bugfix/mejora general.
2. Crear rama de trabajo desde la base correcta del submódulo:
   - git -C <path/submodulo> fetch upstream
   - git -C <path/submodulo> switch -c feature/<tema> upstream/develop (o upstream/main)
3. Implementar y commitear.
4. Publicar la rama en tu fork personal u org, según preferencia:
   - git -C <path/submodulo> push origin feature/<tema>
   - y/o: git -C <path/submodulo> push org feature/<tema>
5. Crear PR al upstream desde tu fork (core/fixes). Mantener el hilo con feedback.
6. En paralelo, abrir MR interno hacia `estable` (o rama de integración interna) para testing y despliegue temporal si es necesario.
7. Una vez mergeado upstream, sincronizar el fork de la organización y actualizar el superproyecto para fijar el nuevo SHA del submódulo en `estable`.

## Actualización de `estable` (superproyecto)
- Seleccionar qué SHAs de cada submódulo formarán parte.
- Actualizar los punteros de submódulos en el superproyecto:
  - git submodule update --remote -- <path> (si está configurado el `branch` en .gitmodules) o
  - git -C <path> fetch <remoto>; git -C <path> checkout <sha-o-rama>; luego commitear el cambio del submódulo en el superproyecto.
- Crear MR hacia `estable` en el superproyecto, correr CI/CD y desplegar.

## Cómo cambiar URLs y ramas de submódulos
Para que al clonar todos obtengan los mismos orígenes, cambia y commitea en `.gitmodules`.

- Ver nombre y path del submódulo:
  - git config -f .gitmodules --get-regexp '^submodule\\..*\\.path$'

- Cambiar URL para un submódulo “modificado por la org” (apuntar al fork de la org):
  - git config -f .gitmodules submodule.<NOMBRE>.url <url-gitlab-org>
  - git add .gitmodules
  - git submodule sync -- <path/submodulo>

- Mantener “oficial” en submódulos sin cambios (apuntar al upstream):
  - git config -f .gitmodules submodule.<NOMBRE>.url <url-upstream>
  - git add .gitmodules
  - git submodule sync -- <path/submodulo>

- Fijar la rama a trackear (opcional, útil para `git submodule update --remote`):
  - git submodule set-branch --branch develop <path/submodulo>
  - o: git config -f .gitmodules submodule.<NOMBRE>.branch develop

- Re-inicializar/actualizar tras cambios:
  - git submodule update --init --recursive

Dentro del submódulo, puedes mantener varios remotos útiles para PRs:
- git -C <path/submodulo> remote add upstream <url-oficial>
- git -C <path/submodulo> remote add org <url-gitlab-org>
- git -C <path/submodulo> remote set-url origin <url-deseada>

## Política de qué se comparte vs. qué queda interno
- Cambios generales del core, bugfixes reproducibles, mejoras de performance y DX: siempre PR al upstream.
- Integraciones específicas del negocio, toggles internos, credenciales, pipelines: permanecen internos.
- Cuando un cambio interno madura y es generalizable, refactorizar y proponer PR al upstream.

## CI/CD y clonados reproducibles
- En pipelines: git submodule sync --recursive && git submodule update --init --recursive --jobs 8
- Recomendado: git config --global submodule.recurse true (para que muchos comandos respeten submódulos).

## Script de verificación de submódulos
Se añadió `scripts/submodules-status.sh` que:
- Recorre submódulos y compara el commit actual con el remoto principal.
- Detecta si hay commits nuevos en `develop`/`main` (configurable).
- Reporta estado: up-to-date, behind, ahead o diverged.

Uso básico:
- PRIMARY_REMOTE=upstream ./scripts/submodules-status.sh
- PRIMARY_REMOTE=origin ./scripts/submodules-status.sh
- Mostrar los commits que faltan (máx 5): SHOW_COMMITS=1 ./scripts/submodules-status.sh

Variables:
- PRIMARY_REMOTE (por defecto: upstream)
- FALLBACK_BRANCHES (por defecto: "develop main master")
- SHOW_COMMITS=0|1, MAX_COMMITS=N (por defecto: 5)

Con este flujo y el script podrás evaluar con rapidez qué subrepos necesitan integración antes de mover `estable`.

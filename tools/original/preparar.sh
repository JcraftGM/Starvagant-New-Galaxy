#!/usr/bin/env bash
# Prepara una carpeta de trabajo para exportar robots y objetos del Starvagant original.
# El original (MySpaceTrave) solo se LEE: se copian sus fuentes a la carpeta de trabajo.
#
#   tools/original/preparar.sh <copia de MySpaceTrave (rama JDL-desarrollo)> <carpeta de trabajo>
#   cd <carpeta de trabajo>
#   npx tsx exportar_robots.ts <repo de New Galaxy>
#   npx tsx exportar_objetos.ts <repo de New Galaxy> <copia de MySpaceTrave>
set -euo pipefail
ORIG=$(cd "$1" && pwd)
AQUI=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$2"
TRABAJO=$(cd "$2" && pwd)

mkdir -p "$TRABAJO/orig/packages/client/public/animaciones"
rm -rf "$TRABAJO/orig/packages/client/src" "$TRABAJO/orig/packages/shared"
cp -r "$ORIG/packages/client/src" "$TRABAJO/orig/packages/client/src"
cp -r "$ORIG/packages/shared" "$TRABAJO/orig/packages/shared"
cp "$ORIG/packages/client/public/animaciones/robot.anim" "$TRABAJO/orig/packages/client/public/animaciones/"
cp "$AQUI"/*.ts "$AQUI"/*.json "$TRABAJO/"

cd "$TRABAJO"
[ -f package.json ] || npm init -y >/dev/null
npm pkg set type=module >/dev/null
npm install --no-audit --no-fund three@0.186.1 zod@4 tsx@4 >/dev/null
mkdir -p node_modules/@mst
ln -sfn "$TRABAJO/orig/packages/shared" node_modules/@mst/shared
echo "Listo: $TRABAJO"

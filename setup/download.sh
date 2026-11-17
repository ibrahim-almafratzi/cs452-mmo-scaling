#!/usr/bin/env bash
# Downloads every server jar at a pinned build, so all runs use identical software.
# If an official download fails (MultiPaper in particular is barely maintained), it takes
# our backup copy from the repo's GitHub release instead (needs `gh auth login` while the
# repo is private).
# Usage: ./setup/download.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p jars

PAPER_URL=https://fill-data.papermc.io/v1/objects/234a9b32098100c6fc116664d64e36ccdb58b5b649af0f80bcccb08b0255eaea/paper-1.20.1-196.jar
FOLIA_URL=https://fill-data.papermc.io/v1/objects/c533d8886c60e1db17ebcf841b862731ab0a18d72377f37189930c3324eb7759/folia-1.20.1-17.jar
VELOCITY_URL=https://fill-data.papermc.io/v1/objects/fb599cbda6a6d01decce5e281f71f51cae7cacffcfafca32a09601f407b0583e/velocity-3.4.0-566.jar
MP_BASE=https://api.multipaper.io/v2/projects/multipaper/versions/1.20.1/builds/60/downloads
BACKUP_REPO=ibrahim-almafratzi/cs452-mmo-scaling
BACKUP_TAG=v0.1-midterm

fetch() { # fetch <url> <output file>
  if [ -f "jars/$2" ]; then echo "have   $2"; return; fi
  echo "fetch  $2"
  if curl -fsSL --retry 3 -o "jars/$2.part" "$1"; then
    mv "jars/$2.part" "jars/$2"
  else
    echo "       official download failed, using the backup in $BACKUP_REPO ($BACKUP_TAG)"
    rm -f "jars/$2.part"
    gh release download "$BACKUP_TAG" -R "$BACKUP_REPO" -p "$2" -D jars
  fi
}

fetch "$PAPER_URL"    paper.jar
fetch "$FOLIA_URL"    folia.jar
fetch "$VELOCITY_URL" velocity.jar
fetch "$MP_BASE/multipaper-1.20.1-60.jar"         multipaper.jar
fetch "$MP_BASE/multipaper-master-2.12.3-all.jar" multipaper-master.jar

echo "done: $(ls jars | tr '\n' ' ')"

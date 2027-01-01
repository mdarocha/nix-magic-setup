#!/usr/bin/env bash
# Determinate Nix adds a `provenance` column to ValidPaths, which cache-nix-action's database merge
# fails on: https://github.com/nix-community/cache-nix-action/issues/372
# Without the migration's record, Nix adds the column back. The merge copies the record but not the
# column, so this has to run on both sides of it.
set -euo pipefail

readonly DB=/nix/var/nix/db/db.sqlite

if [ "$(sudo sqlite3 "$DB" "select count(*) from pragma_table_info('ValidPaths') where name = 'provenance'")" -gt 0 ]; then
    sudo sqlite3 "$DB" 'alter table ValidPaths drop column provenance'
fi
sudo sqlite3 "$DB" "delete from SchemaMigrations where migration like '%-provenance'"

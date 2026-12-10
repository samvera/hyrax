#!/bin/sh
set -e

bundle update --all
yarn install

bundle show > bundle-webapp.log

cd ../hyrax-engine

bundle update --all
yarn install

bundle show > bundle-engine.log

# Run the command
exec "$@"

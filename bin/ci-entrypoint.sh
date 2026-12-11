#!/bin/sh
set -e

cd ../hyrax-webapp
bundle update --all
yarn install
bundle show > tmp/bundle-webapp.log

cd ../hyrax-engine
bundle update --all
yarn install
bundle show > tmp/bundle-engine.log

# Run the command
exec "$@"

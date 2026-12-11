#!/bin/sh
set -e

cd ../hyrax-webapp
bundle update --all
yarn install
bundle show

cd ../hyrax-engine
bundle update --all
yarn install
bundle show

# Run the command
exec "$@"

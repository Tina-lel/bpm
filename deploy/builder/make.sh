#!/usr/bin/env bash

if [[ ! -d "./builder-data" ]]; then
    mkdir -p builder-data/mirror-data
fi

clear && docker-compose down --timeout 0 && docker-compose up -d --build && docker-compose logs --follow

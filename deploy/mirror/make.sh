#!/usr/bin/env bash

if [[ ! -d "./mirror-data" ]]; then
    mkdir -p mirror-data
fi

clear && docker-compose down --timeout 0 && docker-compose up -d --build && docker-compose logs --follow

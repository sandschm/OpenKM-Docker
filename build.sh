#!/usr/bin/env bash
docker build . -f Dockerfile.openkm -t openkm:`cat version` -t openkm:latest

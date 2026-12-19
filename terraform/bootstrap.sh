#!/bin/bash
set -eu
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=5 update
apt-get -o Acquire::Retries=5 install -y docker.io docker-compose-v2
systemctl enable --now docker
snap list amazon-ssm-agent || snap install amazon-ssm-agent --classic
snap start --enable amazon-ssm-agent

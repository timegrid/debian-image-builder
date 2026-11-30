#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./docker.sh suite
#%
#%   Tests an image build for docker.
#%
#% Arguments:
#%   suite  debian codename (e.g. 'bookworm')
#%
#% Properties:
#%   image  debian:<SUITE>-slim

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --root \
       -- "$@"
dockerDir="$dockerDir"

# Options
while true; do
    case "$1" in
       --) shift; break ;;
       *)  usage "ERROR: unknown flag '$1'." 1 ;;
    esac
done

# Arguments
suite="${1:-}"; shift || usage "missing argument: suite" 1

# Configuration
image="debian:$suite-slim"


#------------------------------------------------------------------------------
#%% Build the docker image
#%% @scripts/docker/build.sh
#------------------------------------------------------------------------------

if ! docker image inspect "$image" &> /dev/null; then
    "$dockerDir/build.sh" "$suite" "$image"
fi


#------------------------------------------------------------------------------
#%% Run the docker container
#------------------------------------------------------------------------------

title "Run the docker container"
info "image" "$image"
docker run --pull=never --rm -it $image bash


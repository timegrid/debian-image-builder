#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./clean
#%
#%   Cleans all builder artifacts for a complete rebuild
#%
#% Options:
#%   -h, --help              display this help
#%       --colorless         omit colors

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --root --confirm -- "$@"
builderDataDir="$builderDataDir"

# Configuration
pool="dib-builder"
domains=
for suite in "${!debianVersions[@]}"; do
    domains="$domains $suite-builder.test"
done

# Paths
imageDir="$builderDataDir/image"
poolDir="$builderDataDir/pool"
xmlDir="$builderDataDir/xml"


#------------------------------------------------------------------------------
#%% Destroy/Undefine libvirt domains
#------------------------------------------------------------------------------

title "Destroy/Undefine libvirt domains"
for domain in ${domains[*]}; do
    domInfo="$(virsh dominfo "$domain" 2> /dev/null)" || true
    if grep -q "^State:.*running" <<< "$domInfo"; then
        virsh destroy "$domain" > /dev/null
    fi
    if virsh dominfo "$domain" &> /dev/null; then
        virsh undefine "$domain" > /dev/null
    fi
done
success


#------------------------------------------------------------------------------
#%% Delete disk images
#------------------------------------------------------------------------------

title "Delete disk images"
rm -rf "$imageDir"
success


#------------------------------------------------------------------------------
#%% Destroy/Delete/Undefine libvirt pools
#------------------------------------------------------------------------------

title "Destroy/Delete/Undefine libvirt pools"
poolInfo="$(virsh pool-info "$pool" 2> /dev/null)" || true
if grep -q "^State:.*running" <<< "$poolInfo"; then
    virsh pool-destroy "$pool" > /dev/null
fi
if virsh pool-info "$pool" &> /dev/null; then
    virsh pool-undefine "$pool" > /dev/null
fi
rm -rf "$poolDir"
success


#------------------------------------------------------------------------------
#%% Remove libvirt xml folder
#------------------------------------------------------------------------------

title "Remove libvirt xml folder"
if [ -d "$xmlDir" ]; then
    find "$xmlDir" -maxdepth 1 -type f -name "*.xml" -delete
    rmdir "$xmlDir"
fi
success

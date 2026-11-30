#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./clean.sh
#%
#%   Cleans all artifacts (except caches/buildlogs) for a complete rebuild

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --root --confirm -- "$@"
debuerreotypeDir="$debuerreotypeDir"
debootstrapDir="$debootstrapDir"
aptcacherngDir="$aptcacherngDir"
dockerDir="$dockerDir"
libvirtDir="$libvirtDir"
ansibleDir="$ansibleDir"
builderDir="$builderDir"

# Configuration
network="dib"


#------------------------------------------------------------------------------
#%% Run builder clean script
#------------------------------------------------------------------------------

"$builderDir"/clean.sh --yes


#------------------------------------------------------------------------------
#%% Run ansible clean script
#------------------------------------------------------------------------------

"$ansibleDir"/clean.sh --yes


#------------------------------------------------------------------------------
#%% Run libvirt clean script
#------------------------------------------------------------------------------

"$libvirtDir"/clean.sh --yes


#------------------------------------------------------------------------------
#%% Destroy/Undefine shared libvirt/ansible/builder network
#------------------------------------------------------------------------------

title "Destroy/Undefine libvirt network"
netInfo="$(virsh net-info "$network" 2> /dev/null)" || true
if grep -q "^Active:.*yes" <<< "$netInfo"; then
    virsh net-destroy "$network" > /dev/null
    virsh net-undefine "$network" > /dev/null
fi
success


#------------------------------------------------------------------------------
#%% Run docker clean script
#------------------------------------------------------------------------------

"$dockerDir"/clean.sh --yes


#------------------------------------------------------------------------------
#%% Run debuerreotype clean script
#------------------------------------------------------------------------------

"$debuerreotypeDir"/clean.sh --yes


#------------------------------------------------------------------------------
#%% Run debootstrap clean script
#------------------------------------------------------------------------------

"$debootstrapDir"/clean.sh --yes


#------------------------------------------------------------------------------
#%% Run apt-cacher-ng clean script
#------------------------------------------------------------------------------

"$aptcacherngDir"/clean.sh --yes


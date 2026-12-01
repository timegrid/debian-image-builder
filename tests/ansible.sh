#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./ansible.sh suite
#%
#%   Tests the ansible provisioning for a libvirt VM.
#%
#% Arguments:
#%   suite          debian codename (e.g. 'bookworm')
#%
#% Properties:
#%   pool           dib-ansible
#%   network        dib 192.168.100.0/24
#%   ip             192.168.100.(100+<DEBIAN_VERSION>)
#%   domain         <SUITE>-ansible.test
#%   cpus           2
#%   memory         4096
#%   imageSize      5G
#%   imageLvSize    100%

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --root \
       -- "$@"
ansibleDir="$ansibleDir"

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
domain="$suite-ansible.test"
ip="192.168.100.1$(printf "%02d" "${debianVersions[$suite]}")/24"


#------------------------------------------------------------------------------
#%% Build the libvirt domain and provision it with ansible
#%% @scripts/ansible/build.sh
#------------------------------------------------------------------------------

"$ansibleDir/build.sh" --suite "$suite" "$domain" "$ip"


#------------------------------------------------------------------------------
#%% Connect to the libvirt domain via ssh (admin user)
#------------------------------------------------------------------------------

title "Connect to the libvirt domain via ssh (admin user)"
ssh -i $libvirtDir/ssh/libvirtlocal "admin@$domain"


#------------------------------------------------------------------------------
#%% Shutdown the libvirt domain
#------------------------------------------------------------------------------

title "Shutdown the libvirt domain"
if ! virsh dominfo "$domain" | grep -q "^State:.*running"; then
    info "not running, skipping destruction"
else
    virsh shutdown "$domain"
fi
success


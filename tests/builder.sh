#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./builder.sh suite
#%
#%   Tests builder libvirt VMs provisioned via ansible.
#%
#% Arguments:
#%   suite          debian codename (e.g. 'bookworm')
#%
#% Properties:
#%   pool           dib-builder
#%   ip4net         192.168.100.(200+<DEBIAN_VERSION>)/24
#%   ip6net         fd00:d1b::(200+<DEBIAN_VERSION>)/64
#%   domain         <SUITE>-builder.test
#%   cpus           4
#%   memory         8192
#%   imageSize      100G
#%   imageLvSize    20%

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --root \
       -- "$@"
builderDir="$builderDir"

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
domain="$suite-builder.test"
ip4Net="192.168.100.2$(printf "%02d" "${debianVersions[$suite]}")/24"
ip6Net="fd00:d1b::1$(printf "%02d" "${debianVersions[$suite]}")/64"


#------------------------------------------------------------------------------
#%% Build the builder libvirt domain and provision it with ansible
#%% @scripts/builder/build.sh
#------------------------------------------------------------------------------

ansibleArgs=(
    --suite     "$suite"
    --ip6-net   "$ip6Net"
)
"$builderDir/build.sh" "${ansibleArgs[@]}" "$domain" "$ip4Net"


#------------------------------------------------------------------------------
#%% Build docker on builder VM
#------------------------------------------------------------------------------

title "Build docker on builder VM"
ssh -tti "$libvirtDir/ssh/libvirtlocal" "root@$domain" \
    /opt/debian-image-builder/tests/docker.sh "$suite"
success


#------------------------------------------------------------------------------
#%% Build libvirt on builder VM
#------------------------------------------------------------------------------

title "Build libvirt on builder VM"
ssh -tti "$libvirtDir/ssh/libvirtlocal" "root@$domain" \
    /opt/debian-image-builder/tests/libvirt.sh --keep "$suite"
success


#------------------------------------------------------------------------------
#%% Run an apt-cacher-ng docker service
#%% @scripts/apt-cacher-ng/start.sh
#------------------------------------------------------------------------------

$aptcacherngDir/start.sh
trap "$aptcacherngDir/stop.sh" EXIT


#------------------------------------------------------------------------------
#%% Setup nesting (ssh port map, apache2 service)
#------------------------------------------------------------------------------

ansibleArgs=(
    --verbose
    --timeout 100
    --inventory "$domain",
    --user root
    --tags nested
)

title "Setup nesting (ssh port map, apache2 service)"
ansible-playbook "${ansibleArgs[@]}" "$ansibleDir/debian.yml"
success


#------------------------------------------------------------------------------
#%% Test nested ssh
#------------------------------------------------------------------------------

title "Test nested ssh"
ssh -i "$libvirtDir/ssh/libvirtlocal" -p "22$(printf "%02d" "${debianVersions[$suite]}")" \
    "root@nested.$domain"
success


#------------------------------------------------------------------------------
#%% Test nested apache2 service
#------------------------------------------------------------------------------

title "Test apache2 service response (builder, nested)"
info "builder" "$(curl -s "$domain")"
info "nested" "$(curl -s "nested.$domain")"
success


#------------------------------------------------------------------------------
#%% Shutdown the builder libvirt domain
#------------------------------------------------------------------------------

title "Shutdown the libvirt domain"
if ! virsh dominfo "$domain" | grep -q "^State:.*running"; then
    info "not running, skipping destruction"
else
    virsh shutdown "$domain"
fi
success


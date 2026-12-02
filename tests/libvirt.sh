#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./libvirt.sh [OPTIONS] suite
#%
#%   Tests an image build for libvirt.
#%
#% Arguments:
#%   suite      debian codename (e.g. 'bookworm')
#%
#% Options:
#%   --dhcp     use dhcp instead of static ip
#%   --keep     keep the domain running
#%
#% Properties:
#%                  HOST                          GUEST
#%   network        dib 192.168.100.0/24          dibnested 10.0.0.0/24
#%   ip             192.168.100.<DEBIAN_VERSION>  10.0.0.<DEBIAN_VERSION>
#%   domain         <SUITE>-libvirt.test          <SUITE>-nested-libvirt.test
#%   pool           dib-libvirt
#%   cpus           2
#%   memory         4096
#%   imageSize      5G
#%   imageLvSize    100%

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --root \
       --long "dhcp:,keep:" \
       -- "$@"
libvirtDir="$libvirtDir"
nested="$nested"

# Options
dhcp=false
keep=false
while true; do
    case "$1" in
       --dhcp) dhcp=true ; shift ;;
       --keep) keep=true ; shift ;;

       --) shift; break ;;
       *)  usage "ERROR: unknown flag '$1'." 1 ;;
    esac
done

# Arguments
suite="${1:-}"; shift || usage "missing argument: suite" 1

# Configuration
if [ "$nested" = "kvm" ]; then
    network="dibnested"
    sshdKeys="$libvirtDir/ssh"
    domain="$suite-nested-libvirt.test"
    ip="10.0.0.${debianVersions[$suite]}/24"
else
    network="dib"
    sshdKeys="$libvirtDir/ssh"
    domain="$suite-libvirt.test"
    ip="192.168.100.${debianVersions[$suite]}/24"
fi

# Interface
interface="static"
if $dhcp; then interface="dhcp"; fi


#------------------------------------------------------------------------------
#%% Build the libvirt domain
#%% @scripts/libvirt/build.sh
#------------------------------------------------------------------------------

if ! virsh dominfo "$domain" &> /dev/null; then
    buildArgs=(
        --network-name     "$network"
        --network-ip4-net  "$ip"
        --domain-name      "$domain"
        --domain-sshd-keys "$sshdKeys"
        --domain-interface "$interface"
    )
    if ! $dhcp; then buildArgs+=( --domain-ip4 "$ip"); fi
    "$libvirtDir/build.sh" "${buildArgs[@]}" "$suite"
fi


#------------------------------------------------------------------------------
#%% Start libvirt network
#------------------------------------------------------------------------------

title "Start libvirt network"
info "name" "$network"
if virsh net-info "$network" 2> /dev/null | grep -q "^Active:.*yes"; then
    info "network already started"
else
    virsh net-start "$network"
fi
success


#------------------------------------------------------------------------------
#%% Start the libvirt domain
#------------------------------------------------------------------------------

title "Start the libvirt domain"
if virsh dominfo "$domain" | grep -q "^State:.*running"; then
    info "domain already running, skipping start."
else
    virsh start "$domain"
fi
success


#------------------------------------------------------------------------------
#%% Wait for the libvirt domain to boot
#------------------------------------------------------------------------------

title "Wait for the libvirt domain to boot"
echo -n "  ..."
while ! virsh dominfo "$domain" | grep -q "^State:.*running"; do
    echo -n "."
    sleep 1
done;
echo
success


#------------------------------------------------------------------------------
#%% Connect to the libvirt domain via serial console
#------------------------------------------------------------------------------

title "Connect to the libvirt domain via serial console"
echo -e "\n> Connecting to VM via serial console ..."
virsh console "$domain"


#------------------------------------------------------------------------------
#%% Connect to the libvirt domain via ssh
#------------------------------------------------------------------------------

title "Connect to the libvirt domain via ssh"
if $dhcp; then
    ip="$(virsh net-dhcp-leases "$network" | grep -oP "(\d{1,3}\.){3}\d{1,3}(?=.*$domain)")"
fi
ssh -i $libvirtDir/ssh/libvirtlocal "root@${ip%/*}"
[ $keep ] && exit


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


#!/usr/bin/env bash
# For copyright and license terms, see LICENSE.txt (top level of repository)
# Repository: https://github.com/timegrid/debian-image-builder
#
#% Usage: ./build.sh [OPTIONS] domain ip4-net
#%
#%   Builds a debian libvirt builder domain and provisions it with ansible.
#%
#%   Differences from the ansible build script:
#%   - 8 cpus
#%   - 8192 memory
#%   - 100G disk size
#%   - 60G VG space empty for VMs (kvm in kvm)
#%   - Ansible provisioned debian-image-builder within the VM
#%
#% Arguments:
#%   domain:                      name of the domain (e.g. domain.test)
#%   ip4-net:                     ipv4 of the domain (with cidr, e.g. 192.168.100.10/24)
#%
#% Options:
#%   -s, --suite=SUITE            codename of debian version
#%       --tags=TAGS              ansible tags (default: setup)
#%       --ip6-net=IPNET          ipv6 of the domain (with cidr, e.g. fd00:d1b::10/64)
#%       --image-size=SIZE        size of the disk (default: '50G')
#%       --image-lv-size=LVSIZE   size of the root lv in percent (default: 10)
#%       --cpus=INT               number of cpus (default: 4)
#%       --memory=INT             amount of memory (default: 8192)
#%
#%       --libvirt-data-dir=PATH  path to libvirt data dir (default: ./data/builder/)
#%       --pool-name=NAME         name of the pool (default: 'dib-builder')

set -eu

# Project
scriptDir="$(dirname "$(readlink -vf "$0")")"
source "$scriptDir/.project.sh" \
       --short "s:t:" \
       --long  "suite:,tags:,ip6-net:,image-size:,image-lv-size:,libvirt-data-dir:,pool-name:" \
       --root \
       -- "$@"
aptcacherngDir="$aptcacherngDir"
libvirtDir="$libvirtDir"
ansibleDir="$ansibleDir"
ansibleDataDir="$ansibleDataDir"
builderDataDir="$builderDataDir"
debianDefault="$debianDefault"

# Options
suite="$debianDefault"
tags="setup,builder"
ip6Net=
imageSize=100G
imageLvSize=20
cpus=8
memory=8192
libvirtDataDir="$builderDataDir"
poolName="dib-builder"
while true; do
    case "$1" in
       -s | --suite)       suite="$2"          ; shift 2 ;;
       -t | --tags)        tags="$2"           ; shift 2 ;;
       --ip6-net)          ip6Net="$2"         ; shift 2 ;;
       --image-size)       imageSize="$2"      ; shift 2 ;;
       --image-lv-size)    imageLvSize="$2"    ; shift 2 ;;
       --cpus)             cpus="$2"           ; shift 2 ;;
       --memory)           memory="$2"         ; shift 2 ;;
       --libvirt-data-dir) libvirtDataDir="$2" ; shift 2 ;;
       --pool-name)        poolName="$2"       ; shift 2 ;;

       --) shift; break ;;
       *)  usage "ERROR: unknown flag '$1'." 1 ;;
    esac
done

# Arguments
domain="${1:-}"; shift || usage "missing argument: domain" 1
ip4Net="${1:-}"; shift || usage "missing argument: ip" 1

# Configuration
network="dib"
sshdKeys="$libvirtDir/ssh"
export LIBVIRT_DATA_DIR="$libvirtDataDir"

# Interface
interface="static"

# Ansible
export ANSIBLE_CONFIG="$ansibleDir/ansible.cfg"


#------------------------------------------------------------------------------
#%% Build the libvirt domain
#%% @scripts/libvirt/build.sh
#------------------------------------------------------------------------------

if ! virsh dominfo "$domain" &> /dev/null; then
    buildArgs=(
        --network-name     "$network"
        --network-ip4-net  "$ip4Net"
        --pool-name        "$poolName"
        --domain-name      "$domain"
        --domain-cpus      "$cpus"
        --domain-memory    "$memory"
        --domain-sshd-keys "$sshdKeys"
        --domain-interface "$interface"
        --domain-ip4       "$ip4Net"
        --image-size       "$imageSize"
        --image-lv-size    "$imageLvSize"
    )
    if [ $ip6Net ]; then
        buildArgs+=(
            --network-ip6-net  "$ip6Net"
            --domain-ip6       "$ip6Net"
        )
    fi
    "$libvirtDir/build.sh" "${buildArgs[@]}" "$suite"
fi


#------------------------------------------------------------------------------
#%% Start libvirt network
#------------------------------------------------------------------------------

title "Start libvirt network"
info "name" "$network"
netInfo="$(virsh net-info "$network" 2> /dev/null)"
if grep -q "^Active:.*yes" <<< "$netInfo"; then
    info "network already started"
else
    virsh net-start "$network"
fi
success


#------------------------------------------------------------------------------
#%% Start the libvirt domain
#------------------------------------------------------------------------------

title "Start the libvirt domain"
domInfo="$(virsh dominfo "$domain" 2> /dev/null)"
if grep -q "^State:.*running" <<< "$domInfo"; then
    info "domain already running, skipping start."
else
    virsh start "$domain"
fi
success


#------------------------------------------------------------------------------
#%% Wait for ssh connectivity
#------------------------------------------------------------------------------

title "Wait for ssh connectivity"
echo -n "  ..."
sshOptions="-o BatchMode=yes -o StrictHostKeyChecking=no -o ConnectTimeout=5 ${ip4Net%/*}"
while ! ssh -q $sshOptions 'exit 0'; do
    echo -n "."
    sleep 1
done;
echo
success


#------------------------------------------------------------------------------
#%% Run an apt-cacher-ng docker service
#%% @scripts/apt-cacher-ng/start.sh
#------------------------------------------------------------------------------

$aptcacherngDir/start.sh
trap "$aptcacherngDir/stop.sh" EXIT


#------------------------------------------------------------------------------
#%% Check if host key needs to be added to known hosts
#------------------------------------------------------------------------------

title "Check if host key needs to be added to known_hosts"
ssh -i $libvirtDir/ssh/libvirtlocal "root@${domain}" true
success


#------------------------------------------------------------------------------
#%% Run ansible
#------------------------------------------------------------------------------

ansibleArgs=(
    --verbose
    --timeout 100
    --inventory "$domain",
    --user root
    --tags $tags
)

title "Run ansible"
ansible-playbook "${ansibleArgs[@]}" "$ansibleDir/debian.yml"
success


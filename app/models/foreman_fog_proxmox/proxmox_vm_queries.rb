# frozen_string_literal: true

# Copyright 2019 Tristan Robert

# This file is part of ForemanFogProxmox.

# ForemanFogProxmox is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

# ForemanFogProxmox is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.

# You should have received a copy of the GNU General Public License
# along with ForemanFogProxmox. If not, see <http://www.gnu.org/licenses/>.

module ForemanFogProxmox
  module ProxmoxVMQueries
    include ProxmoxPools
    include ProxmoxVMUuidHelper

    def nodes
      nodes = client.nodes.all if client
      nodes&.sort_by(&:node)
    end

    def available_nodes
      nodes.select { |node| online_node?(node) }
    end

    def find_online_node!(node_id)
      node = client.nodes.get(node_id)
      raise Foreman::Exception, "Proxmox node '#{node_id}' not found" unless node
      raise Foreman::Exception, "Proxmox node '#{node.node}' is not online" unless online_node?(node)

      node
    end

    def online_node?(node)
      node&.status == 'online'
    end

    def storages(node_id = default_node_id, type = 'images')
      node = client.nodes.get node_id
      node ||= default_node
      return [] unless online_node?(node)

      storages = type ? node.storages.list_by_content_type(type) : node.storages.all
      logger.debug("storages(): node_id #{node_id} type #{type}")
      storages.reject { |s| s.enabled.to_i.zero? || s.active.to_i.zero? }.sort_by(&:storage)
    end

    def bridges(node_id = default_node_id)
      node = network_client.nodes.get node_id
      node ||= network_client.nodes.first
      return [] unless online_node?(node)

      bridges = node.networks.all(type: 'any_bridge')
      bridges.sort_by(&:iface)
    end

    # TODO: Pagination with filters
    def vms(opts = {})
      vms = []
      available_nodes.each { |node| vms += node.servers.all + node.containers.all }
      vms.each { |vm| attach_compute_resource_id(vm) }
      if opts.key?(:eager_loading) && opts[:eager_loading]
        vms_eager = []
        vms.each { |vm| vms_eager << attach_compute_resource_id(vm.collection.get(vm.identity)) }
        vms = vms_eager
      end
      ForemanFogProxmox::Vms.new(vms)
    end

    def find_vm_by_uuid(uuid)
      vm = nil
      vmid = extract_vmid(uuid)
      known_nodes = nodes
      offline_nodes = known_nodes.reject { |node| online_node?(node) }.map(&:node)
      resource = find_cluster_vm(vmid)
      if resource
        node = known_nodes.find { |candidate| candidate.node == resource['node'] }
        if online_node?(node)
          vm = find_vm_in_servers_by_vmid(node.send(vm_collection(resource['type'])), vmid)
          logger.debug("found vm #{vmid} on node #{node.node}") if vm
        end
      end
      raise Foreman::Exception, "Cannot locate VM #{vmid}. Some Proxmox nodes are offline: #{offline_nodes.join(', ')}" if vm.nil? && offline_nodes.any?

      vm
    end

    def find_vm_in_servers_by_vmid(servers, vmid)
      vm = servers.get(vmid) unless ForemanFogProxmox::Value.empty?(vmid)
      pool_owner(vm) if vm
      attach_compute_resource_id(vm)
    rescue Fog::Errors::NotFound
      nil
    rescue StandardError => e
      Foreman::Logging.exception(format(_('Failed retrieving proxmox server vm by vmid=%<vmid>s'), vmid: vmid), e)
      raise
    end

    private

    def find_cluster_vm(vmid)
      return if ForemanFogProxmox::Value.empty?(vmid)

      vm_types = %w[qemu lxc]
      client.list_cluster_resources(type: 'vm').find do |entry|
        entry['vmid'].to_s == vmid && vm_types.include?(entry['type'])
      end
    end

    def attach_compute_resource_id(virtual_machine)
      return virtual_machine if virtual_machine.nil?

      virtual_machine.compute_resource_id = id if virtual_machine.respond_to?(:compute_resource_id=)
      virtual_machine
    end
  end
end

# frozen_string_literal: true

# Copyright 2018 Tristan Robert

# This file is part of ForemanFogProxmox.

# ForemanFogProxmox is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

# ForemanFogProxmox is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.

# You should have received a copy of the GNU General Public License
# along with ForemanFogProxmox. If not, see <http://www.gnu.org/licenses/>.

require 'test_plugin_helper'
require 'models/compute_resources/compute_resource_test_helpers'
require 'factories/foreman_fog_proxmox/proxmox_node_mock_factory'
require 'factories/foreman_fog_proxmox/proxmox_server_mock_factory'
require 'factories/foreman_fog_proxmox/proxmox_container_mock_factory'
require 'active_support/core_ext/hash/indifferent_access'
require 'ostruct'

module ForemanFogProxmox
  class ProxmoxVMQueriesTest < ActiveSupport::TestCase
    include ComputeResourceTestHelpers
    include ProxmoxNodeMockFactory
    include ProxmoxServerMockFactory
    include ProxmoxContainerMockFactory
    include ProxmoxVMHelper

    describe 'node availability' do
      before do
        @cr = ForemanFogProxmox::Proxmox.new
        @online = OpenStruct.new(node: 'online-node', status: 'online')
        @offline = OpenStruct.new(node: 'offline-node', status: 'offline')
        @nodes = mock('nodes')
        client = mock('client')
        client.stubs(:nodes).returns(@nodes)
        @cr.stubs(:client).returns(client)
      end

      it 'returns only online nodes' do
        @nodes.stubs(:all).returns([@offline, @online])

        assert_equal [@online], @cr.available_nodes
        assert @cr.online_node?(@online)
        assert_not @cr.online_node?(@offline)
      end

      it 'returns the requested online node' do
        @nodes.expects(:get).with('online-node').returns(@online)

        assert_equal @online, @cr.find_online_node!('online-node')
      end

      it 'raises when the requested node is missing' do
        @nodes.expects(:get).with('missing').returns(nil)

        error = assert_raises(Foreman::Exception) { @cr.find_online_node!('missing') }
        assert_includes error.message, "Proxmox node 'missing' not found"
      end

      it 'raises when the requested node is offline' do
        @nodes.expects(:get).with('offline-node').returns(@offline)

        error = assert_raises(Foreman::Exception) { @cr.find_online_node!('offline-node') }
        assert_includes error.message, "Proxmox node 'offline-node' is not online"
      end

      it 'does not query bridges on an offline node' do
        @cr.stubs(:network_client).returns(stub(nodes: @nodes))
        @nodes.expects(:get).with('offline-node').returns(@offline)
        @offline.expects(:networks).never

        assert_empty @cr.bridges('offline-node')
      end
    end

    describe 'vms' do
      it 'lists servers and containers only from online nodes' do
        cr = ForemanFogProxmox::Proxmox.new
        server = stub('server')
        container = stub('container')
        online = stub(status: 'online', servers: stub(all: [server]), containers: stub(all: [container]))
        offline = stub(status: 'offline')
        offline.expects(:servers).never
        offline.expects(:containers).never
        cr.stubs(:nodes).returns([offline, online])

        assert_equal [server, container], cr.vms.all
      end
    end

    describe 'storages' do
      before do
        @cr = ForemanFogProxmox::Proxmox.new
        @storages_collection = mock('storages_collection')
        @node = mock('node')
        @node.stubs(:status).returns('online')
        @node.stubs(:storages).returns(@storages_collection)
        nodes = mock('nodes')
        nodes.stubs(:get).with('proxmox').returns(@node)
        client = mock('client')
        client.stubs(:nodes).returns(nodes)
        @cr.stubs(:client).returns(client)
      end

      it 'does not query storages on an offline node' do
        @node.stubs(:status).returns('offline')
        @node.expects(:storages).never

        assert_empty @cr.storages('proxmox')
      end

      it 'returns only active and enabled storages' do
        active_storage = OpenStruct.new(storage: 'local', enabled: 1, active: 1)
        @storages_collection.stubs(:list_by_content_type).with('images').returns([active_storage])

        assert_equal [active_storage], @cr.storages('proxmox')
      end

      it 'returns active storages sorted by storage name' do
        storage_zfs = OpenStruct.new(storage: 'local-zfs', enabled: 1, active: 1)
        storage_lvm = OpenStruct.new(storage: 'local-lvm', enabled: 1, active: 1)
        @storages_collection.stubs(:list_by_content_type).with('images').returns([storage_zfs, storage_lvm])

        assert_equal %w[local-lvm local-zfs], @cr.storages('proxmox').map(&:storage)
      end

      it 'returns all active enabled storage types when no content filter is specified' do
        media = OpenStruct.new(storage: 'local', content: 'iso,vztmpl,backup', enabled: 1, active: 1)
        rootfs = OpenStruct.new(storage: 'containers', content: 'rootdir', enabled: 1, active: 1)
        disk = OpenStruct.new(storage: 'disks', content: 'images', enabled: 1, active: 1)
        disabled = OpenStruct.new(storage: 'disabled', content: 'iso', enabled: 0, active: 1)
        inactive = OpenStruct.new(storage: 'inactive', content: 'vztmpl', enabled: 1, active: 0)
        @storages_collection.expects(:all).returns([media, rootfs, disk, disabled, inactive])
        @storages_collection.expects(:list_by_content_type).never

        assert_equal [rootfs, disk, media], @cr.storages('proxmox', nil)
      end

      it 'preserves explicit media content filters' do
        media = OpenStruct.new(storage: 'local', content: 'iso,vztmpl', enabled: 1, active: 1)
        @storages_collection.expects(:list_by_content_type).with('iso').returns([media])
        @storages_collection.expects(:list_by_content_type).with('vztmpl').returns([media])

        assert_equal [media], @cr.storages('proxmox', 'iso')
        assert_equal [media], @cr.storages('proxmox', 'vztmpl')
      end

      it 'filters invalid storages and keeps valid ones' do
        valid = OpenStruct.new(storage: 'good', enabled: 1, active: 1)
        invalid = OpenStruct.new(storage: 'bad', enabled: 0, active: 1)

        @storages_collection.stubs(:list_by_content_type).with('images').returns([valid, invalid])

        assert_equal [valid], @cr.storages('proxmox')
      end

      it 'excludes disabled storages (enabled=0)' do
        disabled_storage = OpenStruct.new(storage: 'disabled-store', enabled: 0, active: 1)
        @storages_collection.stubs(:list_by_content_type).with('images').returns([disabled_storage])

        assert_empty @cr.storages('proxmox')
      end

      it 'excludes inactive storages (active=0)' do
        inactive_storage = OpenStruct.new(storage: 'inactive-store', enabled: 1, active: 0)
        @storages_collection.stubs(:list_by_content_type).with('images').returns([inactive_storage])

        assert_empty @cr.storages('proxmox')
      end

      it 'treats nil enabled as inactive and excludes it' do
        nil_enabled_storage = OpenStruct.new(storage: 'nil-enabled', enabled: nil, active: 1)
        @storages_collection.stubs(:list_by_content_type).with('images').returns([nil_enabled_storage])

        assert_empty @cr.storages('proxmox')
      end

      it 'treats nil active as inactive and excludes it' do
        nil_active_storage = OpenStruct.new(storage: 'nil-active', enabled: 1, active: nil)
        @storages_collection.stubs(:list_by_content_type).with('images').returns([nil_active_storage])

        assert_empty @cr.storages('proxmox')
      end
    end

    describe 'find_vm_by_uuid' do
      before do
        @cr = FactoryBot.build_stubbed(:proxmox_cr)
        @node = stub(node: 'node2', status: 'online')
        @other_node = stub(node: 'node1', status: 'online')
        @other_node.expects(:servers).never
        @other_node.expects(:containers).never
        @nodes = mock('nodes')
        @nodes.stubs(:all).returns([@other_node, @node])
        @nodes.expects(:get).never
        @client = mock('compute client')
        @client.stubs(:nodes).returns(@nodes)
        @cr.stubs(:client).returns(@client)
        @cr.stubs(:pools).returns([])
        @resource = { 'vmid' => 100, 'node' => 'node2', 'type' => 'qemu' }
        @vm = OpenStruct.new(vmid: '100', config: OpenStruct.new(pool: 'old-pool'), compute_resource_id: nil)
      end

      inventory_vmids = [100, '100']
      %w[qemu lxc].each do |vm_type|
        inventory_vmids.each do |inventory_vmid|
          it "finds #{vm_type} with #{inventory_vmid.class} inventory VMID using only its node and collection" do
            @resource['type'] = vm_type
            @resource['vmid'] = inventory_vmid
            @client.expects(:list_cluster_resources).with(type: 'vm').once.returns([@resource])
            @nodes.expects(:all).once.returns([@other_node, @node])
            collection = mock('VM collection')
            collection.expects(:get).with('100').once.returns(@vm)
            @node.expects(vm_collection(vm_type)).once.returns(collection)
            @node.expects(vm_type == 'qemu' ? :containers : :servers).never

            assert_same @vm, @cr.find_vm_by_uuid('1_100')
            assert_equal @cr.id, @vm.compute_resource_id
            assert_nil @vm.config.pool
          end
        end

        it "finds #{vm_type} templates as well as ordinary VMs" do
          @resource['type'] = vm_type
          @resource['template'] = 1
          @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
          collection = mock('VM collection')
          collection.expects(:get).with('100').returns(@vm)
          @node.expects(vm_collection(vm_type)).returns(collection)

          assert_same @vm, @cr.find_vm_by_uuid('1_100')
        end
      end

      it 'selects the exact VMID and ignores unrelated or unsupported resources' do
        resources = [
          @resource.merge('vmid' => 1000),
          @resource.merge('vmid' => 10),
          @resource.merge('vmid' => nil),
          @resource.merge('type' => 'storage'),
          @resource,
        ]
        @client.expects(:list_cluster_resources).with(type: 'vm').returns(resources)
        collection = mock('servers')
        collection.expects(:get).with('100').once.returns(@vm)
        @node.expects(:servers).once.returns(collection)
        @node.expects(:containers).never

        assert_same @vm, @cr.find_vm_by_uuid('1_100')
      end

      it 'returns nil when inventory contains no matching VM' do
        resources = [@resource.merge('vmid' => 101), @resource.merge('type' => 'node')]
        @client.expects(:list_cluster_resources).with(type: 'vm').returns(resources)
        @node.expects(:servers).never
        @node.expects(:containers).never
        @cr.expects(:pool_owner).never

        assert_nil @cr.find_vm_by_uuid('1_100')
      end

      it 'returns nil when cluster inventory is empty' do
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([])
        @node.expects(:servers).never
        @node.expects(:containers).never

        assert_nil @cr.find_vm_by_uuid('1_100')
      end

      [nil, '', 'invalid', '100', '1_'].each do |uuid|
        it "does not request inventory or VM details for invalid UUID #{uuid.inspect}" do
          @client.expects(:list_cluster_resources).never
          @node.expects(:servers).never
          @node.expects(:containers).never

          assert_nil @cr.find_vm_by_uuid(uuid)
        end
      end

      ['unknown-node', nil].each do |node_id|
        it "returns nil without probing other nodes when inventory reports node #{node_id.inspect}" do
          @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource.merge('node' => node_id)])
          @node.expects(:servers).never
          @node.expects(:containers).never

          assert_nil @cr.find_vm_by_uuid('1_100')
        end
      end

      it 'returns nil when no nodes are known' do
        @nodes.stubs(:all).returns([])
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
        @node.expects(:servers).never
        @node.expects(:containers).never

        assert_nil @cr.find_vm_by_uuid('1_100')
      end

      it 'finds a VM on an online node even when another node is offline' do
        @other_node.stubs(:status).returns('offline')
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
        @node.expects(:servers).returns(stub(get: @vm))

        assert_same @vm, @cr.find_vm_by_uuid('1_100')
      end

      ['offline', nil].each do |status|
        it "reports the hosting node without querying it when status is #{status.inspect}" do
          @node.stubs(:status).returns(status)
          @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
          @node.expects(:servers).never
          @node.expects(:containers).never

          error = assert_raises(Foreman::Exception) { @cr.find_vm_by_uuid('1_100') }

          assert_includes error.message, 'Cannot locate VM 100. Some Proxmox nodes are offline: node2'
        end
      end

      it 'reports all offline nodes when the VM is absent from inventory' do
        @node.stubs(:status).returns('offline')
        @other_node.stubs(:status).returns('offline')
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([])
        @node.expects(:servers).never
        @node.expects(:containers).never

        error = assert_raises(Foreman::Exception) { @cr.find_vm_by_uuid('1_100') }

        assert_includes error.message, 'Cannot locate VM 100. Some Proxmox nodes are offline: node1, node2'
      end

      it 'returns nil if the VM disappears between inventory lookup and retrieval' do
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
        collection = mock('servers')
        collection.expects(:get).with('100').raises(Fog::Errors::NotFound)
        @node.expects(:servers).returns(collection)
        @node.expects(:containers).never
        @cr.expects(:pool_owner).never

        assert_nil @cr.find_vm_by_uuid('1_100')
      end

      it 'reports offline nodes if inventory matches but VM retrieval returns nil' do
        @other_node.stubs(:status).returns('offline')
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
        @node.expects(:servers).returns(stub(get: nil))
        @cr.expects(:pool_owner).never

        error = assert_raises(Foreman::Exception) { @cr.find_vm_by_uuid('1_100') }

        assert_includes error.message, 'Cannot locate VM 100. Some Proxmox nodes are offline: node1'
      end

      it 'refreshes inventory on retry and finds the VM after migration' do
        destination = stub(node: 'node3', status: 'online')
        @nodes.expects(:all).twice.returns([@other_node, @node, destination])
        @client.expects(:list_cluster_resources).with(type: 'vm').twice
               .returns([@resource], [@resource.merge('node' => 'node3')])
        old_collection = mock('source servers')
        old_collection.expects(:get).with('100').once.raises(Fog::Errors::NotFound)
        @node.expects(:servers).once.returns(old_collection)
        new_collection = mock('destination servers')
        new_collection.expects(:get).with('100').once.returns(@vm)
        destination.expects(:servers).once.returns(new_collection)

        assert_nil @cr.find_vm_by_uuid('1_100')
        assert_same @vm, @cr.find_vm_by_uuid('1_100')
      end

      it 'preserves inventory errors without attempting direct VM requests' do
        exception = Fog::Errors::Error.new('inventory unavailable')
        @client.expects(:list_cluster_resources).with(type: 'vm').raises(exception)
        @node.expects(:servers).never
        @node.expects(:containers).never

        error = assert_raises(Fog::Errors::Error) { @cr.find_vm_by_uuid('1_100') }

        assert_same exception, error
      end

      it 'logs and preserves VM retrieval errors other than NotFound' do
        exception = Fog::Errors::Error.new('VM retrieval failed')
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
        collection = mock('servers')
        collection.expects(:get).with('100').raises(exception)
        @node.expects(:servers).returns(collection)
        Foreman::Logging.expects(:exception).with('Failed retrieving proxmox server vm by vmid=100', exception)

        error = assert_raises(Fog::Errors::Error) { @cr.find_vm_by_uuid('1_100') }

        assert_same exception, error
      end

      it 'preserves pool ownership and replaces a previous compute resource ID' do
        @client.expects(:list_cluster_resources).with(type: 'vm').returns([@resource])
        @node.expects(:servers).returns(stub(get: @vm))
        pool = stub('pool', poolid: 'production')
        pool.expects(:has_server?).with('100').returns(true)
        @cr.stubs(:pools).returns([pool])
        @vm.compute_resource_id = -1

        assert_same @vm, @cr.find_vm_by_uuid('1_100')
        assert_equal 'production', @vm.config.pool
        assert_equal @cr.id, @vm.compute_resource_id
      end
    end
  end
end

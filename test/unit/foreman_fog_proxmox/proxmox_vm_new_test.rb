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

module ForemanFogProxmox
  class ProxmoxVMNewTest < ActiveSupport::TestCase
    include ComputeResourceTestHelpers
    include ProxmoxNodeMockFactory
    include ProxmoxServerMockFactory
    include ProxmoxContainerMockFactory
    include ProxmoxVMHelper

    describe 'defaults with empty storages or bridges' do
      before do
        @cr = FactoryBot.build_stubbed(:proxmox_cr)
        @cr.stubs(:storages).returns([])
        @cr.stubs(:bridges).returns([])
      end

      it 'does not crash for cloudinit_defaults when storages are empty' do
        defaults = @cr.cloudinit_defaults

        assert_equal '', defaults[:storage]
      end

      it 'does not crash for qemu hard_disk_typed_defaults when storages are empty' do
        defaults = @cr.hard_disk_typed_defaults('qemu')

        assert_equal '', defaults[:storage]
      end

      it 'does not crash for lxc hard_disk_typed_defaults when storages are empty' do
        defaults = @cr.hard_disk_typed_defaults('lxc')

        assert_equal '', defaults[:storage]
      end

      it 'does not crash for interface_defaults when bridges are empty' do
        defaults = @cr.interface_defaults

        assert_equal '', defaults[:compute_attributes][:bridge]
      end

      it 'does not crash for qemu interface_typed_defaults when bridges are empty' do
        defaults = @cr.interface_typed_defaults('qemu')

        assert_equal '', defaults[:compute_attributes][:bridge]
      end

      it 'does not crash for lxc interface_typed_defaults when bridges are empty' do
        defaults = @cr.interface_typed_defaults('lxc')

        assert_equal '', defaults[:compute_attributes][:bridge]
      end
    end

    describe 'VM defaults with a supplied node' do
      %w[qemu lxc].each do |vm_type|
        it "reuses the selected node for #{vm_type} initialization" do
          cr = FactoryBot.build_stubbed(:proxmox_cr)
          node = stub(node: 'pve1', servers: stub(next_id: 100))
          cr.expects(:default_node).never
          cr.expects(:default_node_id).never
          cr.expects(:storages).with('pve1', 'images', node: node).once.returns([stub(identity: 'local')])
          cr.expects(:bridges).with('pve1', node: node).once.returns([stub(identity: 'vmbr0')])

          defaults = cr.vm_typed_instance_defaults(vm_type, node: node)

          assert_equal 'pve1', defaults[:node_id]
          assert_equal 100, defaults[:vmid]
          assert_equal 'local', defaults[:volumes_attributes][0][:storage]
          assert_equal 'local', defaults[:volumes_attributes][1][:storage]
          assert_equal 'vmbr0', defaults[:interfaces_attributes][0][:compute_attributes][:bridge]
        end
      end
    end

    describe 'new_vm' do
      before do
        @cr = FactoryBot.build_stubbed(:proxmox_cr)
      end

      %w[qemu lxc].each do |vm_type|
        it "passes the selected node to #{vm_type} defaults when vmid is missing" do
          attributes = { 'node_id' => 'pve1', 'type' => vm_type }.with_indifferent_access
          defaults = { vmid: 100, node_id: 'pve1', type: vm_type }.with_indifferent_access
          collection = mock('VM collection')
          node = stub
          node.stubs(vm_collection(vm_type)).returns(collection)
          nodes = mock('nodes')
          nodes.expects(:get).with('pve1').once.returns(node)
          @cr.stubs(:client).returns(stub(nodes: nodes))
          @cr.expects(:default_node).never
          @cr.expects(:vm_typed_instance_defaults).with(vm_type, node: node).once.returns(defaults)
          @cr.expects(:parse_typed_vm).with(defaults, vm_type).returns(defaults)
          vm = mock('vm')
          collection.expects(:new).with(defaults.deep_symbolize_keys).returns(vm)

          assert_same vm, @cr.new_typed_vm(attributes, vm_type)
        end

        it "passes the selected node to #{vm_type} defaults when parsed attributes are empty" do
          attributes = { 'vmid' => '100', 'node_id' => 'pve1', 'type' => vm_type }.with_indifferent_access
          defaults = { vmid: 100, node_id: 'pve1', type: vm_type }.with_indifferent_access
          collection = mock('VM collection')
          node = stub(servers: stub(id_valid?: true))
          node.stubs(vm_collection(vm_type)).returns(collection)
          collection.stubs(:id_valid?).with(100).returns(true) if vm_type == 'qemu'
          nodes = mock('nodes')
          nodes.expects(:get).with('pve1').once.returns(node)
          @cr.stubs(:client).returns(stub(nodes: nodes))
          @cr.expects(:default_node).never
          @cr.expects(:parse_typed_vm).with(attributes, vm_type).returns({})
          @cr.expects(:vm_typed_instance_defaults).with(vm_type, node: node).once.returns(defaults)
          vm = mock('vm')
          collection.expects(:new).with(defaults).returns(vm)

          assert_same vm, @cr.new_typed_vm(attributes, vm_type)
        end
      end

      it 'new server with attr empty' do
        attr = {}
        vm = mock('vm')
        config = mock('config')
        config.stubs(:inspect).returns('config')
        vm.stubs(:config).returns(config)
        @cr.stubs(:new_typed_vm).with(attr, 'qemu').returns(vm)
        assert_equal vm, @cr.new_vm(attr)
      end

      it 'new server with attr not empty' do
        attr = { 'type' => 'qemu' }
        vm = mock('vm')
        config = mock('config')
        config.stubs(:inspect).returns('config')
        vm.stubs(:config).returns(config)
        @cr.stubs(:new_typed_vm).with(attr, 'qemu').returns(vm)
        assert_equal vm, @cr.new_vm(attr)
      end

      it 'new container with attr not empty' do
        attr = { 'type' => 'lxc' }
        vm = mock('vm')
        config = mock('config')
        config.stubs(:inspect).returns('config')
        vm.stubs(:config).returns(config)
        @cr.stubs(:new_typed_vm).with(attr, 'lxc').returns(vm)
        assert_equal vm, @cr.new_vm(attr)
      end

      it 'processes secure boot firmware attributes before building profile VM' do
        attr = {
          'vmid' => '100',
          'node_id' => 'proxmox',
          'type' => 'qemu',
          'config_attributes' => {
            'bios' => 'uefi_secure_boot',
          },
          'volumes_attributes' => {
            '0' => { 'storage' => 'local-lvm' },
          },
        }.with_indifferent_access
        servers = mock('servers')
        vm = mock('vm')
        mock_node_servers(@cr, servers)
        servers.stubs(:id_valid?).with(100).returns(true)
        @cr.expects(:parse_typed_vm).with do |options, type|
          assert_equal 'qemu', type
          assert_equal 'ovmf', options['config_attributes']['bios']
          assert_equal 'local-lvm:0', options['efidisk_attributes']['volid']
        end.returns('bios' => 'ovmf', 'efidisk0' => 'local-lvm:0,efitype=4m,pre-enrolled-keys=1')
        servers.expects(:new).with({
          bios: 'ovmf',
          efidisk0: 'local-lvm:0,efitype=4m,pre-enrolled-keys=1',
          is_secure_boot: '1',
        }).returns(vm)

        assert_equal vm, @cr.new_typed_vm(attr, 'qemu')
      end

      it 'preserves image id when rebuilding a profile VM' do
        attr = {
          'vmid' => '100',
          'node_id' => 'proxmox',
          'type' => 'qemu',
          'image_id' => 'template-9000',
        }.with_indifferent_access
        servers = mock('servers')
        vm = mock('vm')
        mock_node_servers(@cr, servers)
        servers.stubs(:id_valid?).with(100).returns(true)
        @cr.stubs(:parse_typed_vm).returns(type: 'qemu')
        servers.expects(:new).with({
          type: 'qemu',
          image_id: 'template-9000',
        }).returns(vm)

        assert_equal vm, @cr.new_typed_vm(attr, 'qemu')
      end

      it 'preserves ISO upload storage when rebuilding a profile VM' do
        attr = {
          'vmid' => '100',
          'node_id' => 'proxmox',
          'type' => 'qemu',
          'iso_upload_storage' => 'shared-iso',
        }.with_indifferent_access
        servers = mock('servers')
        vm = mock('vm')
        mock_node_servers(@cr, servers)
        servers.stubs(:id_valid?).with(100).returns(true)
        @cr.stubs(:parse_typed_vm).returns(type: 'qemu')
        servers.expects(:new).with({
          type: 'qemu',
          iso_upload_storage: 'shared-iso',
        }).returns(vm)

        assert_equal vm, @cr.new_typed_vm(attr, 'qemu')
      end

      it 'preserves full clone when rebuilding a profile VM' do
        attr = {
          'vmid' => '100',
          'node_id' => 'proxmox',
          'type' => 'qemu',
          'full_clone' => '1',
        }.with_indifferent_access
        servers = mock('servers')
        vm = mock('vm')
        mock_node_servers(@cr, servers)
        servers.stubs(:id_valid?).with(100).returns(true)
        @cr.stubs(:parse_typed_vm).returns(type: 'qemu')
        servers.expects(:new).with({
          type: 'qemu',
          full_clone: '1',
        }).returns(vm)

        assert_equal vm, @cr.new_typed_vm(attr, 'qemu')
      end
    end

    describe 'assign_available_vmid' do
      before do
        @cr = FactoryBot.build_stubbed(:proxmox_cr)
      end

      it 'uses next vmid when requested vmid is already occupied' do
        attr = { 'vmid' => '100', 'node_id' => 'proxmox' }.with_indifferent_access
        servers = mock('servers')
        node = mock('node')
        node.stubs(:servers).returns(servers)
        servers.expects(:id_valid?).with(100).returns(false)
        servers.expects(:next_id).returns('101')
        @cr.logger.expects(:warn).never

        @cr.assign_available_vmid(attr, node)

        assert_equal '101', attr['vmid']
      end

      it 'keeps requested vmid when it is available' do
        attr = { 'vmid' => '100', 'node_id' => 'proxmox' }.with_indifferent_access
        servers = mock('servers')
        node = mock('node')
        node.stubs(:servers).returns(servers)
        servers.expects(:id_valid?).with(100).returns(true)
        servers.expects(:next_id).never

        @cr.assign_available_vmid(attr, node)

        assert_equal 100, attr['vmid']
      end

      it 'does not assign vmid when requested vmid is blank' do
        attr = { 'vmid' => '', 'node_id' => 'proxmox' }.with_indifferent_access
        servers = mock('servers')
        node = mock('node')
        node.stubs(:servers).returns(servers)
        servers.expects(:id_valid?).never
        servers.expects(:next_id).never

        @cr.assign_available_vmid(attr, node)

        assert_equal '', attr['vmid']
      end
    end
  end
end

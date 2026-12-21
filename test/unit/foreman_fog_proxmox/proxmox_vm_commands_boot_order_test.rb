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
require 'active_support/core_ext/hash/indifferent_access'

module ForemanFogProxmox
  class ProxmoxVMCommandsBootOrderTest < ActiveSupport::TestCase
    include ComputeResourceTestHelpers
    include ProxmoxNodeMockFactory
    include ProxmoxServerMockFactory

    describe 'create_vm' do
      it 'keeps a configured boot order for a network-provisioned server' do
        args = { vmid: '100', type: 'qemu', node_id: 'proxmox', start: '0', config_attributes: { boot: 'order=net0;scsi0;scsi1' } }
        servers = mock('servers')
        servers.stubs(:id_valid?).returns(true)
        vm = mock('vm')
        servers.expects(:create).with(args).returns(vm)
        cr = mock_node_servers(ForemanFogProxmox::Proxmox.new, servers)
        cr.stubs(:parse_typed_vm).with(args, 'qemu').returns(args)
        cr.expects(:update_boot_order).never
        vm.expects(:update).never

        cr.create_vm(args)
      end
    end

    describe 'boot_order_configured?' do
      let(:cr) { ForemanFogProxmox::Proxmox.new }

      it 'is true for a boot order with symbol keys' do
        assert cr.boot_order_configured?(config_attributes: { boot: 'order=net0;scsi0;scsi1' })
      end

      it 'is true for a boot order with string keys' do
        assert cr.boot_order_configured?('config_attributes' => { 'boot' => 'order=net0;scsi0;scsi1' })
      end

      it 'is true for a boot order in an indifferent access hash' do
        args = ActiveSupport::HashWithIndifferentAccess.new('config_attributes' => { 'boot' => 'order=scsi0' })

        assert cr.boot_order_configured?(args)
      end

      it 'is false when no boot order is configured' do
        assert_not cr.boot_order_configured?(config_attributes: { boot: '' })
        assert_not cr.boot_order_configured?(config_attributes: { cores: '2' })
        assert_not cr.boot_order_configured?({})
      end
    end
  end
end

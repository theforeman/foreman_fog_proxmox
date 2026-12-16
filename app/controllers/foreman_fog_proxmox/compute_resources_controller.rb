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

module ForemanFogProxmox
  class ComputeResourcesController < ::ApplicationController
    # GET foreman_fog_proxmox/isos/:compute_resource_id/:node_id/:storage
    def isos_by_id_and_node_and_storage
      volumes = load_compute_resource(params[:compute_resource_id]).images_by_storage(params[:node_id],
        params[:storage], 'iso')
      respond_to do |format|
        format.json { render :json => volumes }
      end
    end

    # GET foreman_fog_proxmox/ostemplates/:compute_resource_id/:node_id/:storage
    def ostemplates_by_id_and_node_and_storage
      volumes = load_compute_resource(params[:compute_resource_id]).images_by_storage(params[:node_id],
        params[:storage], 'vztmpl')
      respond_to do |format|
        format.json { render :json => volumes }
      end
    end

    # GET foreman_fog_proxmox/isos/:compute_resource_id/:node_id
    def isos_by_id_and_node
      volumes = load_compute_resource(params[:compute_resource_id]).images_by_storage(params[:node_id],
        params[:storage], 'iso')
      respond_to do |format|
        format.json { render :json => volumes }
      end
    end

    # GET foreman_fog_proxmox/ostemplates/:compute_resource_id/:node_id
    def ostemplates_by_id_and_node
      storages = load_compute_resource(params[:compute_resource_id]).storages(params[:node_id], 'vztmpl')
      respond_to do |format|
        format.json { render :json => storages }
      end
    end

    # GET foreman_fog_proxmox/storages/:compute_resource_id/:node_id
    def storages_by_id_and_node
      storages = load_compute_resource(params[:compute_resource_id]).storages(params[:node_id])
      respond_to do |format|
        format.json { render :json => storages }
      end
    end

    # GET foreman_fog_proxmox/isostorages/:compute_resource_id/:node_id
    def iso_storages_by_id_and_node
      storages = load_compute_resource(params[:compute_resource_id]).storages(params[:node_id], 'iso')
      respond_to do |format|
        format.json { render :json => storages }
      end
    end

    # GET foreman_fog_proxmox/bridges/:compute_resource_id/:node_id
    def bridges_by_id_and_node
      bridges = load_compute_resource(params[:compute_resource_id]).bridges(params[:node_id])
      respond_to do |format|
        format.json { render :json => bridges }
      end
    end

    # GET foreman_fog_proxmox/volumes/:compute_resource_id/:node_id/:storage
    def volumes_by_node_and_storage
      cr = ComputeResource.find(params[:compute_resource_id])
      node_id = params[:node_id]
      storage = params[:storage]

      vols = cr.storages(node_id, nil).find { |s| s.storage == storage }&.volumes || []

      render json: Array(vols).map { |v|
        h = v.respond_to?(:as_json) ? v.as_json : v
        { volid: (h[:volid] || h['volid']), content: (h[:content] || h['content']) }
      }
    end

    # GET foreman_fog_proxmox/metadata/:compute_resource_id
    def metadata
      cr = ComputeResource.find(params[:compute_resource_id])
      node_metadata = extract_node_metadata(cr)
      failed_metadata_sections = node_metadata[:failed_metadata_sections]

      render json: node_metadata.merge(
        pools: extract_pools(cr, failed_metadata_sections),
        images: extract_images(cr, failed_metadata_sections),
        failed_metadata_sections: failed_metadata_sections
      )
    end

    private

    def extract_node_metadata(compute_resource)
      metadata = { nodes: [], storages: [], bridges: [], skipped_nodes: [], failed_metadata_sections: [] }

      Array(compute_resource.nodes).each do |node|
        node_id = node.node
        storages = begin
          extract_storages(compute_resource, [node])
        rescue StandardError => e
          Foreman::Logging.exception("Failed to load Proxmox storages for node #{node_id}", e)
          metadata[:failed_metadata_sections] << "storages:#{node_id}"
          nil
        end

        bridges = begin
          extract_bridges(compute_resource, [node])
        rescue StandardError => e
          Foreman::Logging.exception("Failed to load Proxmox bridges for node #{node_id}", e)
          metadata[:failed_metadata_sections] << "bridges:#{node_id}"
          nil
        end

        if storages.nil? && bridges.nil?
          metadata[:skipped_nodes] << node_id
          next
        end

        metadata[:nodes].concat(extract_nodes([node]))
        metadata[:storages].concat(storages || [])
        metadata[:bridges].concat(bridges || [])
      end

      metadata
    end

    def extract_nodes(nodes)
      nodes.map { |n| { node: n.node, status: n.status } }
    end

    def extract_pools(compute_resource, failed_metadata_sections)
      Array(compute_resource.pools).map do |p|
        poolid = p.respond_to?(:poolid) ? p.poolid : (p[:poolid] || p['poolid'])
        { poolid: poolid }
      end
    rescue StandardError => e
      Foreman::Logging.exception("Failed to load Proxmox pools for compute resource #{compute_resource.id}", e)
      failed_metadata_sections << 'pools'
      []
    end

    def extract_storages(compute_resource, nodes)
      nodes.flat_map do |node|
        node_id = node.node
        Array(compute_resource.storages(nil, nil, node: node)).map do |storage|
          h = storage.respond_to?(:as_json) ? storage.as_json : storage
          {
            storage: (h[:storage] || h['storage']),
            node_id: node_id,
            content: (h[:content] || h['content']),
            avail: (h[:avail] || h['avail']),
            used: (h[:used] || h['used']),
            total: (h[:total] || h['total']),
            shared: (h[:shared] || h['shared']),
          }
        end
      end
    end

    def extract_bridges(compute_resource, nodes)
      nodes.flat_map do |node|
        node_id = node.node
        Array(compute_resource.bridges(node: node)).map do |bridge|
          h = bridge.respond_to?(:as_json) ? bridge.as_json : bridge
          {
            node_id: node_id,
            iface: (h[:iface] || h['iface']),
          }
        end
      end
    end

    def extract_images(compute_resource, failed_metadata_sections)
      images = compute_resource.images
      images = images.order(:name) if images.respond_to?(:order)

      Array(images).map do |image|
        data = image.respond_to?(:as_json) ? image.as_json : image
        uuid = image_value(image, data, :uuid, :id)

        {
          uuid: uuid,
          name: image_value(image, data, :name),
          disks: image_disks(compute_resource, uuid),
        }
      end
    rescue StandardError => e
      Foreman::Logging.exception("Failed to load Proxmox images for compute resource #{compute_resource.id}", e)
      failed_metadata_sections << 'images'
      []
    end

    def image_disks(compute_resource, uuid)
      return nil unless uuid && compute_resource.respond_to?(:find_vm_by_uuid)

      compute_resource.find_vm_by_uuid(uuid)&.disks
    rescue ActiveRecord::RecordNotFound, StandardError
      nil
    end

    def image_value(image, data, *keys)
      keys.each do |key|
        value = [image.try(key), data.try(:[], key), data.try(:[], key.to_s)].find(&:present?)
        return value if value.present?
      end

      nil
    end

    def load_compute_resource(compute_resource_id)
      ComputeResource.find(compute_resource_id)
    end
  end
end

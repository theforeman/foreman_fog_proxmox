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

require 'foreman_fog_proxmox/semver'

module ForemanFogProxmox
  module ProxmoxVersion
    def version_suitable?
      logger.debug("Proxmox compute resource version is #{version}")
      unless ForemanFogProxmox::Semver.semver?(version)
        raise ::Foreman::Exception,
          format(_('Proxmox version %<version>s is not semver suitable'),
            version: version)
      end

      ForemanFogProxmox::Semver.to_semver(version) >= ForemanFogProxmox::Semver.to_semver('5.3.0')
    end

    def authentication_error
      return @authentication_error if defined?(@authentication_error)

      @authentication_error = begin
        identity_client&.read_version
        nil
      rescue Excon::Errors::Unauthorized => e
        token_expired?(e) ? 'User token expired' : unauthorized_message
      rescue ::Foreman::Exception => e
        e.message if e.message == 'User token expired' || e.message.start_with?('Authentication Failure')
      rescue StandardError
        nil
      end
    end

    def version
      v = identity_client.read_version if identity_client
      v ? v['version'] : 'Unknown'
    rescue ::Foreman::Exception, Excon::Errors::Unauthorized => e
      logger.warn("failed to fetch Proxmox version: #{e.message}")
      'Unknown'
    rescue StandardError => e
      logger.warn("failed to get identity client version: #{e}")
      raise e
    end
  end
end

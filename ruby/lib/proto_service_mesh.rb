# frozen_string_literal: true

require "service_mesh"

require_relative "proto_service_mesh/version"
require_relative "proto_service_mesh/errors"
require_relative "proto_service_mesh/wire"
require_relative "proto_service_mesh/metadata"
require_relative "proto_service_mesh/mesh_error"
require_relative "proto_service_mesh/transport_router"
require_relative "proto_service_mesh/registry"
require_relative "proto_service_mesh/rpc"
require_relative "proto_service_mesh/rpc_service"
require_relative "proto_service_mesh/rpc_client"
require_relative "proto_service_mesh/rpc_runtime"

# Ruby library for the Proto Service Mesh API. Generated code declares rpcs on
# RPCService and RPCClient subclasses; the application configures the process
# TransportRouter, registers its services, and starts an RPCRuntime.
module ProtoServiceMesh
  class << self
    # The process TransportRouter.
    def transport_router
      @transport_router ||= TransportRouter.new
    end

    # The process Registry.
    def registry
      @registry ||= Registry.new
    end

    # Shortcut for transport_router.add.
    def add_transport(name, client)
      transport_router.add(name, client)
    end

    # Shortcut for registry.register.
    def register(service, consumer_groups: {}, transport_options: {})
      registry.register(service, consumer_groups: consumer_groups, transport_options: transport_options)
    end
  end
end

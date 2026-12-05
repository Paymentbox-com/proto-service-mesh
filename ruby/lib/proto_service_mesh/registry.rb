# frozen_string_literal: true

module ProtoServiceMesh
  # Collects every Endpoint and Subscriber the process serves. The process
  # registry is ProtoServiceMesh.registry.
  class Registry
    # Keys a transport option override cannot set: the router reads
    # "transport" from the target, and consumer_groups sets the consumer
    # group.
    RESERVED_TRANSPORT_OPTION_KEYS = %w[transport consumer_group].freeze
    private_constant :RESERVED_TRANSPORT_OPTION_KEYS

    def initialize
      @endpoints = []
      @subscribers = []
    end

    # Adds the endpoints and subscribers of +service+, an RPCService
    # instance.
    #
    # +consumer_groups+ maps a target of the service to the consumer group of
    # its endpoint or subscriber, replacing the one the generated code
    # carries. "" removes it, so the runtime's deployment group applies, and
    # ServiceMesh::CONSUMER_GROUP_NONE means no group.
    #
    # +transport_options+ maps a target of the service to a hash of transport
    # options, which are written into the metadata of its endpoint or
    # subscriber. The transport reads that metadata before the target's. A
    # value is used as written, so "" sets the key to "".
    #
    # Raises ArgumentError, and registers nothing, when a target is not one of
    # the service's, or a transport option's key is "transport" or
    # "consumer_group". Every endpoint and subscriber is kept, so two
    # registrations of one target hand the transport two of them.
    def register(service, consumer_groups: {}, transport_options: {})
      endpoints = service.endpoints
      subscribers = service.subscribers
      overrides = consumer_groups.map do |target, group|
        ["consumer_groups", target, ->(served) { served.with(consumer_group: group.to_s.empty? ? nil : group) }]
      end
      transport_options.each do |target, options|
        options = options.to_h { |key, value| [key.to_s, value.to_s] }
        reserved = options.keys & RESERVED_TRANSPORT_OPTION_KEYS
        raise ArgumentError, "transport_options does not take the key #{reserved.first.inspect}" unless reserved.empty?

        overrides << ["transport_options", target, ->(served) { served.with(metadata: served.metadata.merge(options)) }]
      end
      overrides.each do |option, target, change|
        found = false
        apply = lambda do |served|
          next served unless served.target.same_channel?(target)

          found = true
          change.call(served)
        end
        endpoints = endpoints.map(&apply)
        subscribers = subscribers.map(&apply)
        raise ArgumentError, "#{option} names target #{target.segments.inspect}, which is not an rpc method of #{service.class}" unless found
      end
      @endpoints.concat(endpoints)
      @subscribers.concat(subscribers)
      nil
    end

    # Every registered Endpoint.
    attr_reader :endpoints

    # Every registered Subscriber.
    attr_reader :subscribers
  end
end

# frozen_string_literal: true

RSpec.describe ProtoServiceMesh::RPCService do
  def inbound(target, payload, metadata = {"Mesh-Content-Type" => "application/x-protobuf"})
    ServiceMesh::Message.new(target: target, metadata: metadata, payload: payload)
  end

  def status_of(reply)
    Google::Rpc::Status.decode(reply.payload)
  end

  describe "endpoints and subscribers" do
    it "serves nothing on the generated class itself" do
      service = Shop::OrderService.new

      expect(service.endpoints).to eq([])
      expect(service.subscribers).to eq([])
    end

    it "serves only the route a subclass defines" do
      service = Class.new(Shop::OrderService) do
        def place(request) = request
      end.new

      expect(service.endpoints.map(&:target)).to eq([Shop::OrderTargets::PLACE])
      expect(service.subscribers).to eq([])
    end

    it "serves only the topic a subclass defines" do
      service = Class.new(Shop::OrderService) do
        def placed(request)
        end
      end.new

      expect(service.endpoints).to eq([])
      expect(service.subscribers.map(&:target)).to eq([Shop::OrderTargets::PLACED])
    end

    it "sets the rpc's consumer group as the field, and nil when it has none, with empty metadata" do
      service = Class.new(Shop::OrderService) do
        def place(request) = request

        def placed(request)
        end
      end.new

      expect(service.subscribers.first.consumer_group).to eq("audit")
      expect(service.endpoints.first.consumer_group).to be_nil
      expect(service.subscribers.first.metadata).to eq({})
      expect(service.endpoints.first.metadata).to eq({})
    end
  end

  describe "an endpoint handler" do
    it "decodes the request with the inbound metadata on it and encodes the response with Mesh-Content-Type" do
      seen = nil
      service = Class.new(Shop::OrderService) do
        define_method(:place) do |request|
          seen = [request, request.mesh_metadata]
          Shop::Order.new(id: request.id.upcase, item: "found")
        end
      end.new
      metadata = {"Mesh-Content-Type" => "application/x-protobuf", "Request-Id" => "r1"}

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new(id: "o-1").to_proto, metadata))

      expect(seen).to eq([Shop::Order.new(id: "o-1"), metadata])
      expect(reply.target).to eq(Shop::OrderTargets::PLACE)
      expect(reply.metadata).to eq({"Mesh-Content-Type" => "application/x-protobuf"})
      expect(Shop::Order.decode(reply.payload)).to eq(Shop::Order.new(id: "O-1", item: "found"))
    end

    it "replies with the metadata set on the response" do
      service = Class.new(Shop::OrderService) do
        def place(request)
          order = Shop::Order.new(id: request.id)
          order.mesh_metadata = {"Request-Id" => "r1", "Region" => "west"}
          order
        end
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new(id: "o-1").to_proto))

      expect(reply.metadata).to eq({"Request-Id" => "r1", "Region" => "west", "Mesh-Content-Type" => "application/x-protobuf"})
      expect(Shop::Order.decode(reply.payload)).to eq(Shop::Order.new(id: "o-1"))
    end

    it "replies with the metadata of a frozen response" do
      order = Shop::Order.new(id: "o-1")
      order.mesh_metadata = {"Request-Id" => "r1"}
      order.freeze
      service = Class.new(Shop::OrderService) do
        define_method(:place) { |_request| order }
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Request-Id" => "r1", "Mesh-Content-Type" => "application/x-protobuf"})
      expect(Shop::Order.decode(reply.payload)).to eq(Shop::Order.new(id: "o-1"))
    end

    it "replaces the wire keys set on a successful response" do
      service = Class.new(Shop::OrderService) do
        def place(request)
          request.mesh_metadata = {"Mesh-Content-Type" => "text/plain", "Mesh-Status" => "5", "Content-Type" => "text/plain", "Grpc-Status" => "5"}
          request
        end
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Mesh-Content-Type" => "application/x-protobuf"})
    end

    it "drops Transport-Option- keys set on a response" do
      service = Class.new(Shop::OrderService) do
        def place(request)
          request.mesh_metadata = {"Request-Id" => "r1", "Transport-Option-request_timeout" => "2000"}
          request
        end
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Request-Id" => "r1", "Mesh-Content-Type" => "application/x-protobuf"})
    end

    it "replies with the encoded Status and Mesh-Status when the handler raises a MeshError" do
      info = Google::Rpc::ErrorInfo.new(reason: "ORDER_CANCELLED", domain: "shop")
      service = Class.new(Shop::OrderService) do
        define_method(:place) { |_request| raise ProtoServiceMesh::MeshError.new(:NOT_FOUND, "no such order", info) }
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Mesh-Content-Type" => "application/x-protobuf", "Mesh-Status" => "5"})
      status = status_of(reply)
      expect(status.code).to eq(5)
      expect(status.message).to eq("no such order")
      expect(status.details.map { |d| d.unpack(Google::Rpc::ErrorInfo) }).to eq([info])
    end

    it "replies to a MeshError with the error's metadata" do
      service = Class.new(Shop::OrderService) do
        def place(_request)
          raise ProtoServiceMesh::NotFoundError.new("no such order", mesh_metadata: {"Retry-After" => "30"})
        end
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Retry-After" => "30", "Mesh-Content-Type" => "application/x-protobuf", "Mesh-Status" => "5"})
    end

    it "replaces the wire keys set on a MeshError" do
      service = Class.new(Shop::OrderService) do
        def place(_request)
          raise ProtoServiceMesh::NotFoundError.new("no such order", mesh_metadata: {"Mesh-Content-Type" => "text/plain", "Mesh-Status" => "0", "Content-Type" => "text/plain", "Grpc-Status" => "0"})
        end
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Mesh-Content-Type" => "application/x-protobuf", "Mesh-Status" => "5"})
    end

    it "drops Transport-Option- keys set on a MeshError" do
      service = Class.new(Shop::OrderService) do
        def place(_request)
          raise ProtoServiceMesh::NotFoundError.new("no such order", mesh_metadata: {"Retry-After" => "30", "Transport-Option-request_timeout" => "2000"})
        end
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Retry-After" => "30", "Mesh-Content-Type" => "application/x-protobuf", "Mesh-Status" => "5"})
    end

    it "reports any other exception as UNKNOWN with its message" do
      service = Class.new(Shop::OrderService) do
        def place(_request) = raise("store is down")
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Mesh-Content-Type" => "application/x-protobuf", "Mesh-Status" => "2"})
      expect(status_of(reply)).to eq(Google::Rpc::Status.new(code: 2, message: "store is down"))
    end

    it "reports a response of the wrong class as UNKNOWN" do
      service = Class.new(Shop::OrderService) do
        def place(_request) = Google::Rpc::Status.new
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(reply.metadata["Mesh-Status"]).to eq("2")
      expect(status_of(reply).message).to eq("place returned Google::Rpc::Status, expected Shop::Order")
    end

    it "reports a ParseError the handler itself raises as UNKNOWN" do
      service = Class.new(Shop::OrderService) do
        def place(_request) = Shop::Order.decode("\x80".b)
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, Shop::Order.new.to_proto))

      expect(status_of(reply).code).to eq(2)
    end

    it "reports a request that does not decode as INTERNAL without calling the handler" do
      called = false
      service = Class.new(Shop::OrderService) do
        define_method(:place) { |request| called = true and request }
      end.new

      reply = service.endpoints.first.handler.call(inbound(Shop::OrderTargets::PLACE, "\x80".b))

      expect(called).to be(false)
      expect(reply.metadata["Mesh-Status"]).to eq("13")
      expect(status_of(reply).code).to eq(13)
      expect(status_of(reply).message).to start_with("request does not decode as shop.Order: ")
    end
  end

  describe "an endpoint handler serving a request from an older version" do
    def older(payload)
      inbound(Shop::OrderTargets::PLACE, payload, {"Content-Type" => "application/x-protobuf"})
    end

    it "replies with Content-Type beside Mesh-Content-Type" do
      service = Class.new(Shop::OrderService) do
        def place(request) = request
      end.new

      reply = service.endpoints.first.handler.call(older(Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({"Mesh-Content-Type" => "application/x-protobuf", "Content-Type" => "application/x-protobuf"})
    end

    it "replies to a MeshError with Grpc-Status beside Mesh-Status" do
      service = Class.new(Shop::OrderService) do
        def place(_request) = raise(ProtoServiceMesh::NotFoundError, "no such order")
      end.new

      reply = service.endpoints.first.handler.call(older(Shop::Order.new.to_proto))

      expect(reply.metadata).to eq({
        "Mesh-Content-Type" => "application/x-protobuf", "Content-Type" => "application/x-protobuf",
        "Mesh-Status" => "5", "Grpc-Status" => "5"
      })
    end

    it "warns once for the target" do
      service = Class.new(Shop::OrderService) do
        def place(request) = request
      end.new

      expect { 2.times { service.endpoints.first.handler.call(older(Shop::Order.new.to_proto)) } }
        .to output("proto_service_mesh: a message on [\"shop\", \"OrderService\", \"Place\"] carries the deprecated metadata key Content-Type in place of Mesh-Content-Type; the sender runs an older version\n").to_stderr
    end
  end

  describe "a subscriber handler" do
    it "warns once for the target on messages from an older version" do
      service = Class.new(Shop::OrderService) do
        def placed(_request) = nil
      end.new
      older = inbound(Shop::OrderTargets::PLACED, Shop::Order.new.to_proto, {"Content-Type" => "application/x-protobuf"})

      expect { 2.times { service.subscribers.first.handler.call(older) } }
        .to output("proto_service_mesh: a message on [\"shop\", \"OrderService\", \"Placed\"] carries the deprecated metadata key Content-Type in place of Mesh-Content-Type; the sender runs an older version\n").to_stderr
    end

    it "decodes the request with the inbound metadata on it and returns nil" do
      seen = nil
      service = Class.new(Shop::OrderService) do
        define_method(:placed) { |request| seen = [request, request.mesh_metadata] }
      end.new
      metadata = {"Mesh-Content-Type" => "application/x-protobuf", "Event-Id" => "e1"}

      result = service.subscribers.first.handler.call(inbound(Shop::OrderTargets::PLACED, Shop::Order.new(id: "o-1").to_proto, metadata))

      expect(result).to be_nil
      expect(seen).to eq([Shop::Order.new(id: "o-1"), metadata])
    end

    it "lets an exception from the handler propagate unchanged" do
      service = Class.new(Shop::OrderService) do
        def placed(_request) = raise(IOError, "audit log closed")
      end.new

      expect { service.subscribers.first.handler.call(inbound(Shop::OrderTargets::PLACED, Shop::Order.new.to_proto)) }
        .to raise_error(IOError, "audit log closed")
    end

    it "raises a decode error naming the message type without calling the handler" do
      called = false
      service = Class.new(Shop::OrderService) do
        define_method(:placed) { |_request| called = true }
      end.new

      expect { service.subscribers.first.handler.call(inbound(Shop::OrderTargets::PLACED, "\x80".b)) }
        .to raise_error(Google::Protobuf::ParseError, /\Arequest does not decode as shop\.Order: /)
      expect(called).to be(false)
    end
  end
end

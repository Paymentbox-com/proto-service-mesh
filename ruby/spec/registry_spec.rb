# frozen_string_literal: true

RSpec.describe ProtoServiceMesh::Registry do
  let(:registry) { ProtoServiceMesh.registry }

  let(:billing_target) do
    ServiceMesh::Target.new(segments: %w[billing InvoiceService Create], kind: :route, metadata: {"transport" => "http"})
  end

  let(:billing_service) do
    target = billing_target
    Class.new(ProtoServiceMesh::RPCService) do
      rpc :create, target: target, input: Shop::Order, output: Shop::Order, kind: :route
      def create(request) = request
    end
  end

  let(:orders) do
    Class.new(Shop::OrderService) do
      def place(request) = request

      def placed(request)
      end
    end
  end

  it "hands back every endpoint and subscriber registered" do
    ProtoServiceMesh.register(orders.new)
    ProtoServiceMesh.register(billing_service.new)

    expect(registry.endpoints.map(&:target)).to eq([Shop::OrderTargets::PLACE, billing_target])
    expect(registry.subscribers.map(&:target)).to eq([Shop::OrderTargets::PLACED])
  end

  it "keeps the consumer group the generated code carries" do
    ProtoServiceMesh.register(orders.new)

    expect(registry.subscribers.first.consumer_group).to eq("audit")
    expect(registry.endpoints.first.consumer_group).to be_nil
  end

  it "replaces a subscriber's consumer group with the one given" do
    ProtoServiceMesh.register(orders.new, consumer_groups: {Shop::OrderTargets::PLACED => "billing-ledger"})

    expect(registry.subscribers.first.consumer_group).to eq("billing-ledger")
  end

  it "sets an endpoint's consumer group" do
    ProtoServiceMesh.register(orders.new, consumer_groups: {Shop::OrderTargets::PLACE => "orders"})

    expect(registry.endpoints.first.consumer_group).to eq("orders")
  end

  it "removes the generated consumer group for an empty one" do
    ProtoServiceMesh.register(orders.new, consumer_groups: {Shop::OrderTargets::PLACED => ""})

    expect(registry.subscribers.first.consumer_group).to be_nil
  end

  it "raises ArgumentError naming a target that is not the service's, and registers nothing" do
    expect { ProtoServiceMesh.register(orders.new, consumer_groups: {billing_target => "x"}) }
      .to raise_error(ArgumentError, /consumer_groups names target \["billing", "InvoiceService", "Create"\]/)
    expect(registry.endpoints).to eq([])
    expect(registry.subscribers).to eq([])
  end

  it "sets a transport option in a subscriber's metadata" do
    ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACED => {"ack_wait" => "300000"}})

    expect(registry.subscribers.first.metadata).to eq({"ack_wait" => "300000"})
  end

  it "sets a transport option in an endpoint's metadata" do
    ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACE => {"concurrency" => "4"}})

    expect(registry.endpoints.first.metadata).to eq({"concurrency" => "4"})
  end

  it "sets a transport option given as an empty string to the empty string" do
    ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACED => {"ack_wait" => ""}})

    expect(registry.subscribers.first.metadata).to eq({"ack_wait" => ""})
  end

  it "writes a transport option given with a symbol key under its string" do
    ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACED => {ack_wait: "300000"}})

    expect(registry.subscribers.first.metadata).to eq({"ack_wait" => "300000"})
  end

  it "writes a transport option given with an integer value as its string" do
    ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACED => {"ack_wait" => 300000}})

    expect(registry.subscribers.first.metadata).to eq({"ack_wait" => "300000"})
  end

  it "raises ArgumentError for the transport option key transport, and registers nothing" do
    expect { ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACED => {"transport" => "nats"}}) }
      .to raise_error(ArgumentError, /"transport"/)
    expect(registry.endpoints).to eq([])
    expect(registry.subscribers).to eq([])
  end

  it "raises ArgumentError for the transport option key consumer_group, and registers nothing" do
    expect { ProtoServiceMesh.register(orders.new, transport_options: {Shop::OrderTargets::PLACED => {"consumer_group" => "audit"}}) }
      .to raise_error(ArgumentError, /"consumer_group"/)
    expect(registry.endpoints).to eq([])
    expect(registry.subscribers).to eq([])
  end

  it "raises ArgumentError naming transport_options and a target that is not the service's, and registers nothing" do
    expect { ProtoServiceMesh.register(orders.new, transport_options: {billing_target => {"ack_wait" => "1000"}}) }
      .to raise_error(ArgumentError, /transport_options names target \["billing", "InvoiceService", "Create"\]/)
    expect(registry.endpoints).to eq([])
    expect(registry.subscribers).to eq([])
  end
end

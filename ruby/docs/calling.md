# Calling

An application calls a service through its [generated
client](generated-code.md), a class with one class method per rpc method. Every
call looks up the transport's `Client` through the router, so the same calling
code works in a process that serves and in one that only calls, once the router
holds a client for the transport, as described under [Setup](setup.md).

Each method takes the request, whose `mesh_metadata` is the outbound metadata.
A `ROUTE` method returns the decoded response, whose `mesh_metadata` is the
reply's metadata, or raises. A `TOPIC` method publishes and returns `nil`, or
raises.

```ruby
request = Shop::Order.new(item: "book")
request.mesh_metadata = {
  "Tenant" => "acme",
  ProtoServiceMesh::TRANSPORT_OPTION_PREFIX + "request_timeout" => "2000"
}

begin
  order = Shop::OrderClient.place(request)
  puts order.id, order.mesh_metadata["Request-Id"]
rescue ProtoServiceMesh::MeshError => e
  # e.code, e.message, e.details; a detail unpacks with unpack
  e.details.each do |d|
    info = d.unpack(Google::Rpc::ErrorInfo)
    puts info.reason if info
  end
rescue ProtoServiceMesh::UnknownTransport
  # the target's transport is not configured on the router
end
# Any other error is a Service Mesh API or transport error, unchanged, such as
# ServiceMesh::KindMismatch or the transport's timeout error.

event = Shop::Order.new(id: "o-1", item: "book")
event.mesh_metadata = {"Tenant" => "acme"}
Shop::OrderClient.placed(event)
```

A request that is not an instance of the rpc method's input class raises
`TypeError` before anything is sent.

## Metadata and Transport Options

The keys of the request's `mesh_metadata` that start with `Transport-Option-`
(`ProtoServiceMesh::TRANSPORT_OPTION_PREFIX`) are transport options. A client
method removes them from the message metadata, so they are not sent with the
message, and passes each one to the transport's `request` or `publish` options
with the prefix removed. The match is exact and case-sensitive.

For example, `"Transport-Option-request_timeout" => "2000"` reaches the
transport as the option `"request_timeout" => "2000"`.

A generated target carries its method's transport options in its metadata, as
defaults. The transport reads a caller's options before the target's, so a
caller's `request_timeout` replaces the one on the target for that call.

What the transport does with an option is up to the transport. It may send a
value based on an option along with the message, such as the time left before
a timeout, and each transport documents which of its options it sends and how.

Every other key is sent as message metadata. The request's `mesh_metadata` is
not modified. A request with no metadata sends a message whose only metadata is
`Mesh-Content-Type`, with no options.

## Reply Metadata

The response a `ROUTE` method returns has its `mesh_metadata` set to the
reply's metadata, on a successful reply. A `MeshError` raised from a reply has
its `mesh_metadata` set the same way. An error raised before a reply arrives,
such as a transport error, carries none. Reply metadata never carries keys that
start with `Transport-Option-`. The serving side drops them from the metadata a
handler sets, and the calling side drops them from the reply it receives.

## Reply Decoding

A `ROUTE` method reads `Mesh-Status` on the reply before the payload, or
`Grpc-Status` when the reply has no `Mesh-Status`. When either is set, the
payload is decoded as `Google::Rpc::Status` and raised as a `MeshError`, whose
code is the one inside the `Status`. When neither is set, the payload is
decoded as the response class.

A payload that does not decode raises an `INTERNAL` (13) `MeshError` whose
message names the expected type, such as
`reply does not decode as shop.Order: ...`.

A transport name the router does not hold raises
`ProtoServiceMesh::UnknownTransport`, a library error listed under
[Library Errors](mesherror.md#library-errors). Errors from the Service Mesh API
and from the transport pass through unchanged.

## Wire Format

Every message the library sends carries the metadata
`Mesh-Content-Type: application/x-protobuf`. A `Mesh-Content-Type` in the
request's `mesh_metadata` is overwritten, and a `Mesh-Status`, `Content-Type`,
or `Grpc-Status` is dropped.

A reply that reports a `MeshError` also carries `Mesh-Status`, the code as a
decimal integer string, and its payload is the encoded `Google::Rpc::Status`.
Every other payload is the message's binary protobuf encoding.

## Older Versions

Versions before 0.19.0 send `Content-Type` in place of `Mesh-Content-Type` and
`Grpc-Status` in place of `Mesh-Status`. Those keys are deprecated, and a later
version stops reading and writing them.

- A request that carries `Content-Type` without `Mesh-Content-Type` comes from
  an older version. Its reply also carries `Content-Type`, and `Grpc-Status`
  beside `Mesh-Status` for a `MeshError`.
- A `ROUTE` method reads `Grpc-Status` when a reply has no `Mesh-Status`.
- The first message on a target that carries `Content-Type` without
  `Mesh-Content-Type`, or `Grpc-Status` without `Mesh-Status`, writes a
  warning with `Kernel#warn` naming the key and the target. Later messages on
  that target with the same key write nothing.

# proto-service-mesh/ruby

`proto-service-mesh/ruby` is the Ruby implementation of the
[Proto Service Mesh API](../spec/).
It carries protobuf messages over any transport that implements the
[Service Mesh API Specification](https://github.com/Paymentbox-com/service-mesh/tree/main/spec)
through the Ruby contract in the `service_mesh` gem, from
[service-mesh/ruby](https://github.com/Paymentbox-com/service-mesh/tree/main/ruby).

This library implements the Proto Service Mesh API v0.13.1.

This library is compatible with the Service Mesh API Specification v0.5.1.

The `ProtoServiceMesh` module holds the specification's non-generated types:
* `TransportRouter`
* `Registry`
* `RPCRuntime`
* `MeshError`

It also holds the two base classes that generated code builds on:
* `RPCService`
* `RPCClient`

Generated code comes from `proto-service-mesh-gen` in the specification
repository and lives in a definitions project.

## Install

```ruby
# Gemfile
gem "proto_service_mesh"
```

Requires Ruby 3.3 or newer. The gem depends on `service_mesh`,
`google-protobuf`, and `googleapis-common-protos-types`. The last of these
provides `Google::Rpc::Status`, `Google::Rpc::Code`, and the detail types in
`google/rpc/error_details.proto`.

No transport is a dependency. The application adds the transport gem it uses.

## Usage

An application uses this library through the generated code that depends on it. The
[Proto Service Mesh API](../spec/) describes how Ruby code is
generated from `.proto` files.

### Reference Examples

The examples in these docs use the reference definitions in `spec/support/definitions/`. They declare
`shop.OrderService`, with a `ROUTE` method `Place` and a `TOPIC` method `Placed`, in deployment group `shop` over the
transport named `mem`, the in-memory transport the specs use. The generated module is `Shop`, and the generated
per-transport maps are in `ServiceMaps`. The generated code is in `spec/support/testproto/`, written by
`proto-service-mesh-gen` as a consumer would generate it, and described under [Generated Code](docs/generated-code.md).

## Documentation

- [Setup](docs/setup.md): configuring the `TransportRouter`, registering services, and running an `RPCRuntime`
- [Handlers](docs/handlers.md): implementing an `RPCService`, endpoint and subscriber handlers, returning errors, reply metadata, and message metadata
- [Calling](docs/calling.md): calling generated clients, metadata and transport options, reply metadata, and the wire format
- [MeshError](docs/mesherror.md): constructing and reading `MeshError`, and the errors the library raises
- [Generated Code](docs/generated-code.md): the generated reference output for Ruby, and what generated code relies on in this library
- [Public API](docs/public-api.md): every public constant and method in `ProtoServiceMesh`
- [Development](docs/development.md): the specification protos, the recipes, and the tests

## Development

```
mise install
just install
just check      # lint, test, build
just test       # tests only
just proto      # recompile lib/mesh/options_pb.rb and regenerate spec/support/testproto from ../generator
```

`just proto` needs `protoc` on `PATH`.

A release is a tag and a gem. `just bump patch`, `just bump minor`, or
`just bump major` raises the version in `lib/proto_service_mesh/version.rb` and commits
that file. After the commit is pushed and passes CI, `just release` tags the
commit `ruby/vX.Y.Z`, builds the gem, and pushes it to rubygems.org.
[Publishing](docs/publishing.md) covers the one-time setup and retrying a failed
push.

[Development](docs/development.md) describes every recipe and the tests.

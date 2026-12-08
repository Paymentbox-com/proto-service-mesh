# proto-service-mesh

`proto-service-mesh` holds the Proto Service Mesh API Specification, its
generator, and the language specific libraries the generated code uses (Go and
Ruby are currently supported). The specification defines how protobuf
definitions become code that uses the
[Service Mesh API Specification](https://github.com/Paymentbox-com/service-mesh/tree/main/spec).

- [spec](spec/): the Proto Service Mesh API Specification.
- [generator](generator/): the generator `proto-service-mesh-gen`, module `github.com/Paymentbox-com/proto-service-mesh/generator`.
- [go](go/): the Go library, module `github.com/Paymentbox-com/proto-service-mesh/go`, package `protomesh`.
- [ruby](ruby/): the Ruby library, gem `proto_service_mesh`, module `ProtoServiceMesh`.

Each directory has its own version and is released on its own. Its release
tags carry the directory's name as a prefix, such as `go/v0.19.1`. The
Development section of each directory's README covers development for that
directory's contents and releasing new versions of the specification,
generator, or libraries.

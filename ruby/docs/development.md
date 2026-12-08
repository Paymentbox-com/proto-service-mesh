# Development

This page is for working on the library itself. It covers the compiled
specification protos the library ships, how to update them, and the recipes
and tests used during development.

## Specification Protos

`lib/mesh/options_pb.rb` is protoc's Ruby output of the specification's
`mesh/options.proto`. Loading it adds the file to the generated descriptor
pool, which then resolves the extensions `mesh.kind`, `mesh.consumer_group`,
`mesh.transport_option`, `mesh.template`, `mesh.transport`, `mesh.root_prefix`,
and `mesh.template_definition`, and defines `Mesh::Kind`, `Mesh::TransportOption`,
and `Mesh::Template`. It is compiled from
[`mesh/options.proto`](../../generator/mesh/options.proto) in this repository's
`generator/` directory, in the same commit.

The compiled forms of `google/rpc/*.proto` are the published ones in
`googleapis-common-protos-types`.

A definitions file that uses the mesh options imports `mesh/options.proto`.
The `*_pb.rb` file that protoc writes from it then calls
`require 'mesh/options_pb'`, so a definitions project's Gemfile requires this
gem.

A project that runs plain `protoc` itself takes the specification's files from
the directory that `proto-service-mesh-gen proto-path` prints:

```sh
protoc \
  -I definitions \
  -I "$(proto-service-mesh-gen proto-path)" \
  --ruby_out=lib/ruby \
  $(find definitions -name '*.proto')
```

Only files under `definitions/` are listed. The specification's files are
only on the include path. A project that runs this command itself runs the
generator with `--mesh-only`, which writes the mesh code and skips compiling
the message types.

### Updating the Compiled Specification Protos

`lib/mesh/options_pb.rb` is the compiled form of
[`mesh/options.proto`](../../generator/mesh/options.proto) in the same commit.
It is never edited here. `just proto-spec` compiles it with `protoc`. CI runs
`just proto` and fails when the result differs from what is committed, so the
compiled form always matches `mesh/options.proto`.

Until version 1.0, a change to `mesh/options.proto` may change or remove
options as well as add them. The change runs `just proto` and commits the new
`lib/mesh/options_pb.rb` in the same pull request, so the diff is reviewed
with it.

The extension numbers in `mesh/options.proto` are part of every definitions
project's compiled descriptors, so a definitions project regenerates its code
when it adopts a version of this library whose options change them.

## Tools and Tests

```
mise install
just install
just check      # lint, test, build
```

Tool versions are pinned in `mise.toml`. `just` with no arguments lists the
recipes.

| Recipe | What it does |
|---|---|
| `just install` | Installs the gem's dependencies with Bundler. |
| `just test` | Runs the test suite. |
| `just build` | Builds the gem into `pkg/proto_service_mesh-<version>.gem`. |
| `just proto` | Runs `just proto-spec` and `just proto-test`. |
| `just proto-spec` | Compiles `../generator/mesh/options.proto` into `lib/mesh/options_pb.rb`. |
| `just proto-test` | Regenerates `spec/support/testproto/` from `spec/support/definitions/` with the generator in `../generator`. |
| `just lint` | Reports lint findings with RuboCop. |
| `just fmt` | Fixes lint findings in place with RuboCop. |
| `just check` | Runs `lint`, `test`, and `build`, in the order CI runs them. |
| `just tag` | Tags the current commit `ruby/vX.Y.Z` with the gem's version and pushes the tag. |
| `just publish` | Pushes the built gem to rubygems.org. |
| `just release` | Runs `tag`, `build`, and `publish`. |
| `just bump patch`, `just bump minor`, `just bump major` | Raises the version in `lib/proto_service_mesh/version.rb` by one step and commits that file alone. A minor bump resets the patch number, and a major bump resets both. |

Publishing is described in [publishing.md](publishing.md).

The tests run against `spec/support/memory_transport.rb`, an in-process
transport. Its client records what it was given, and its runtime subscribes on
the client's in-memory bus and closes the client on stop. It raises
`ServiceMesh::KindMismatch` when a target of the wrong kind is used, so nothing
in this repository needs a broker.

`spec/support/testproto/` holds the reference output shown under
[Generated Code](generated-code.md), generated from the definitions in
`spec/support/definitions/`. `just proto-test` deletes the generated files and
runs `proto-service-mesh-gen` from `../generator` to write them again. CI runs
`just proto` and fails when the result differs from what is committed, so a
change to the generator's output lands with the regenerated files in the same
pull request. Go is pinned in `mise.toml` because the generator is a Go
program.

`spec/mesh_options_spec.rb` checks that the seven extensions are in the
descriptor pool by their full names.

`spec/spec_helper.rb` gives every example an empty process router and
registry, by replacing both before each example.

package gen

import (
	"os"
	"os/exec"
	"path/filepath"
	"testing"
)

// TestExpected_ExamplesShop generates examples/shop twice, without and with the
// root package options, and compares every file to testdata/expected. The
// directory and ServiceMaps files are the same in both runs. UPDATE_EXPECTED=1
// rewrites the expected output instead.
func TestExpected_ExamplesShop(t *testing.T) {
	out := filepath.Join(t.TempDir(), "set.pb")
	cmd := exec.Command("protoc",
		"--proto_path="+filepath.Join(repoRoot, "examples"), "--proto_path="+repoRoot,
		"--include_imports", "--include_source_info", "--descriptor_set_out="+out,
		"shop/order.proto", "shop/deployment.proto", "shop/templates.proto")
	if b, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("protoc: %v\n%s", err, b)
	}
	set, err := ReadSet(out)
	if err != nil {
		t.Fatal(err)
	}
	m, err := Analyze(set)
	if err != nil {
		t.Fatal(err)
	}
	plain, err := Render(m, Options{Langs: []Lang{Go, Ruby}})
	if err != nil {
		t.Fatal(err)
	}
	rooted, err := Render(m, Options{
		Langs:          []Lang{Go, Ruby},
		GoRootPackage:  "example.com/definitions;definitions",
		RubyRootModule: "Definitions",
	})
	if err != nil {
		t.Fatal(err)
	}
	expected := filepath.Join("testdata", "expected")
	if os.Getenv("UPDATE_EXPECTED") != "" {
		if err := os.RemoveAll(expected); err != nil {
			t.Fatal(err)
		}
		if _, err := Write(map[Lang]string{Go: filepath.Join(expected, "go"), Ruby: filepath.Join(expected, "ruby")}, nil, rooted); err != nil {
			t.Fatal(err)
		}
	}
	shared := []string{"go/shop/shop.protomesh.go", "go/servicemaps/servicemaps.go", "ruby/shop/shop_protomesh.rb", "ruby/service_maps.rb"}
	compareExpected(t, expected, plain, shared)
	compareExpected(t, expected, rooted, append(shared, "go/definitions.protomesh.go", "ruby/definitions_protomesh.rb"))
}

// compareExpected checks that outs are exactly the files in want and that each
// matches its expected output.
func compareExpected(t *testing.T, expected string, outs []Output, want []string) {
	t.Helper()
	missing := map[string]bool{}
	for _, rel := range want {
		missing[rel] = true
	}
	for _, o := range outs {
		rel := string(o.Lang) + "/" + o.Path
		if !missing[rel] {
			t.Errorf("unexpected output %s", rel)
			continue
		}
		delete(missing, rel)
		b, err := os.ReadFile(filepath.Join(expected, filepath.FromSlash(rel)))
		if err != nil {
			t.Fatal(err)
		}
		if string(b) != string(o.Content) {
			t.Errorf("%s differs from the expected output:\n%s", rel, o.Content)
		}
	}
	for rel := range missing {
		t.Errorf("missing output %s", rel)
	}
}

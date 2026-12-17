"""Apply the same state addition in isolated copies; verify baseline, stale, fixed."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ENV = {**os.environ, "BUNDLE_GEMFILE": str(ROOT / "Gemfile"), "RAILS_ENV": "test"}


def run(args, cwd=ROOT, expected=0, diagnostic=None):
    result = subprocess.run(args, cwd=cwd, env=ENV, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    print(result.stdout, end="", flush=True)
    if result.returncode != expected or (diagnostic and diagnostic not in result.stdout):
        raise RuntimeError(f"Unexpected exit/diagnostic: {args}, expected {expected}: {diagnostic}")
    return result.stdout


def replace(path, marker, text):
    before = path.read_text()
    if before.count(marker) != 1:
        raise RuntimeError(f"expected exactly one {marker} in {path}")
    path.write_text(before.replace(marker, text))


def populate(directory, kind, phase):
    directory.mkdir()
    names = {
        "rails": ["rails_way.rb"],
        "functional": ["functional_types.rb", "functional.rb", "functional.rbs"],
        "fsharp": ["Change.fsx"],
    }
    for name in names[kind]:
        shutil.copy(HERE / name, directory / name)
    if phase != "baseline":
        if kind == "rails":
            replace(directory / "rails_way.rb", "# NEW_STATE", 'disposed: "disposed",')
            if phase == "fixed":
                replace(directory / "rails_way.rb", "# NEW_LABEL", 'when "disposed" then "disposed"')
        elif kind == "functional":
            replace(directory / "functional_types.rb", "# NEW_STATE", "Disposed = Data.define(:id)")
            replace(directory / "functional.rbs", "type state = Available | OnLoan | Maintenance",
                    "type state = Available | OnLoan | Maintenance | Disposed")
            replace(directory / "functional.rbs", "# NEW_STATE",
                    "class Disposed < Data\n    def self.new: (Integer) -> instance\n    attr_reader id: Integer\n  end")
            if phase == "fixed":
                replace(directory / "functional.rb", "# NEW_LABEL", 'when Disposed then "disposed"')
        else:
            replace(directory / "Change.fsx", "// NEW_STATE", "| Disposed")
            replace(directory / "Change.fsx", "// NEW_PARSE", '| "Disposed" -> Disposed')
            if phase == "fixed":
                replace(directory / "Change.fsx", "// NEW_LABEL", '| Disposed -> "disposed"')

    rows = (HERE / "cases.tsv").read_text().splitlines()
    if phase == "baseline":
        rows = [row for row in rows if not row.startswith("Disposed\t")]
    (directory / "cases.tsv").write_text("\n".join(rows) + "\n")


def verify_ruby(directory, kind, phase):
    if kind == "functional":
        (directory / "sig").mkdir()
        shutil.move(directory / "functional.rbs", directory / "sig" / "functional.rbs")
        (directory / "Steepfile").write_text(
            'target :change do\n  signature "sig"\n  check "functional.rb"\n'
            '  configure_code_diagnostics(Steep::Diagnostic::Ruby.default)\nend\n'
        )
        if phase == "stale":
            output = run(["bundle", "exec", "steep", "check", "--jobs", "1"], cwd=directory,
                         expected=1, diagnostic="Ruby::MethodBodyTypeMismatch")
            if "functional.rb:" not in output:
                raise RuntimeError("failure was not in the consumer")
        else:
            run(["bundle", "exec", "steep", "check", "--jobs", "1"], cwd=directory)

    args = ["bundle", "exec", "ruby", str(HERE / "check_ruby.rb"), kind, str(directory), str(directory / "cases.tsv")]
    if phase == "stale":
        output = run(args, expected=1, diagnostic='MISMATCH:Disposed:label:expected="disposed":actual=nil')
        if sum(line.startswith("MISMATCH:") for line in output.splitlines()) != 1:
            raise RuntimeError("unexpected behavioral regressions")
    else:
        run(args)


def verify_fsharp(directory, phase):
    args = ["dotnet", "fsi", "--nologo", "--warnaserror+", "--exec", str(directory / "Change.fsx"), str(directory / "cases.tsv")]
    if phase == "stale":
        output = run(args, expected=1, diagnostic="error FS0025")
        if "Change.fsx(" not in output or "Disposed" not in output:
            raise RuntimeError("incomplete match diagnostic was not the expected one")
    else:
        run(args)


def verify_actual_http_mapping(directory):
    # No duplicate presenter: mutate only the production RBS error union in a
    # temporary workspace and check the real, unchanged HTTP mapping.
    directory.mkdir()
    shutil.copytree(ROOT / "sig", directory / "sig")
    shutil.copy(ROOT / "app/presenters/lending_http_response.rb", directory / "lending_http_response.rb")
    (directory / "Steepfile").write_text(
        'target :http do\n  signature "sig"\n  check "lending_http_response.rb"\n'
        '  configure_code_diagnostics(Steep::Diagnostic::Ruby.default)\nend\n'
    )
    args = ["bundle", "exec", "steep", "check", "--jobs", "1"]
    run(args, cwd=directory)
    replace(directory / "sig/lending.rbs", "type error = ", "type error = :new_business_error | ")
    output = run(args, cwd=directory, expected=1, diagnostic="Ruby::MethodBodyTypeMismatch")
    if "lending_http_response.rb:" not in output:
        raise RuntimeError("error union mutation did not identify the presenter")
    print("HTTP error addition: detected in unchanged production mapping", flush=True)


if __name__ == "__main__":
    selected = {"ruby": ["rails", "functional"], "fsharp": ["fsharp"]}[sys.argv[1]]
    with tempfile.TemporaryDirectory(prefix="lending-change-") as temp:
        root = Path(temp)
        for kind in selected:
            for phase in ("baseline", "stale", "fixed"):
                print(f"=== {kind} / {phase} ===", flush=True)
                directory = root / f"{kind}-{phase}"
                populate(directory, kind, phase)
                if kind == "fsharp":
                    verify_fsharp(directory, phase)
                else:
                    verify_ruby(directory, kind, phase)
        if "functional" in selected:
            verify_actual_http_mapping(root / "http")
    print("Change experiment passed", flush=True)
